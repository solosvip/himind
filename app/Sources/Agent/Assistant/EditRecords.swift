import Foundation
import Shared

/// 助手改过的（核心库的 assistant_batches、assistant_changes，docs/adr/0028）：用户说一句，改的算一批；一批里一处一行，记着原来的样子。
struct EditRecords {
    typealias Kind = EditAPI.Kind
    typealias State = EditAPI.Batch.State

    struct Batch: Sendable, Equatable {
        let id: Int64
        /// 聊天里的哪一句叫它改的；那段聊天没有了是 nil
        let line: Int64?
        let kind: Kind
        var title: String
        var state: State
        /// 整理的：一共几条、看了几条
        var total = 0, seen = 0
        /// 开始的时候还有几条没分类、每一类几条
        var was: Was?
        var problem: String?
        let beganAt: Date
    }

    struct Was: Codable, Equatable, Sendable {
        var unsorted: Int
        var counts: [Int64: Int]
    }

    /// 一处。edit 是空的：拿不准，没动，options 是像的那几类
    struct Row: Sendable, Equatable {
        enum State: String, Sendable { case done, undone, unsure }

        let id: Int64, batch: Int64
        /// 哪条收藏；改分类自己的没有
        let item: Int64?
        var edit: Edit?
        var options: [ItemCategories.Place] = []
        var why: String?
        var state: State
    }

    private struct What: Codable {
        var edit: Edit?
        var options: [ItemCategories.Place]?
    }

    let database: SQLite

    // MARK: - 一批

    /// 开始一批。还记着「正在做」的是上回做到一半 himind 关了的
    func begin(_ kind: Kind, _ title: String, line: Int64, model: String, total: Int = 0, was: Was, at time: Date) throws -> Int64 {
        try database.execute("UPDATE assistant_batches SET state = 'stopped', ended_at = ? WHERE state = 'running'", [Self.stamp(time)])
        try database.execute("""
            INSERT INTO assistant_batches (line_id, kind, title, model, state, total, was, began_at) VALUES (?, ?, ?, ?, 'running', ?, ?, ?)
            """, [.integer(line), .text(kind.rawValue), .text(title), .text(model), .integer(Int64(total)), try KnowledgeStore.json(was), Self.stamp(time)])
        return try last()
    }

    func rename(_ id: Int64, to title: String) throws {
        try database.execute("UPDATE assistant_batches SET title = ? WHERE id = ?", [.text(title), .integer(id)])
    }

    func see(_ id: Int64, _ seen: Int) throws {
        try database.execute("UPDATE assistant_batches SET seen = ? WHERE id = ?", [.integer(Int64(seen)), .integer(id)])
    }

    func end(_ id: Int64, _ state: State, problem: String? = nil, at time: Date) throws {
        try database.execute("UPDATE assistant_batches SET state = ?, problem = ?, ended_at = ? WHERE id = ?",
                             [.text(state.rawValue), .optional(problem), Self.stamp(time), .integer(id)])
    }

    /// 一处都没有的不留
    func clear(_ id: Int64) throws {
        try database.execute("DELETE FROM assistant_batches WHERE id = ?1 AND NOT EXISTS (SELECT 1 FROM assistant_changes WHERE batch_id = ?1)",
                             [.integer(id)])
    }

    func batch(_ id: Int64) throws -> Batch? { try batches("id = ?", [.integer(id)]).first }
    /// 聊天里这一句叫它改的，先改的在前
    func batches(by line: Int64) throws -> [Batch] { try batches("line_id = ? ORDER BY id", [.integer(line)]) }
    func recent(_ most: Int) throws -> [Batch] { try batches("1 ORDER BY id DESC LIMIT ?", [.integer(Int64(most))]) }

    private func batches(_ which: String, _ values: [SQLite.Value]) throws -> [Batch] {
        let columns = "id, line_id, kind, title, state, total, seen, was, problem, began_at"
        return try database.rows("SELECT \(columns) FROM assistant_batches WHERE \(which)", values).compactMap { row in
            guard let id = row[0].integer, let kind = row[2].text.flatMap(Kind.init), let state = row[4].text.flatMap(State.init) else { return nil }
            return Batch(id: id, line: row[1].integer, kind: kind, title: row[3].text ?? "", state: state, total: Int(row[5].integer ?? 0),
                         seen: Int(row[6].integer ?? 0), was: KnowledgeStore.read(Was.self, row[7]), problem: row[8].text,
                         beganAt: row[9].text.flatMap(CoreDatabase.date) ?? .distantPast)
        }
    }

    /// 这几批各改了几处、撤了几处、拿不准的几处
    func tallies(_ ids: [Int64]) throws -> [Int64: (done: Int, undone: Int, unsure: Int)] {
        guard !ids.isEmpty else { return [:] }
        return try database.rows("""
            SELECT batch_id, SUM(state = 'done'), SUM(state = 'undone'), SUM(state = 'unsure') FROM assistant_changes
            WHERE batch_id IN (\(KnowledgeStore.marks(ids.count))) GROUP BY batch_id
            """, ids.map { .integer($0) }).reduce(into: [:]) { tallies, row in
            if let id = row[0].integer { tallies[id] = (Int(row[1].integer ?? 0), Int(row[2].integer ?? 0), Int(row[3].integer ?? 0)) }
        }
    }

    // MARK: - 一处处

    @discardableResult
    func add(_ edit: Edit?, item: Int64?, options: [ItemCategories.Place] = [], why: String?, to batch: Int64, at time: Date) throws -> Int64 {
        try database.execute("INSERT INTO assistant_changes (batch_id, item_id, change, why, state, changed_at) VALUES (?, ?, ?, ?, ?, ?)",
                             [.integer(batch), item.map { .integer($0) } ?? .null, try Self.what(edit, options), .optional(why),
                              .text((edit == nil ? Row.State.unsure : .done).rawValue), Self.stamp(time)])
        return try last()
    }

    func set(_ row: Row, at time: Date) throws {
        try database.execute("UPDATE assistant_changes SET change = ?, state = ?, changed_at = ? WHERE id = ?",
                             [try Self.what(row.edit, row.options), .text(row.state.rawValue), Self.stamp(time), .integer(row.id)])
    }

    /// 一批的每一处，先改的在前
    func rows(of batch: Int64) throws -> [Row] { try rows("batch_id = ? ORDER BY id", [.integer(batch)]) }
    func row(_ id: Int64) throws -> Row? { try rows("id = ?", [.integer(id)]).first }

    private func rows(_ which: String, _ values: [SQLite.Value]) throws -> [Row] {
        try database.rows("SELECT id, batch_id, item_id, change, why, state FROM assistant_changes WHERE \(which)", values).compactMap { row in
            guard let id = row[0].integer, let batch = row[1].integer, let state = row[5].text.flatMap(Row.State.init),
                  let what = KnowledgeStore.read(What.self, row[3]) else { return nil }
            return Row(id: id, batch: batch, item: row[2].integer, edit: what.edit, options: what.options ?? [], why: row[4].text, state: state)
        }
    }

    private static func what(_ edit: Edit?, _ options: [ItemCategories.Place]) throws -> SQLite.Value {
        try KnowledgeStore.json(What(edit: edit, options: options.isEmpty ? nil : options))
    }

    private func last() throws -> Int64 { try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0 }
    private static func stamp(_ time: Date) -> SQLite.Value { .text(CoreDatabase.timestamp(time)) }
}
