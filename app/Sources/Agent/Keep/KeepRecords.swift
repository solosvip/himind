import Foundation
import Shared

/// 聊着整理的一回（知识库第 42 张）：聊的是哪几条收藏，要补进、写成的是哪一页，头一回找到的沾边的几样。一问一问都照它拼，himind 重开过也接得上
struct KeepTalk: Equatable, Sendable {
    /// 头一回找到的：沾边的几条收藏、几页。后面不再找，聊着聊着材料才不会变
    struct Found: Codable, Equatable, Sendable {
        var near: [String] = []
        var pages: [String] = []
    }

    let id: Int64
    /// 来源/平台编号
    var items: [String]
    var topic: String?
    var found: Found?
}

/// 写成的一回（kb_keeps）：它说了什么看法、给了哪几句回话、他回的是什么、写成了哪一页。以后定整理的规矩只照它看
struct KeepTurn: Sendable {
    /// 改了一条收藏的原因、分类：以前摆一屏的时候一起改的，撤的时候照它退
    struct Relabel: Codable, Equatable, Sendable {
        var item: Int64
        var edit: Edit
    }

    /// 没写进来的一条：题目、为什么。以前摆一屏的时候记的
    struct Left: Codable, Equatable, Sendable {
        var title: String
        var why: String
    }

    var line: Int64
    /// 开头的那条收藏，在知识库里的编号
    var item: Int64
    var told: String
    var offered: [String]
    /// 他回的话，照先后
    var said: [String]
    var model: String
    /// 知识库的哪一回、哪一页
    var turn: String
    var topic: String
    /// 给它看过哪几条：以后说「又有几条相关的」时不再算它们
    var seen: [String]

    /// 记在页底的：点的那几句和他自己写的分开
    var picked: [Knowledge.Chosen] {
        let clicked = said.filter(offered.contains)
        return clicked.isEmpty ? [] : [.init(title: "你回的", texts: clicked, advised: nil)]
    }
    var wrote: String? { said.filter { !offered.contains($0) }.joined(separator: "\n").orNil }
}

/// 上面两样怎么存取（keep_talks、keep_talk_lines、kb_keeps、kb_keep_pages）。写成的几页在知识库自己那几张表里
struct KeepRecords {
    /// 一回里的一句：他说的、它答的、给他的回话
    struct Said: Equatable, Sendable {
        var said: String, answer: String
        var replies: [String] = []
        /// 这一句写成过一页，没撤
        var hasWritten = false
    }

    let database: SQLite

    // MARK: - 一回聊

    func begin(_ items: [String], topic: String?, in talk: Int64) throws -> Int64 {
        try database.execute("INSERT INTO keep_talks (talk_id, items, topic) VALUES (?, ?, ?)",
                             [.integer(talk), try KnowledgeStore.json(items), topic.map(SQLite.Value.text) ?? .null])
        return try last()
    }

    /// 这一句属于哪一回
    func join(_ line: Int64, to keep: Int64) throws {
        try database.execute("INSERT OR REPLACE INTO keep_talk_lines (line_id, keep, replies) VALUES (?, ?, '[]')", [.integer(line), .integer(keep)])
    }

    func leave(_ line: Int64) throws { try database.execute("DELETE FROM keep_talk_lines WHERE line_id = ?", [.integer(line)]) }

    /// 答完了给他的几句回话
    func give(_ replies: [String], on line: Int64) throws {
        try database.execute("UPDATE keep_talk_lines SET replies = ? WHERE line_id = ?", [try KnowledgeStore.json(replies), .integer(line)])
    }

    func replies(of line: Int64) throws -> [String] {
        let found = try database.rows("SELECT replies FROM keep_talk_lines WHERE line_id = ?", [.integer(line)]).first
        return found.flatMap { KnowledgeStore.read([String].self, $0[0]) } ?? []
    }

    /// 它的上一句在聊哪一回：上一句不在聊的是 nil
    func going(before line: AssistantRecords.Line) throws -> KeepTalk? {
        try talk("""
            WHERE k.id = (SELECT m.keep FROM keep_talk_lines m WHERE m.line_id =
              (SELECT MAX(l.id) FROM assistant_lines l WHERE l.talk_id = ? AND l.id < ?))
            """, [.integer(line.talk), .integer(line.id)])
    }

    /// 这段聊天里最近聊过这几条的那一回
    func latest(about items: [String], in talk: Int64) throws -> KeepTalk? {
        try self.talk("WHERE k.talk_id = ? AND k.items = ? ORDER BY k.id DESC LIMIT 1", [.integer(talk), try KnowledgeStore.json(items)])
    }

