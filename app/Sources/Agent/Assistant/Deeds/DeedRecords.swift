import Foundation
import Shared

/// 替他点的几样（核心库的 assistant_deeds，docs/adr/0031）：哪一句叫的、走哪几条路、怎么退回去。备好没点的一直留着，后台重开也点得着。
struct DeedRecords {
    typealias State = AssistantAPI.Deed.State

    struct Row: Equatable, Sendable {
        let id: Int64, line: Int64
        let name: String, title: String
        var detail: String?
        var state: State
        /// 单子原样：点了「执行」以后照它再认一遍现在是什么样
        var said: JSONValue
        var calls: [DeedCall], back: [DeedCall]
        var going: AssistantAPI.Going?
        var problem: String?
        /// 他什么时候点的「执行」「取消」「撤销」
        var pickedAt: Date?

        var shown: AssistantAPI.Deed {
            .init(id: id, title: title, detail: state == .waiting ? detail : nil, state: state, problem: problem,
                  undoable: [.done, .failed].contains(state) && !back.isEmpty ? true : nil, going: going)
        }

        /// 写给助手看的：做到哪一步了
        var told: String {
            let how = switch state {
            case .waiting: "备好了，他还没有点"
            case .doing: "正在做"
            case .done: going != nil ? "带他去了" : back.isEmpty ? "做好了" : "做好了，退回去写 d\(id)"
            case .failed: "没有做成：\(problem ?? "原因不明")"
            case .declined: "他点了「取消」，没有做"
            case .undone: "已经撤销，退回去了"
            }
            return "\(title)（\(how)）"
        }
    }

    struct New: Sendable {
        var name: String, title: String
        var detail: String?
        var state: State
        var said: JSONValue
        var calls: [DeedCall] = []
        var going: AssistantAPI.Going?
    }

    let database: SQLite
    private static let columns = "id, line_id, name, title, detail, state, said, calls, back, going, problem, picked_at"

    func add(_ new: New, line: Int64, at time: Date) throws -> Row {
        let ended: SQLite.Value = [.waiting, .doing].contains(new.state) ? .null : .text(CoreDatabase.timestamp(time))
        try database.execute("""
            INSERT INTO assistant_deeds (line_id, name, title, detail, state, said, calls, going, made_at, ended_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [.integer(line), .text(new.name), .text(new.title), .optional(new.detail), .text(new.state.rawValue), try KnowledgeStore.json(new.said),
                  try KnowledgeStore.json(new.calls), try new.going.map(KnowledgeStore.json) ?? .null, .text(CoreDatabase.timestamp(time)), ended])
        guard let row = try rows("line_id = ? ORDER BY id DESC LIMIT 1", [.integer(line)]).first else { throw SQLite.Failure(description: "替他点的一样没有存上") }
        return row
    }

    /// 一样的又备了一回：旧的那颗按钮不用再点
    func replace(_ row: Row, at time: Date) throws {
        try database.execute("UPDATE assistant_deeds SET state = 'declined', ended_at = ? WHERE state = 'waiting' AND name = ? AND title = ? AND id < ?",
                             [.text(CoreDatabase.timestamp(time)), .text(row.name), .text(row.title), .integer(row.id)])
    }

    func row(_ id: Int64) throws -> Row? { try rows("id = ?", [.integer(id)]).first }

    /// 这几句各叫了哪几样，照先后
    func rows(of lines: [Int64]) throws -> [Int64: [Row]] {
        guard !lines.isEmpty else { return [:] }
        return Dictionary(grouping: try rows("line_id IN (\(KnowledgeStore.marks(lines.count))) ORDER BY id", lines.map { .integer($0) }), by: \.line)
    }

    private func rows(_ which: String, _ values: [SQLite.Value]) throws -> [Row] {
        try database.rows("SELECT \(Self.columns) FROM assistant_deeds WHERE \(which)", values).compactMap { row in
            guard let id = row[0].integer, let line = row[1].integer, let state = row[5].text.flatMap(State.init) else { return nil }
            return Row(id: id, line: line, name: row[2].text ?? "", title: row[3].text ?? "", detail: row[4].text, state: state,
                       said: KnowledgeStore.read(JSONValue.self, row[6]) ?? .null, calls: KnowledgeStore.read([DeedCall].self, row[7]) ?? [],
                       back: KnowledgeStore.read([DeedCall].self, row[8]) ?? [], going: KnowledgeStore.read(AssistantAPI.Going.self, row[9]),
                           problem: row[10].text,
                       pickedAt: row[11].text.flatMap(CoreDatabase.date))
        }
    }

    func set(_ id: Int64, _ state: State, calls: [DeedCall]? = nil, back: [DeedCall]? = nil, problem: String? = nil, picked: Bool = false,
        at time: Date) throws {
        let now = SQLite.Value.text(CoreDatabase.timestamp(time))
        try database.execute("""
            UPDATE assistant_deeds SET state = ?, problem = ?, calls = COALESCE(?, calls), back = COALESCE(?, back), picked_at = COALESCE(?, picked_at),
                ended_at = ?
            WHERE id = ?
            """, [.text(state.rawValue), .optional(problem), try calls.map(KnowledgeStore.json) ?? .null, try back.map(KnowledgeStore.json) ?? .null,
                  picked ? now : .null, [.waiting, .doing].contains(state) ? .null : now, .integer(id)])
    }

    /// 上回后台退出时做到一半的：不知道成没成，照实说
    func settleLost(at time: Date) throws {
        try database.execute("UPDATE assistant_deeds SET state = 'failed', problem = ?, ended_at = ? WHERE state = 'doing'",
                             [.text("做到一半时 himind 退出了，不确定是否完成"), .text(CoreDatabase.timestamp(time))])
    }
}
