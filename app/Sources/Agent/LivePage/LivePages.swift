import Foundation

/// 收下的源代码一个个试放（网页这条线第 09 张）：一回只放一个，几个网页一起动会抢电脑。放得好的才留下。
/// 连着存同一个网页两回，后一回的照样再试一遍（放的是新的那一份）。
actor LivePages {
    /// 放一份试试，回它放得怎样；没放起来是 nil
    typealias Trial = @Sendable (LiveShelf, Int64) async -> LiveVerdict?

    private let library: Library
    private let trial: Trial
    /// 没放起来、画面推不动的（电脑太忙、屏幕睡着）隔多久再试，一回比一回久；都试过还不成才当放不好
    private let pauses: [Duration]
    private var waiting: [Int64] = []
    private var working: Task<Void, Never>?
    private var missed: [Int64: Int] = [:]
    private var resting: [Int64: Task<Void, Never>] = [:]

    /// trial：测试里换成假的，不开窗口
    init(library: Library, pauses: [Duration] = [.seconds(60), .seconds(600)], trial: @escaping Trial = { await LiveTrial.run($0, item: $1) }) {
        self.library = library
        self.pauses = pauses
        self.trial = trial
    }

    /// 后台开起来：上回没试完的接着试
    func resume() async {
        for item in (try? await library.liveWaiting()) ?? [] { add(item) }
    }

    /// 新收下一份：上一份歇着等再试的作废，从头数
    func add(_ item: Int64) {
        missed[item] = nil
        resting.removeValue(forKey: item)?.cancel()
        queue(item)
    }

    private func queue(_ item: Int64) {
        if !waiting.contains(item) { waiting.append(item) }
        guard working == nil else { return }
        working = Task { await work() }
    }

    /// 都试完了（测试用）
    func settled() async {
        while let next = working ?? resting.values.first { await next.value }
    }

    private func work() async {
        while !waiting.isEmpty {
            let item = waiting.removeFirst()
            await settle(item)
        }
        working = nil
    }

    private func settle(_ item: Int64) async {
        do {
            guard let shelf = try await library.liveShelf(item: item, trial: true) else { return }
            let verdict = await trial(shelf, item)
            // 试放的这几秒里又存了一回：这一份已经不是刚才试的，等下一轮
            guard !waiting.contains(item) else { return }
            if verdict?.counts != true, rest(item) { return AgentLog.write("试放 \(shelf.catalog.at)：没放起来、画面推不动，过会儿再试") }
            missed[item] = nil
            try await library.settleLive(item: item, plays: verdict?.plays ?? false)
            AgentLog.write("试放 \(shelf.catalog.at)：\(verdict.map { "\($0.plays ? "会动，留下" : "用定格的") \($0)" } ?? "没放起来，用定格的")")
        } catch { AgentLog.write("第 \(item) 条的源代码没试成：\(error)") }
    }

    /// 歇一会儿再试；几回都试过了是 false
    private func rest(_ item: Int64) -> Bool {
        let times = missed[item, default: 0]
        guard times < pauses.count else { return false }
        missed[item] = times + 1
        resting[item] = Task {
            try? await Task.sleep(for: pauses[times])
            guard !Task.isCancelled else { return }
            resting[item] = nil
            queue(item)
        }
        return true
    }
}
