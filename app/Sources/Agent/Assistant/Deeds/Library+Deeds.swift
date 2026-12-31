import Foundation
import Shared

// 助手替他点的几样怎么记（DeedRecords）。变了要让窗口知道的，推送里说一声。
extension Library {
    func addDeed(_ new: DeedRecords.New, line: Int64) throws -> DeedRecords.Row {
        let row = try database.together {
            let row = try database.deeds.add(new, line: line, at: now())
            if row.state == .waiting { try database.deeds.replace(row, at: now()) }
            return row
        }
        changes.recordAssistant()
        return row
    }

    func deed(_ id: Int64) throws -> DeedRecords.Row? { try database.deeds.row(id) }

    func deeds(of lines: [Int64]) throws -> [Int64: [DeedRecords.Row]] { try database.deeds.rows(of: lines) }

    /// picked：是他点的
    func setDeed(_ id: Int64, _ state: DeedRecords.State, back: [DeedCall]? = nil, problem: String? = nil, picked: Bool = false) throws {
        try database.deeds.set(id, state, back: back, problem: problem, picked: picked, at: now())
        changes.recordAssistant()
    }

    /// 他点了备好的一样。已经点过的回 false，什么都不动
    func pickDeed(_ id: Int64, _ state: DeedRecords.State) throws -> Bool {
        guard try database.deeds.row(id)?.state == .waiting else { return false }
        try setDeed(id, state, picked: true)
        return true
    }

    func settleLostDeeds() throws { try database.deeds.settleLost(at: now()) }

    /// 上一句以后他点过哪几样、还有哪几样没点：开着会话的看不到按钮，写在这一句的附注里。接在「他」后面
    func deedsHeard() throws -> [String] {
        guard let talk = try database.assistant.current(), let last = try database.assistant.lines(of: talk.id).last else { return [] }
        let rows = try database.deeds.rows(of: try database.assistant.lines(of: talk.id).map(\.id)).values.joined().sorted { $0.id < $1.id }
        let picked = rows.filter { ($0.pickedAt ?? .distantPast) > last.askedAt }, waiting = rows.filter { $0.state == .waiting }
        return [("刚才点了你备好的：", picked), ("还没有点你备好的：", waiting)].compactMap { lead, some in
            some.isEmpty ? nil : lead + some.suffix(8).map(\.told).joined(separator: "、")
        }
    }
}