    func talk(of line: Int64) throws -> KeepTalk? { try talk("WHERE k.id = (SELECT m.keep FROM keep_talk_lines m WHERE m.line_id = ?)", [.integer(line)]) }

    private func talk(_ which: String, _ values: [SQLite.Value]) throws -> KeepTalk? {
        try database.rows("SELECT k.id, k.items, k.topic, k.found FROM keep_talks k \(which)", values).first.flatMap { row in
            guard let id = row[0].integer, let items = KnowledgeStore.read([String].self, row[1]) else { return nil }
            return .init(id: id, items: items, topic: row[2].text, found: KnowledgeStore.read(KeepTalk.Found.self, row[3]))
        }
    }

    func update(_ talk: KeepTalk) throws {
        try database.execute("UPDATE keep_talks SET topic = ?, found = ? WHERE id = ?",
                             [talk.topic.map(SQLite.Value.text) ?? .null, try talk.found.map { try KnowledgeStore.json($0) } ?? .null, .integer(talk.id)])
    }

    /// 这一回说过的几句，从早到晚：他说的、它答的、给他的回话。头一句是点的那一下
    func said(in talk: KeepTalk, before line: Int64) throws -> [Said] {
        try database.rows("""
            SELECT l.said, l.answer, m.replies, EXISTS (SELECT 1 FROM kb_keeps k JOIN kb_turns t ON t.id = k.turn
              WHERE k.line_id = l.id AND k.undone_at IS NULL AND t.undone_at IS NULL)
            FROM keep_talk_lines m JOIN assistant_lines l ON l.id = m.line_id WHERE m.keep = ? AND l.id < ? ORDER BY l.id
            """, [.integer(talk.id), .integer(line)]).map { row in
                .init(said: row[0].text ?? "", answer: row[1].text ?? "", replies: KnowledgeStore.read([String].self, row[2]) ?? [],
                      hasWritten: row[3].integer == 1)
            }
    }

    // MARK: - 写成的一回

    func add(_ turn: KeepTurn, at time: Date) throws {
        func text(_ value: some Encodable) throws -> SQLite.Value { try KnowledgeStore.json(value) }
        // 空着的几栏是以前摆一屏的时候记的
        try database.execute("""
            INSERT INTO kb_keeps (line_id, item, at, told, offered, passed, picks, picked, said, guides, model, turn, edits, seen)
            VALUES (?, ?, ?, ?, ?, '[]', '{}', ?, ?, '[]', ?, ?, '[]', ?)
            """, [.integer(turn.line), .integer(turn.item), Self.stamp(time), .text(turn.told), try text(turn.offered), try text(turn.picked),
                  .optional(turn.wrote), .text(turn.model), .text(turn.turn), try text(turn.seen)])
        try database.execute("INSERT INTO kb_keep_pages (keep, topic, makes, left) VALUES (?, ?, '', '[]')", [.integer(try last()), .text(turn.topic)])
    }

    /// 这一句写的那一回：哪一回知识库改动、改过哪几条收藏的原因和分类、撤了没有
    func turn(by line: Int64) throws -> (id: Int64, turn: String?, edits: [KeepTurn.Relabel], isUndone: Bool)? {
        let found = "SELECT id, turn, edits, undone_at FROM kb_keeps WHERE line_id = ? ORDER BY id DESC LIMIT 1"
        return try database.rows(found, [.integer(line)]).first.flatMap { row in
            row[0].integer.map { ($0, row[1].text, KnowledgeStore.read([KeepTurn.Relabel].self, row[2]) ?? [], row[3] != .null) }
        }
    }

    func undo(_ id: Int64, at time: Date) throws {
        try database.execute("UPDATE kb_keeps SET undone_at = ? WHERE id = ?", [Self.stamp(time), .integer(id)])
    }

    /// 删掉的记录，撤回不了的留三十天再真的删
    func sweep(before time: Date) throws {
        try database.execute("""
            DELETE FROM kb_keeps WHERE EXISTS (SELECT 1 FROM kb_turns t WHERE t.id = dropped_by AND t.undone_at IS NULL AND t.at < ?)
            """, [Self.stamp(time)])
    }

    private func last() throws -> Int64 { try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0 }
    private static func stamp(_ time: Date) -> SQLite.Value { .text(CoreDatabase.timestamp(time)) }
}
