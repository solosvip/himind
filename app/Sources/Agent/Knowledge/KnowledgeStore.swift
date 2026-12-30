import Foundation

/// 知识库的存取。读的按页分在几个文件里（KnowledgeStore+Tree、+Topic、+Entries、+Records），改的都从 turn 开一回：
/// 一回要么全成要么全不成，动过的每一行都记着改前的样子。AI 的两样（+Split、+Settle）和用户改的（+Change）走的是同一个口。
final class KnowledgeStore {
    let database: SQLite
    /// 资料库的位置
    let root: URL
    let directions: DirectionFiles
    /// 树的样子记在内存里，左栏、全景的数照它给
    let shape: KnowledgeShape
    /// 条目的封面、小图照列表那一行拿
    let previews: ItemPreviews
    /// 一回做成了：动到了哪几页（KnowledgeTurn.touched）。资料库挂上，跟开着的窗口说一声
    var changed: ([String]) -> Void = { _ in }
    /// 收藏文件夹里的拆解结果这一批没写完时叫一声：资料库隔一批写一批（Library.fileMoreSplits）
    var unfiled: () -> Void = {}
    /// 那件活在不在做、做着的时候又有没写的
    var filing = (running: false, again: false)
    /// 现在几点、用户在哪个时区：选题的日子过没过照它算。资料库挂上
    var clock: (now: () -> Date, zone: TimeZone) = ({ Date() }, .current)

    init(_ database: SQLite, root: URL) {
        self.database = database
        self.root = root
        directions = DirectionFiles(database, root: root)
        shape = KnowledgeShape(database)
        previews = ItemPreviews(database)
    }

    /// 开一回。body 里抛错就整回撤回，方向文件也放回原样。entry 是从哪个条目来的；writes 是照树上的说法写正文的一回
    func turn(_ hand: Knowledge.Hand, at: Date, entry: String? = nil, model: String? = nil, undoes: String? = nil, writes: Bool = false,
              _ body: (KnowledgeTurn) throws -> Void) throws -> KnowledgeTurn {
        directions.begin()
        do {
            let turn = try database.transaction {
                let id = KnowledgeID.new(.turn)
                try database.execute("INSERT INTO kb_turns (id, at, hand, kind, entry, model, undoes) VALUES (?, ?, ?, ?, ?, ?, ?)",
                                     [.text(id), .text(CoreDatabase.timestamp(at)), .text(hand.rawValue), .text(undoes == nil ? "other" : "undo")]
                                         + [entry, model, undoes].map { $0.map(SQLite.Value.text) ?? .null })
                let seq = try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0
                let turn = KnowledgeTurn(id: id, seq: seq, hand: hand, at: at, database: database, directions: directions)
                try body(turn)
                try turn.finish()
                if turn.steps > 0, undoes == nil {
                    try database.execute("UPDATE kb_turns SET kind = ? WHERE seq = ?", [.text(writes ? "write" : "tree"), .integer(seq)])
                }
                return turn
            }
            shape.forget(turn.touched)
            if fileSplits() != nil { unfiled() }
            changed(turn.touched)
            return turn
        } catch {
            directions.restore()
            shape.reset()
            throw error
        }
    }

    // MARK: - 是哪条收藏

    /// 收藏在知识库里的那一行；没有就照它现在的样子建一行
    func enroll(_ item: Int64) throws -> Int64 {
        if let known = try enrolled(item) { return known }
        try database.execute("""
            INSERT INTO kb_items (item_id, source, source_id, author, title, url, saved_at)
              SELECT id, source, source_id, COALESCE(NULLIF(author_name, ''), author_handle), COALESCE(lead_translated, lead), url, saved_at
              FROM items LEFT JOIN item_previews ON item_id = id WHERE id = ?
            """, [.integer(item)])
        guard let made = try enrolled(item) else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        return made
    }

    func enrolled(_ item: Int64) throws -> Int64? {
        try database.rows("SELECT id FROM kb_items WHERE item_id = ?", [.integer(item)]).first?[0].integer
    }

    /// 0 在，1 在废纸篓里，2 归档了
    static func state(_ value: SQLite.Value) -> Knowledge.Item.State { value.integer == 2 ? .archived : value.integer == 1 ? .trashed : .here }

    /// 原文哪天发的。原文没写日子的，收藏里记的是收到它、或者后来重新抓取它的那一刻：和存下差不到几秒，或者比存下还晚、带着零头，都当没写。
    /// 只写了日子、没写钟点的算成那天零点，也会比存下晚几个钟头，但是整秒，照旧算写了
    static func published(_ value: SQLite.Value, saved: Date) -> Date? {
        value.text.flatMap(CoreDatabase.date(from:)).flatMap { published($0, saved: saved) }
    }

