import Foundation

// 知识库「找」用的索引（工单 知识库 06）：核心库之外单独一个库 数据库/知识库索引/知识库索引.sqlite，只从知识库抄字，
// 坏了、对不上了整个删掉重做，不丢东西（和语义索引一个做法，理由见 SemanticIndex）。
// - things：能找到的一样东西（主题、树上的说法、条目）。words_0/1/2：按字找，三样各一张表，名次各排各的。
// - pieces：拿去算向量的一小段一小段；一样东西取最像的那段。字一样的那段向量照用。
// - links：方面、说法、段、条目附带的说法记在哪个主题、条目的字里——它们改了、挪了、没了，照这里知道要重做谁。
// - todo：等着重做的。整个重做也只是全部记进这里，一批一批做，中间停了下回接着。
// - meta：知识库改到第几回已经记下了（mark）。
// 只在资料库那个 actor 里用，所以不加锁。向量在 KnowledgeIndex+Vectors.swift。
final class KnowledgeIndex {
    static let folderName = "知识库索引"
    static let fileName = "知识库索引.sqlite"
    /// 表的样子、进索引的是哪些字变了就加一：旧的整个重做
    static let layout: Int64 = 1

    enum Kind: Int64, CaseIterable, Sendable { case topic = 0, claim = 1, entry = 2 }

    struct Key: Hashable, Sendable {
        var kind: Kind
        var id: String
    }

    struct Piece: Equatable, Sendable {
        var text: String
        /// 主题页的正文段落：拿一句说法找「该归到哪」时不比它（量的时候就没比）
        var paragraph = false
    }

    /// 一样东西进索引的样子
    struct Doc: Sendable {
        var key: Key
        /// 树上的说法长在哪个主题
        var topic: String?
        /// 主题的名称、条目的标题；说法没有
        var name = ""
        /// 按字找比的全部字
        var words: [String]
        var pieces: [Piece]
        /// 哪几样的字算在这里面
        var children: [String] = []
    }

    /// 改到第几回、那一回的号（从备份还原过的库，同一个第几回是另一个号）
    struct Mark: Equatable, Sendable {
        var seq: Int64
        var turn: String
    }

    let path: URL
    var database: SQLite
    /// 每改一回加一：内存里那一整块向量凭它知道要不要换
    private(set) var generation = 0
    private var changes: [(generation: Int, thing: Int64)] = []
    private var forgotten = 0
    static let changeLog = 4000

    init(folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        path = folder.appending(path: Self.fileName)
        do {
            database = try Self.open(path.path)
        } catch {
            AgentLog.write("知识库索引打不开，删掉重做：\(error)")
            Self.delete(path)
            database = try Self.open(path.path)
        }
    }

    private static func open(_ path: String) throws -> SQLite {
        let database = try SQLite(path: path)
        try database.execute("PRAGMA journal_mode = WAL")
        try database.script("""
            CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS things (
              n INTEGER PRIMARY KEY,
              kind INTEGER NOT NULL,
              id TEXT NOT NULL,
              topic TEXT,
              name TEXT NOT NULL,
              UNIQUE (kind, id)
            );
            CREATE VIRTUAL TABLE IF NOT EXISTS words_0 USING fts5(pairs, chars, content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2');
            CREATE VIRTUAL TABLE IF NOT EXISTS words_1 USING fts5(pairs, chars, content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2');
            CREATE VIRTUAL TABLE IF NOT EXISTS words_2 USING fts5(pairs, chars, content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2');
            CREATE TABLE IF NOT EXISTS pieces (
              thing INTEGER NOT NULL,
              seq INTEGER NOT NULL,
              paragraph INTEGER NOT NULL,
              text TEXT NOT NULL,
              vector BLOB,
              UNIQUE (thing, seq)
            );
            CREATE INDEX IF NOT EXISTS pieces_waiting ON pieces (thing) WHERE vector IS NULL;
            CREATE TABLE IF NOT EXISTS links (child TEXT PRIMARY KEY, thing INTEGER NOT NULL);
            CREATE INDEX IF NOT EXISTS links_by_thing ON links (thing);
            CREATE TABLE IF NOT EXISTS todo (kind INTEGER NOT NULL, id TEXT NOT NULL, PRIMARY KEY (kind, id));
            """)
        return database
    }

