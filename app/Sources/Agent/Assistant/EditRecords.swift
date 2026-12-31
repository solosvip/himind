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
        /// 开始的时候还有几条没分类、每一类几条；每日检查的是看了什么
        var was: Was?
        var problem: String?
        let beganAt: Date
    }

    struct Was: Codable, Equatable, Sendable {
        var unsorted: Int
        var counts: [Int64: Int]
        var looked: EditAPI.Looked?
    }

    /// 一处。edit 是空的：拿不准，没动，options 是像的那几类
    struct Row: Sendable, Equatable {
        enum State: String, Codable, Sendable { case done, undone, unsure }

        let id: Int64, batch: Int64
        /// 哪条收藏；改分类自己的没有
        let item: Int64?
        var edit: Edit?
        var options: [ItemCategories.Place] = []
        var why: String?
        var state: State
        /// 每日检查列的，他点了不改
        var declined = false
    }

    private struct What: Codable {
        var edit: Edit?
        var options: [ItemCategories.Place]?
    }

    /// 照标注重做的一处：改以前什么样，撤这一句时换回去
    struct Redo: Sendable, Equatable {
        struct Was: Codable, Sendable, Equatable {
            var edit: Edit?
            var why: String?
            var state: Row.State
        }

        let id: Int64
        /// 改的是哪一处、他指着的是哪一处（跟着新建的分类没有）
        let change: Int64, noted: Int64?
        var note: String?
        /// nil 是这回新加的一处
        var was: Was?
        /// 改完以后那一处算改了，还是退回了原来的样子
        var became: Row.State
        /// 撤了，或者后来他自己又换过
        var over = false
    }

    let database: SQLite

    // MARK: - 一批

    /// 开始一批；line 空着的是没有哪一句叫它做（每日检查）。还记着「正在做」的是上回做到一半 himind 关了的。
    /// 每日检查和聊天里叫它归类会撞在一起，各清各的
    func begin(_ kind: Kind, _ title: String, line: Int64?, model: String, total: Int = 0, was: Was, at time: Date) throws -> Int64 {
        try database.execute("UPDATE assistant_batches SET state = 'stopped', ended_at = ? WHERE state = 'running' AND (kind = 'check') = ?",
                             [Self.stamp(time), .integer(kind == .check ? 1 : 0)])
        try database.execute("""
            INSERT INTO assistant_batches (line_id, kind, title, model, state, total, was, began_at) VALUES (?, ?, ?, ?, 'running', ?, ?, ?)
            """, [line.map { .integer($0) } ?? .null, .text(kind.rawValue), .text(title), .text(model), .integer(Int64(total)),
                  try KnowledgeStore.json(was), Self.stamp(time)])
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
    /// 最近几批，和一共几批。一处都没有的不算，正在做的（busy）算；每日检查的只列以前那几张里他点过「改」的：眼下这一张有自己的一页
    func recent(_ most: Int, busy: [Int64]) throws -> (batches: [Batch], total: Int) {
        let which = """
            CASE kind WHEN 'check' THEN id != (SELECT MAX(id) FROM assistant_batches WHERE kind = 'check')
                AND EXISTS (SELECT 1 FROM assistant_changes WHERE batch_id = assistant_batches.id AND state = 'done')
              ELSE id IN (\(KnowledgeStore.marks(busy.count))) OR EXISTS (SELECT 1 FROM assistant_changes WHERE batch_id = assistant_batches.id) END
            """, busy = busy.map { SQLite.Value.integer($0) }
        return (try batches("\(which) ORDER BY id DESC LIMIT ?", busy + [.integer(Int64(most))]),
                Int(try database.rows("SELECT COUNT(*) FROM assistant_batches WHERE \(which)", busy)[0][0].integer ?? 0))
    }

    /// 这几批各是他说的哪一句叫它改的；那段聊天没有了的不在里面
    func said(_ batches: [Batch]) throws -> [Int64: String] {
        let lines = batches.compactMap(\.line)
        guard !lines.isEmpty else { return [:] }
        let said = try database.rows("SELECT id, said FROM assistant_lines WHERE id IN (\(KnowledgeStore.marks(lines.count)))", lines.map { .integer($0) })
            .reduce(into: [Int64: String]()) { if let id = $1[0].integer { $0[id] = $1[1].text } }
        return batches.reduce(into: [:]) { $0[$1.id] = $1.line.flatMap { said[$0] } }
    }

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
            SELECT c.batch_id, SUM(\(Self.state) = 'done'), SUM(\(Self.state) = 'undone' AND c.declined_at IS NULL), SUM(\(Self.state) = 'unsure')
            \(Self.changes)
            WHERE c.batch_id IN (\(KnowledgeStore.marks(ids.count))) GROUP BY c.batch_id
            """, ids.map { .integer($0) }).reduce(into: [:]) { tallies, row in
            if let id = row[0].integer { tallies[id] = (Int(row[1].integer ?? 0), Int(row[2].integer ?? 0), Int(row[3].integer ?? 0)) }
        }
    }

    // MARK: - 一处处

    /// state 不写的是已经改了的；edit 空着的是拿不准
    @discardableResult
    func add(_ edit: Edit?, item: Int64?, options: [ItemCategories.Place] = [], why: String?, to batch: Int64, as state: Row.State = .done,
             at time: Date) throws -> Int64 {
        try database.execute("INSERT INTO assistant_changes (batch_id, item_id, change, why, state, changed_at) VALUES (?, ?, ?, ?, ?, ?)",
                             [.integer(batch), item.map { .integer($0) } ?? .null, try Self.what(edit, options), .optional(why),
                              .text((edit == nil ? .unsure : state).rawValue), Self.stamp(time)])
        return try last()
    }

    func set(_ row: Row, at time: Date) throws {
        // 又改了的，就不是「不改」了
        try database.execute("""
            UPDATE assistant_changes SET change = ?1, why = ?2, state = ?3, changed_at = ?4,
              declined_at = CASE ?3 WHEN 'done' THEN NULL ELSE declined_at END WHERE id = ?5
            """, [try Self.what(row.edit, row.options), .optional(row.why), .text(row.state.rawValue), Self.stamp(time), .integer(row.id)])
    }

    /// 改知识库的一处算不算数，看知识库自己的那一回退没退（KnownEdit）：他在「最近更新」里退的、恢复的，这里都跟着变
    static let state = "CASE WHEN t.id IS NULL THEN c.state WHEN t.undone_at IS NULL THEN 'done' ELSE 'undone' END"
    static let changes = "FROM assistant_changes c LEFT JOIN kb_turns t ON t.id = json_extract(c.change, '$.edit.known._0.turn')"

    /// 一批的每一处，先改的在前
    func rows(of batch: Int64) throws -> [Row] { try rows("c.batch_id = ? ORDER BY c.id", [.integer(batch)]) }
    func row(_ id: Int64) throws -> Row? { try rows("c.id = ?", [.integer(id)]).first }

    private func rows(_ which: String, _ values: [SQLite.Value]) throws -> [Row] {
        let columns = "c.id, c.batch_id, c.item_id, c.change, c.why, \(Self.state), c.declined_at"
        return try database.rows("SELECT \(columns) \(Self.changes) WHERE \(which)", values).compactMap { row in
            guard let id = row[0].integer, let batch = row[1].integer, let state = row[5].text.flatMap(Row.State.init),
                  let what = KnowledgeStore.read(What.self, row[3]) else { return nil }
            return Row(id: id, batch: batch, item: row[2].integer, edit: what.edit, options: what.options ?? [], why: row[4].text, state: state,
                       declined: row[6].text != nil)
        }
    }

    /// 知识库这一处的这几个字是助手写上去的，不是用户自己改的。text 是 nil 只问它动没动过
    func hasWritten(_ spot: String, _ text: String?) throws -> Bool {
        let known = "json_extract(change, '$.edit.known._0"
        return try !database.rows("""
            SELECT 1 FROM assistant_changes WHERE (\(known).spot') = ?1 OR \(known).topic') = ?1) AND (?2 IS NULL OR \(known).to') = ?2) LIMIT 1
            """, [.text(spot), .optional(text)]).isEmpty
    }

    // MARK: - 照标注重做的

    func add(_ redo: Redo, line: Int64, at time: Date) throws {
        try database.execute("INSERT INTO assistant_redos (change_id, noted_id, line_id, note, was, became, at) VALUES (?, ?, ?, ?, ?, ?, ?)",
                             [.integer(redo.change), redo.noted.map { .integer($0) } ?? .null, .integer(line), .optional(redo.note),
                              try redo.was.map(KnowledgeStore.json) ?? .null, .text(redo.became.rawValue), Self.stamp(time)])
    }

    /// 聊天里这一句照标注改的，先改的在前；撤了的也在
    func redos(by line: Int64) throws -> [Redo] { try redos("line_id = ? ORDER BY id", [.integer(line)]) }
    /// 这一批里照标注改过、还算数的，先改的在前
    func redos(of batch: Int64) throws -> [Redo] {
        try redos("undone_at IS NULL AND change_id IN (SELECT id FROM assistant_changes WHERE batch_id = ?) ORDER BY id", [.integer(batch)])
    }

    private func redos(_ which: String, _ values: [SQLite.Value]) throws -> [Redo] {
        try database.rows("SELECT id, change_id, noted_id, note, was, became, undone_at FROM assistant_redos WHERE \(which)", values).compactMap { row in
            guard let id = row[0].integer, let change = row[1].integer, let became = row[5].text.flatMap(Row.State.init) else { return nil }
            return Redo(id: id, change: change, noted: row[2].integer, note: row[3].text, was: KnowledgeStore.read(Redo.Was.self, row[4]), became: became,
                        over: row[6].text != nil)
        }
    }

    func endRedo(_ id: Int64, at time: Date) throws {
        try database.execute("UPDATE assistant_redos SET undone_at = ? WHERE id = ?", [Self.stamp(time), .integer(id)])
    }

    /// 他自己又换过这一处了：前面照标注改的不再撤
    func endRedos(of change: Int64, at time: Date) throws {
        try database.execute("UPDATE assistant_redos SET undone_at = ? WHERE change_id = ? AND undone_at IS NULL", [Self.stamp(time), .integer(change)])
    }

    private static func what(_ edit: Edit?, _ options: [ItemCategories.Place]) throws -> SQLite.Value {
        try KnowledgeStore.json(What(edit: edit, options: options.isEmpty ? nil : options))
    }

    private func last() throws -> Int64 { try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0 }
    private static func stamp(_ time: Date) -> SQLite.Value { .text(CoreDatabase.timestamp(time)) }
}
