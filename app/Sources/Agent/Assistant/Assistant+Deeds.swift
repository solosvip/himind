import Foundation
import Shared

// 他点了备好的一样（助手第 13 张）：执行、取消、停下、撤销。点了马上回，在后面做，做完推送里说一声。
extension Assistant {
    func pick(_ pick: AssistantAPI.Pick) async throws -> AssistantAPI.Line {
        try await settleDeeds()
        guard let row = try await library.deed(pick.id), let line = try await library.assistantLine(row.line) else { throw Rejection(status: 404,
            message: "没有这一项操作") }
        switch pick.choice {
        case .run:
            guard row.state == .waiting, acting[row.id] == nil else { throw Rejection(status: 409, message: "这项操作已处理过") }
            guard let deed = Deeds.named(row.name) else { throw Rejection(status: 409, message: "当前版本的 himind 不支持这项操作") }
            acting[row.id] = Task { await self.act(row, deed) }
        case .cancel:
            guard acting[row.id] == nil, try await library.pickDeed(row.id, .declined) else { throw Rejection(status: 409, message: "这项操作已处理过") }
        case .stop:
            acting[row.id]?.cancel()
            await acting[row.id]?.value
        case .undo:
            guard row.shown.undoable == true, acting[row.id] == nil else { throw Rejection(status: 409, message: "这项操作无法撤销") }
            let undoing = Task { await DeedWork.run(row.back, hands.door) }
            acting[row.id] = Task { _ = await undoing.value }
            defer { acting[row.id] = nil }
            let work = await undoing.value
            guard let problem = work.problem else {
                try await library.setDeed(row.id, .undone, picked: true)
                break
            }
            throw Rejection(status: 409, message: "未能撤销：\(problem)")
        }
        return try await shown(line)
    }

    /// 走的是备好时的那几条路：他看见的是哪几条，做的就是哪几条。怎么退照现在的样子算
    private func act(_ row: DeedRecords.Row, _ deed: Deed) async {
        defer { acting[row.id] = nil }
        // 连着点两下的，只有头一下算数
        guard (try? await library.pickDeed(row.id, .doing)) == true else { return }
        let door = hands.door, filled = try? await DeedReader(library: library, door: door).fill(deed, row.said)
        let back = if let filled { await deed.undoing(filled, door) } else { [DeedCall]() }
        let work = await DeedWork.run(row.calls, back: back, door)
        do { try await library.setDeed(row.id, work.state, back: work.back,
            problem: work.problem) } catch { AgentLog.write("助手：「\(row.title)」做完了没记上：\(error)") }
    }

    /// 给窗口的：点了「执行」、还没记上的也算在做
    func deeds(of line: Int64) async throws -> [AssistantAPI.Deed]? {
        try await library.deeds(of: [line])[line]?.map { row in
            var row = row
            if row.state == .waiting, acting[row.id] != nil { row.state = .doing }
            return row.shown
        }
    }

    /// 这回开起来头一次用到助手时：上回做到一半的先说清楚
    func settleDeeds() async throws {
        guard !isSettled else { return }
        isSettled = true
        try await library.settleLostDeeds()
    }

    func stopActing() async {
        for work in acting.values { work.cancel() }
        for work in acting.values { await work.value }
        hands.door.close()
    }
}