    private static func delete(_ path: URL) {
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path.path + suffix) }
    }

    /// 读写时 SQLite 说库坏了：整个删掉、建个空的（mark 没了，下回整个重做），这一回当它是空的
    func healing<T>(_ empty: T, _ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch let failure as SQLite.Failure where failure.corrupt {
            AgentLog.write("知识库索引坏了，删掉重做：\(failure)")
            database = try Self.open(":memory:")
            Self.delete(path)
            database = try Self.open(path.path)
            forgetChanges()
            return empty
        }
    }

    // MARK: 跟到哪了

    func mark() throws -> Mark? {
        let found = Dictionary(try database.rows("SELECT key, value FROM meta").map { ($0[0].text ?? "", $0[1].text ?? "") }, uniquingKeysWith: { a, _ in a })
        guard found["layout"] == String(Self.layout), let seq = found["seq"].flatMap(Int64.init), let turn = found["turn"] else { return nil }
        return Mark(seq: seq, turn: turn)
    }

    private func set(_ mark: Mark) throws {
        for (key, value) in [("layout", String(Self.layout)), ("seq", String(mark.seq)), ("turn", mark.turn)] {
            try database.execute("INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)", [.text(key), .text(value)])
        }
    }

    /// 这几样要重做，记下了就算跟到 mark 了
    func enqueue(_ keys: [Key], at mark: Mark) throws {
        try database.transaction {
            for key in keys {
                try database.execute("INSERT OR IGNORE INTO todo (kind, id) VALUES (?, ?)", [.integer(key.kind.rawValue), .text(key.id)])
            }
            try set(mark)
        }
    }

    /// 整个重做：清空，全部记进待办
    func restart(_ keys: [Key], at mark: Mark) throws {
        try database.transaction {
            for table in ["meta", "things", "pieces", "links", "todo"] { try database.execute("DELETE FROM \(table)") }
            for kind in Kind.allCases {
                let table = "words_\(kind.rawValue)"
                try database.execute("INSERT INTO \(table) (\(table)) VALUES ('delete-all')")
            }
        }
        forgetChanges()
        try enqueue(keys, at: mark)
    }

    func todo(_ limit: Int) throws -> [Key] {
        try database.rows("SELECT kind, id FROM todo ORDER BY kind, id LIMIT ?", [.integer(Int64(limit))]).compactMap(Self.key)
    }

    private static func key(_ row: [SQLite.Value]) -> Key? {
        guard let kind = row[0].integer.flatMap(Kind.init(rawValue:)), let id = row[1].text else { return nil }
        return Key(kind: kind, id: id)
    }

    // MARK: 重做一样

    /// 这几个孩子现在算在谁的字里
    func owners(of children: [String]) throws -> [Key] {
        try children.flatMap { child in
            try database.rows("SELECT t.kind, t.id FROM links l JOIN things t ON t.n = l.thing WHERE l.child = ?", [.text(child)]).compactMap(Self.key)
        }
    }

    func number(of key: Key) throws -> Int64? {
        try database.rows("SELECT n FROM things WHERE kind = ? AND id = ?", [.integer(key.kind.rawValue), .text(key.id)]).first?[0].integer
    }

    /// 照 doc 换掉 key 现在的样子（nil 是没有了），从待办里划掉。在外面包一层 transaction
    func apply(_ key: Key, _ doc: Doc?) throws {
        try database.execute("DELETE FROM todo WHERE kind = ? AND id = ?", [.integer(key.kind.rawValue), .text(key.id)])
        let had = try number(of: key)
        if let had {
            try database.execute("DELETE FROM words_\(key.kind.rawValue) WHERE rowid = ?", [.integer(had)])
            try database.execute("DELETE FROM links WHERE thing = ?", [.integer(had)])
        }
        guard let doc else {
            guard let had else { return }
            try database.execute("DELETE FROM pieces WHERE thing = ?", [.integer(had)])
            try database.execute("DELETE FROM things WHERE n = ?", [.integer(had)])
            changed(had)
            return
        }
        let values: [SQLite.Value] = [doc.topic.map(SQLite.Value.text) ?? .null, .text(FindWords.plain(doc.name))]
        if let had {
            try database.execute("UPDATE things SET topic = ?, name = ? WHERE n = ?", values + [.integer(had)])
        } else {
            try database.execute("INSERT INTO things (topic, name, kind, id) VALUES (?, ?, ?, ?)",
                                 values + [.integer(key.kind.rawValue), .text(key.id)])
        }
        guard let thing = try had ?? number(of: key) else { return }
        let words = FindWords.indexed(doc.words.joined(separator: "\n"))
        try database.execute("INSERT INTO words_\(key.kind.rawValue) (rowid, pairs, chars) VALUES (?, ?, ?)",
                             [.integer(thing), .text(words.pairs), .text(words.chars)])
        for child in doc.children {
            try database.execute("INSERT OR REPLACE INTO links (child, thing) VALUES (?, ?)", [.text(child), .integer(thing)])
        }
        try replacePieces(thing, doc.pieces)
        changed(thing)
    }

    // MARK: 按字找

    /// 这一种里最像的几样：名称里整句有的排最前（打名字的一部分就该先出它，前 named 个是这样的），别的照 bm25
    func matches(_ q: String, kind: Kind, limit: Int, singles: Bool) throws -> (numbers: [Int64], named: Int) {
        try healing((numbers: [Int64](), named: 0)) {
            let plain = FindWords.plain(q)
            var found: [Int64] = []
            if !plain.isEmpty {
                found = try database.rows("SELECT n FROM things WHERE kind = ? AND instr(name, ?) > 0 ORDER BY length(name), n LIMIT ?",
                                          [.integer(kind.rawValue), .text(plain), .integer(Int64(limit))])
                    .compactMap { $0[0].integer }
            }
            let named = found.count
            guard let match = FindWords.query(q, singles: singles) else { return (found, named) }
            let seen = Set(found)
            let table = "words_\(kind.rawValue)"
            let ranked = "SELECT rowid FROM \(table) WHERE \(table) MATCH ? ORDER BY bm25(\(table), 1.0, \(FindWords.singleWeight)), rowid LIMIT ?"
            found += try database.rows(ranked, [.text(match), .integer(Int64(limit))]).compactMap { $0[0].integer }.filter { !seen.contains($0) }
            return (Array(found.prefix(limit)), named)
        }
    }

    /// 字里整句写着它的几样（FindWords.whole），照 bm25
    func writing(_ q: String, kind: Kind, limit: Int) throws -> [Int64] {
        try healing([]) {
            guard let match = FindWords.whole(q) else { return [] }
            let table = "words_\(kind.rawValue)"
            return try database.rows("SELECT rowid FROM \(table) WHERE \(table) MATCH ? ORDER BY bm25(\(table), 1.0, \(FindWords.singleWeight)), rowid LIMIT ?",
                                     [.text(match), .integer(Int64(limit))]).compactMap { $0[0].integer }
        }
    }

    /// 这几个号各是什么、说法长在哪个主题
    func things(_ numbers: [Int64]) throws -> [Int64: (key: Key, topic: String?)] {
        var found: [Int64: (key: Key, topic: String?)] = [:]
        for chunk in KnowledgeStore.chunks(numbers) {
            let marks = KnowledgeStore.marks(chunk.count)
            for row in try database.rows("SELECT n, kind, id, topic FROM things WHERE n IN (\(marks))", chunk.map(SQLite.Value.integer)) {
                guard let number = row[0].integer, let key = Self.key(Array(row[1...2])) else { continue }
                found[number] = (key, row[3].text)
            }
        }
        return found
    }

    // MARK: 改了哪几样（内存里那一整块向量跟着换）

    func changed(_ thing: Int64) {
        generation += 1
        changes.append((generation, thing))
        if changes.count > Self.changeLog {
            changes.removeFirst(changes.count - Self.changeLog / 2)
            forgotten = changes[0].generation - 1
        }
    }

    func forgetChanges() {
        generation += 1
        changes = []
        forgotten = generation
    }

    /// 第 since 回以后改过的几样；记不到那么早是 nil（整块重读）
    func changed(since: Int) -> Set<Int64>? {
        guard since >= forgotten else { return nil }
        return Set(changes.lazy.filter { $0.generation > since }.map(\.thing))
    }
}