    static func published(_ time: Date, saved: Date) -> Date? {
        let later = time.timeIntervalSince(saved), seconds = time.timeIntervalSince1970, odd = abs(seconds - seconds.rounded()) > 0.0005
        return abs(later) <= 10 || (later > 0 && odd) ? nil : time
    }

    /// 这几条收藏现在的样子（照 kb_items 的编号）：还在的看收藏本身，彻底删掉的看留下的来历
    func items(_ ids: some Collection<Int64>) throws -> [Int64: Knowledge.Item] {
        var found: [Int64: Knowledge.Item] = [:]
        for chunk in Self.chunks(Array(Set(ids))) {
            for row in try database.rows("""
                SELECT k.id, i.id, COALESCE(i.source, k.source), COALESCE(i.source_id, k.source_id),
                  CASE WHEN i.id IS NULL THEN k.author ELSE COALESCE(NULLIF(p.author_name, ''), i.author_handle) END,
                  CASE WHEN i.id IS NULL THEN k.title ELSE COALESCE(i.lead_translated, i.lead) END,
                  COALESCE(i.url, k.url), COALESCE(i.saved_at, k.saved_at), (i.trashed_at IS NOT NULL) + (i.archived IS NOT NULL), k.views, k.saves,
                  i.published_at
                FROM kb_items k LEFT JOIN items i ON i.id = k.item_id LEFT JOIN item_previews p ON p.item_id = i.id
                WHERE k.id IN (\(Self.marks(chunk.count)))
                """, chunk.map(SQLite.Value.integer)) {
                guard let id = row[0].integer, let source = row[2].text, let sourceId = row[3].text else { continue }
                let views = row[9].integer.map(Int.init), saves = row[10].integer.map(Int.init)
                found[id] = Knowledge.Item(key: source + "/" + sourceId, id: row[1].integer, source: source, sourceId: sourceId, author: row[4].text ?? "",
                                           title: Self.title(row[5].text ?? ""), savedAt: Self.date(row[7]),
                                           publishedAt: Self.published(row[11], saved: Self.date(row[7])), url: row[6].text ?? "",
                                           state: row[1].integer == nil ? .deleted : Self.state(row[8]),
                                           stats: views == nil && saves == nil ? nil : .init(views: views, saves: saves))
            }
        }
        return found
    }

    /// 推文没有标题，拿正文的第一行顶上；太长的截短
    static func title(_ lead: String) -> String {
        let line = lead.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return line.count > 80 ? String(line.prefix(79)) + "…" : line
    }

    // MARK: - 小件

    static func marks(_ count: Int) -> String { Array(repeating: "?", count: count).joined(separator: ", ") }

    /// 一句 SQL 里最多带这么多个参数
    static func chunks<Element>(_ all: [Element], of size: Int = 500) -> [[Element]] {
        stride(from: 0, to: all.count, by: size).map { Array(all[$0..<min($0 + size, all.count)]) }
    }

    static func date(_ value: SQLite.Value) -> Date { value.text.flatMap(CoreDatabase.date(from:)) ?? .distantPast }

    /// 存进表里的一栏 JSON：键排好序，同样的内容写出来一字不差
    static func json(_ value: some Encodable) throws -> SQLite.Value {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return .text(String(decoding: try encoder.encode(value), as: UTF8.self))
    }

    static func read<Value: Decodable>(_ type: Value.Type, _ json: SQLite.Value?) -> Value? {
        json?.text.flatMap { try? JSONDecoder().decode(type, from: Data($0.utf8)) }
    }
}

/// 一行里用户改过的和 AI 写的：显示用户的，AI 的留着给「换回 AI 写的」
struct OwnedRow {
    let row: KnowledgeTable.Row
    let mine: [String: String]

    init(_ row: KnowledgeTable.Row) {
        self.row = row
        mine = KnowledgeTable.mine(row["mine"]?.text)
    }

    /// 给用户看的那份
    subscript(_ field: String) -> String? { mine[field] ?? row[field]?.text }
    func int(_ field: String) -> Int64 { row[field]?.integer ?? 0 }
    func date(_ field: String) -> Date { KnowledgeStore.date(row[field] ?? .null) }
    func has(_ field: String) -> Bool { row[field] ?? .null != .null }

    /// 用户定过的几栏，照 fields 的先后
    func edited(_ fields: [String]) -> [String] { fields.filter { mine[$0] != nil } }
    /// 其中 AI 写过的，原来写的是什么；一样都没有是 nil
    func written(_ fields: [String]) -> [String: String]? {
        let kept = edited(fields).reduce(into: [String: String]()) { kept, field in
            if let text = row[field]?.text, !text.isEmpty { kept[field] = text }
        }
        return kept.isEmpty ? nil : kept
    }
}
