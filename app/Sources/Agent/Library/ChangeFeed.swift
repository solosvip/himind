import Foundation
import Shared
import Synchronization

// 推送（规格「本地接口」）：后台有新东西（新收到、重新抓取过）时记一笔，等着的窗口马上拿到；没人等就攒着，
// 下次来问时一起给。只记在内存里、最近 kept 笔：后台重启了、窗口太久没来问，回 changed = nil，窗口全部重取。
final class ChangeFeed: Sendable {
    static let kept = 500

    /// 这次开起来的编号，窗口凭它认出后台重启过
    let instance = UUID().uuidString
    private let state = Mutex(State())

    private struct State {
        var seq = 0
        /// 第 seq - changes.count + 1 … seq 笔，各是哪条收藏、是不是内容变了（不是的只是标了已读、星标这些）
        var changes: [Change] = []
        var waiting: [UUID: CheckedContinuation<Void, Never>] = [:]
        /// 到点了、但还没排上的（计时比排队先到）：排的时候直接放行
        var expired: Set<UUID> = []
    }

    private struct Change {
        /// nil：不是哪条收藏，是分类名单变了（新建、改名、图标、说明、删掉、顺序、挪上一层；待定第 140 张）
        var id: Int64?
        var content: Bool
        /// 知识库动到的几页（主题、条目、方向各记自己的号）；这一笔是知识库的才有
        var knowledge: [String]?
        /// 提示词变了的几条；这一笔是提示词的才有
        var prompts: [Int64]?
        /// 和助手说的话变了（说了一句、答完了、停下、新对话）
        var assistant = false
    }

    /// 收件取回话前记下位置，写回时复用同一份变化记录核对，不另建一套版本表。
    var sequence: Int { state.withLock { $0.seq } }

    /// 那以后这几条的内容变过没有（只标了已读、星标的不算：标记不碰内容，写回不会盖掉它）
    func hasChanges(to ids: [Int64], since sequence: Int) -> Bool {
        guard !ids.isEmpty else { return false }
        return state.withLock { state in
            let oldest = state.seq - state.changes.count
            // 已经记不全（或者位置不对）时保守地跳过旧回话，不能据不完整记录判定资料没变。
            guard sequence >= oldest, sequence <= state.seq else { return true }
            return state.changes[(sequence - oldest)...].contains { change in change.content && change.id.map(ids.contains) == true }
        }
    }

    /// 这几条收藏变了；content 是 false 时只是标记（MarkAPI）变了
    func record(_ ids: [Int64], content: Bool = true) {
        add(ids.map { Change(id: $0, content: content) })
    }

    /// 分类名单变了：开着的窗口都再要一遍。从窗口外面改的（AI 经本地接口、别的窗口）不说，它就一直不知道
    func recordCategories() {
        add([Change(id: nil, content: false)])
    }

    /// 知识库变了（沉淀、拆解、经本地接口改的）：开着知识库那几页的窗口照这几个号重取
    func recordKnowledge(_ ids: [String]) {
        if !ids.isEmpty { add([Change(id: nil, content: false, knowledge: ids)]) }
    }

    /// 提示词变了（新的、改了的、没有了的）。空的是只有在来的那几条走到别处了
    func recordPrompts(_ ids: [Int64]) { add([Change(id: nil, content: false, prompts: ids)]) }

    /// 和助手说的话变了。正在写的字不走这里：窗口自己隔一会儿问一次（AssistantAPI.line）
    func recordAssistant() { add([Change(id: nil, content: false, assistant: true)]) }

    private func add(_ changes: [Change]) {
        guard !changes.isEmpty else { return }
        let woken = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.seq += changes.count
            state.changes += changes
            if state.changes.count > Self.kept { state.changes.removeFirst(state.changes.count - Self.kept) }
            defer { state.waiting = [:] }
            return Array(state.waiting.values)
        }
        for continuation in woken { continuation.resume() }
    }

    /// after 以后的变化；还没有就等着，最多等 hold 秒，到了回一个空的
    func next(after: Int, instance asked: String?, hold: Duration) async -> WindowAPI.Events {
        if let ready = ready(after: after, instance: asked) { return ready }
        let ticket = UUID()
        let timer = Task { [weak self] in
            guard (try? await Task.sleep(for: hold)) != nil else { return }  // 早就有新的、计时被取消了
            self?.wake(ticket)
        }
        await withCheckedContinuation { continuation in
            let early = state.withLock { state -> Bool in
                // 排队前又看一眼：上面看过之后、排上之前有新的，或者已经到点了，就不等了
                if state.seq > after || state.expired.remove(ticket) != nil { return true }
                state.waiting[ticket] = continuation
                return false
            }
            if early { continuation.resume() }
        }
        timer.cancel()
        state.withLock { _ = $0.expired.remove(ticket) }  // 新东西和到点前后脚来的，别在这里越攒越多
        return ready(after: after, instance: asked) ?? WindowAPI.Events(instance: instance, seq: after, changed: [])
    }

    private func wake(_ ticket: UUID) {
        let continuation = state.withLock { state -> CheckedContinuation<Void, Never>? in
            guard let continuation = state.waiting.removeValue(forKey: ticket) else {
                state.expired.insert(ticket)  // 还没排上：记下，排的时候不再等
                return nil
            }
            return continuation
        }
        continuation?.resume()
    }

    /// 能马上回的：换了 instance、after 不对、记不全了，或者有新的
    private func ready(after: Int, instance asked: String?) -> WindowAPI.Events? {
        state.withLock { state in
            let oldest = state.seq - state.changes.count
            guard asked == instance, after <= state.seq, after >= oldest else {
                return WindowAPI.Events(instance: instance, seq: state.seq, changed: nil)
            }
            guard state.seq > after else { return nil }
            var ids: [Int64] = []
            let fresh = state.changes[(after - oldest)...]
            for id in fresh.compactMap(\.id) where !ids.contains(id) { ids.append(id) }
            var pages: [String] = []
            for id in fresh.flatMap({ $0.knowledge ?? [] }) where !pages.contains(id) { pages.append(id) }
            let said = fresh.compactMap(\.prompts)
            var prompts: [Int64] = []
            for id in said.joined() where !prompts.contains(id) { prompts.append(id) }
            return WindowAPI.Events(instance: instance, seq: state.seq, changed: ids,
                                    categories: fresh.contains { $0.id == nil && $0.knowledge == nil && $0.prompts == nil && !$0.assistant } ? true : nil,
                                    knowledge: pages.isEmpty ? nil : pages, prompts: said.isEmpty ? nil : prompts,
                                    assistant: fresh.contains(where: \.assistant) ? true : nil)
        }
    }
}
