import Foundation
import Shared

/// 几条路照先后叫下来怎么样：没成的接着叫下一条，连着几条都不成就停。
struct DeedWork: Sendable {
    private(set) var done = 0
    /// 没轮到叫的
    private(set) var left = 0
    private(set) var problems: [String] = []
    /// 最后一条的回话
    private(set) var reply = JSONValue.null
    /// 怎么退回去，照退的先后
    private(set) var back: [DeedCall] = []
    private var isStopped = false

    private static let patience = 3

    /// back：动手以前算好的退法；回话里带着撤销编号的，照编号退
    static func run(_ calls: [DeedCall], back: [DeedCall] = [], _ door: DeedDoor) async -> DeedWork {
        var work = DeedWork(), inRow = 0
        for (at, call) in calls.enumerated() {
            guard !Task.isCancelled, inRow < patience else {
                work.left = calls.count - at
                break
            }
            do {
                work.reply = try await door.ask(call)
                (work.done, inRow) = (work.done + 1, 0)
                if let undo = Self.undoing(call, work.reply) { work.back.insert(undo, at: 0) }
            } catch where Task.isCancelled { work.left = calls.count - at } catch {
                work.problems.append((error as? Rejection)?.message ?? "himind 出错了")
                inRow += 1
            }
        }
        work.isStopped = Task.isCancelled && work.left > 0
        if work.back.isEmpty, work.done > 0 { work.back = back }
        return work
    }

    private static func undoing(_ call: DeedCall, _ reply: JSONValue) -> DeedCall? {
        if let undo = reply["undo"].int { return .init(.post(TrashAPI.undo), ["undo": .int(undo)]) }
        guard call.path == KnowledgeAPI.change, let turn = reply["turn"].string else { return nil }
        return .init(.post(KnowledgeAPI.change), ["op": .string("undo"), "turn": .string(turn)])
    }

    var state: DeedRecords.State { problem == nil ? .done : .failed }

    /// 没做成、没做完的是为什么；都做成了是 nil
    var problem: String? {
        let why = isStopped ? "已停止" : problems.first
        guard let why else { return nil }
        guard done > 0 || problems.count + left > 1 else { return why }
        let counts = [done > 0 ? "\(done) 项已完成" : nil, problems.isEmpty ? nil : "\(problems.count) 项未完成", left > 0 ? "\(left) 项未执行" : nil]
        return counts.compactMap(\.self).joined(separator: "，") + "：" + why
    }
}

extension Deed {
    /// 要他点头的是为什么；不用的是 nil
    func why(_ filled: DeedFilled, _ door: DeedDoor) async throws -> String? {
        if let why = try await asks?(filled, door) { return why }
        if case .ask(let why) = weight { return why }
        return nil
    }

    /// 动手以前先算好怎么退；算不出来的就是退不了
    func undoing(_ filled: DeedFilled, _ door: DeedDoor) async -> [DeedCall] {
        do { return try await back?(filled, door) ?? [] } catch {
            AgentLog.write("助手：「\(name)」怎么退回去没算出来：\(error)")
            return []
        }
    }
}
