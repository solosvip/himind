import Foundation
import Shared

/// 点「存到知识库」摆过的几屏（assistant_forms）、整理过的几回（kb_keeps、kb_keep_pages）。只管存取；写成的几页在知识库自己那几张表里。
struct KeepRecords {
    let database: SQLite

    // MARK: - 一屏

    /// 摆出来一屏：以前没交的都不再等他点
    func open(_ line: Int64, _ plan: KeepPlan, at time: Date, _ form: (Int64) -> AssistantFormAPI.Form) throws -> AssistantFormAPI.Form {
        try close(at: time)
        try database.execute("INSERT INTO assistant_forms (line_id, form, plan, made_at) VALUES (?, '', ?, ?)",
                             [.integer(line), try KnowledgeStore.json(plan), Self.stamp(time)])
        let id = try last(), made = form(id)
        try database.execute("UPDATE assistant_forms SET form = ? WHERE id = ?", [try Self.json(made), .integer(id)])
        return made
    }

    private func close(at time: Date) throws {
        try database.execute("UPDATE assistant_forms SET closed_at = ? WHERE closed_at IS NULL", [Self.stamp(time)])
    }

    /// 还等着他点的那一屏；line 是只看这一句的
    func waiting(_ id: Int64) throws -> KeepSheet? { try sheets("id = ? AND closed_at IS NULL", id).first }
    func waiting(on line: Int64) throws -> KeepSheet? { try sheets("line_id = ? AND closed_at IS NULL", line).first }
    /// 这一句摆过的一屏，交没交都算
    func sheet(on line: Int64) throws -> KeepSheet? { try sheets("line_id = ? ORDER BY id DESC LIMIT 1", line).first }

    private func sheets(_ which: String, _ value: Int64) throws -> [KeepSheet] {
        try database.rows("SELECT id, line_id, form, plan FROM assistant_forms WHERE \(which)", [.integer(value)]).compactMap { row in
            guard let id = row[0].integer, let line = row[1].integer, let form = Self.form(row[2].text),
                  let plan = KnowledgeStore.read(KeepPlan.self, row[3]) else { return nil }
            return KeepSheet(id: id, line: line, form: form, plan: plan)
        }
    }

    /// 交出来了：哪一句交的、点了什么
    func fill(_ id: Int64, by line: Int64, _ picks: KeepPicks, at time: Date) throws {
        try database.execute("UPDATE assistant_forms SET filled_by = ?, filled = ?, closed_at = ? WHERE id = ?",
                             [.integer(line), try KnowledgeStore.json(picks), Self.stamp(time), .integer(id)])
    }

    /// 没写成：那一屏摆回来，跟着没写成的这一句，再点一次就好
    func refill(_ id: Int64, on line: Int64) throws {
        guard try database.rows("SELECT 1 FROM assistant_forms WHERE closed_at IS NULL", []).isEmpty else { return }
        try database.execute("UPDATE assistant_forms SET line_id = ?, closed_at = NULL WHERE id = ?", [.integer(line), .integer(id)])
    }

    /// 另写的话分清以后，交出来的换成这样
    func settle(_ line: Int64, _ picks: KeepPicks) throws {
        try database.execute("UPDATE assistant_forms SET filled = ? WHERE filled_by = ?", [try KnowledgeStore.json(picks), .integer(line)])
    }

    /// 这一句交出去的是哪一屏、点了什么
    func filled(by line: Int64) throws -> (form: AssistantFormAPI.Form, picks: KeepPicks)? {
        try database.rows("SELECT form, filled FROM assistant_forms WHERE filled_by = ?", [.integer(line)]).first.flatMap { row in
            guard let form = Self.form(row[0].text), let picks = KnowledgeStore.read(KeepPicks.self, row[1]) else { return nil }
            return (form, picks)
        }
    }

    // MARK: - 一回

    func add(_ turn: KeepTurn, at time: Date) throws {
        func text(_ value: some Encodable) throws -> SQLite.Value { try KnowledgeStore.json(value) }
        try database.execute("""
            INSERT INTO kb_keeps (form_id, line_id, item, at, told, offered, passed, picks, picked, said, guides, model, turn, edits, seen)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [.integer(turn.form), .integer(turn.line), .integer(turn.item), Self.stamp(time), .text(turn.told), try text(turn.offered),
                  try text(turn.passed), try text(turn.picks), try text(turn.picks.chosen), .optional(turn.picks.text.orNil), try text(turn.guides),
                  .text(turn.model), .optional(turn.turn), try text(turn.edits), try text(turn.seen)])
        let id = try last()
        for page in turn.pages {
            try database.execute("INSERT OR REPLACE INTO kb_keep_pages (keep, topic, makes, left) VALUES (?, ?, ?, ?)",
                                 [.integer(id), .text(page.topic), .text(page.makes), try text(page.left)])
        }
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

    /// 最近存的几条，近的在前；废纸篓里的、标了「不给其他 AI 看」的不算
    func recent(_ most: Int) throws -> [Int64] {
        try database.rows("SELECT id FROM items WHERE trashed_at IS NULL AND withheld = 0 ORDER BY saved_at DESC, id DESC LIMIT ?", [.integer(Int64(most))])
            .compactMap { $0[0].integer }
    }

    private func last() throws -> Int64 { try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0 }
    private static func stamp(_ time: Date) -> SQLite.Value { .text(CoreDatabase.timestamp(time)) }

    // 一屏照发给窗口的写法存：键是下划线的，读回来用同一个
    private static func json(_ form: AssistantFormAPI.Form) throws -> SQLite.Value {
        .text(String(decoding: try WindowAPI.encoder.encode(form), as: UTF8.self))
    }
    private static func form(_ json: String?) -> AssistantFormAPI.Form? {
        json.flatMap { try? WindowAPI.decoder.decode(AssistantFormAPI.Form.self, from: Data($0.utf8)) }
    }
}
