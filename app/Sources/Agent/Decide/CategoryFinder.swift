import Foundation
import Shared

// 新建分类以后在「尚未归类」里找一遍那件活（快速决策和技能第 15 张；资料库这边在 Library+Finding）：用户点了「查找」才醒，
// 问设置里给「快速决策」选的那个模型（和自动放分类同一个，AIModelBook.decider），每条只问在找的那几个分类。
// - 一次问一批（FindBatch，第 18 张，2026-12-15 用户定）：最多 20 条编好号一起问。一批没问通（不是暂时不通）就退回一条一问再试一回，
//   这一趟往后都一条一问：会写字的模型数不清号时还能接着找；一条也不通才停下。
// - 接口暂时不通（太频繁或额度满了 429、服务出错 5xx、网断了连不上）：不停下，等着自己接着问这一批（2026-12-15 用户：到了限制解除
//   自动续上，不让用户点）。接口说了等几秒照它的多等 1 秒（一天的额度用完了也照它说的等，最多一天）；没说的照连着等了几回
//   等 30 秒、1 分、2 分、5 分，往后每 10 分钟。等的时候那一行照旧「正在查找」，写着等到几点（Library.findWaiting），窗口写「稍后自动继续」；
//   用户点「停止」照常停，点「继续」「查找」马上醒过来再问。
// - 用户点了停下、分类删了：问完手上这一批就不再往后问（手上这批的答案照记，不碍事）。
// - 密钥不对、余额不足、所选的模型不在了：也等着，那一行写为什么、几点自己再试（待定第 300 张，隔多久照 ComebackPace）；改了模型设置马上再试。
//   一条连着两回都这样，问一道不相干的：答得了就是这一条自己的事，跳过它。内容不让过的直接跳过。
// - 没选模型、一条一问还是答非所要：停下，那一行写包装过的一句（接口的原话只进日志），用户点「重试」接着问这一批。
// - 后台重开：接着问（AgentService 开起来时叫醒一次）。
actor CategoryFinder {
    private let library: Library
    private let models: AIModelBook
    private var job: Task<Void, Never>?
    /// 问的时候又点了「查找」：问完手上的再看一遍
    private var again = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    /// 一批最多几条（检查里改小，看一条一问的那些事）
    private var items = FindBatch.items
    /// 这一趟退回一条一问了
    private var single = false
    /// 连着等了几回
    private var waits = 0
    /// 密钥、余额不行，连着等了几回；上一回停在哪一条
    private var refusals = 0
    private var stuck: Int64?
    private var pause: @Sendable (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    /// 正等着：点了「继续」「查找」（wake）就不等了
    private var napping: Task<Void, Never>?

    /// 接口没说等多久时，照连着等了几回等几秒；接口说了的最多等一天
    static let unsaidWaits: [Double] = [30, 60, 120, 300, 600]
    static let longestWait: Double = 24 * 60 * 60

    static func wait(_ failure: AIClient.Failure, after waits: Int) -> Double {
        min(failure.rests(waits + 1, unsaidWaits) + (failure.wait == nil ? 0 : 1), longestWait)
    }

    init(library: Library, models: AIModelBook) {
        self.library = library
        self.models = models
    }

    /// 检查用：一批最多几条、等的时候怎么等（不真等）
    func tune(items: Int? = nil, pause: (@Sendable (Double) async -> Void)? = nil) {
        if let items { self.items = items }
        if let pause { self.pause = pause }
    }

    func wake() {
        guard job == nil else {
            again = true
            napping?.cancel()
            return
        }
        job = Task { await AskAgain.$queued.withValue(true) { await run() } }
    }

    /// 后台停了：手上那批不问了，下回开后台接着问
    func stop() async {
        job?.cancel()
        await job?.value
    }

    /// 在找的都找完、停下了（检查用）
    func idle() async {
        guard job != nil else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func run() async {
        repeat {
            again = false
            single = false
            (waits, refusals, stuck) = (0, 0, nil)
            while !Task.isCancelled, await askNext() {}
        } while again && !Task.isCancelled
        job = nil
        for waiter in waiters { waiter.resume() }
        waiters = []
    }

    /// 问一批；没有在找的、没问通停下了回 false
    private func askNext() async -> Bool {
        do {
            guard try await library.findsLeft() else { return false }
            let decider: (any DecisionAsker)?
            do { decider = try await models.decider() } catch {
                AgentLog.write("找一遍：读不出所选模型的密钥：\(error)")
                return await wait(600, .refused, "无法读取所选模型的密钥")
            }
            guard let decider else {
                guard try await library.usesQuickDecide() else {
                    try await library.failFinding("请先在设置的「AI 功能」中给「自动归类」选择模型")
                    return false
                }
                return await refused("所选的模型不可用，请在设置的「AI 功能」中重新选择")
            }
            guard let batch = try await library.nextFindBatch(questions: decider.mostQuestions, items: single ? 1 : items) else { return false }
            guard !batch.questions.isEmpty else {
                try await library.settleFinds(batch, by: "", answers: batch.works.map { _ in [] })
                return true
            }
            let answer = await decider.decide(batch.questions, about: batch.material)
            guard !Task.isCancelled else { return false }
            return try await settle(batch, answer, by: decider)
        } catch {
            AgentLog.write("新建分类以后找一遍出错，停下了：\(error)")
            return false
        }
    }

    /// 回来了：记下、等一会儿再问、退回一条一问，或者停下；还接着问回 true
    private func settle(_ batch: FindBatch, _ answer: Result<[Double?], AIClient.Failure>, by decider: any DecisionAsker) async throws -> Bool {
        let failure: AIClient.Failure
        switch answer {
        case .success(let answers):
            if let split = batch.answers(answers) {
                (waits, refusals, stuck) = (0, 0, nil)
                try await library.settleFinds(batch, by: decider.label, answers: split)
                return true
            }
            failure = .init(message: "\(decider.label) 没有按要求回答，未作判断", reach: .unsure)
        case .failure(let failed):
            failure = failed
        }
        if let temporary = failure.temporary, let why = FindAPI.Waiting.Why(rawValue: temporary.rawValue) {
            let seconds = Self.wait(failure, after: waits)
            waits += 1
            AgentLog.write("找一遍：接口暂时不通，等 \(Int(seconds)) 秒接着问：\(failure.message)")
            return await wait(seconds, why)
        }
        if !single, batch.works.filter(\.asks).count > 1 {
            single = true
            return true
        }
        AgentLog.write("找一遍没问通：\(failure.message)")
        switch failure.reach {
        case .thisOne:
            return try await skip(batch, by: decider.label)
        case .everything:
            let item = batch.works.first(where: \.asks)?.item
            if stuck == item, await decider.decide(["一加一等于二吗？"], about: "一加一等于二。").failure == nil {
                return try await skip(batch, by: decider.label)
            }
            stuck = item
            // 等完了从一批一批问起，不因为停过一回就一直一条一问
            single = false
            return await refused(failure.plain)
        case .unsure, .shorter:
            try await library.failFinds(batch, failure.plain)
            return false
        }
    }

    /// 这几条不看了，往后找
    private func skip(_ batch: FindBatch, by label: String) async throws -> Bool {
        stuck = nil
        try await library.settleFinds(batch, by: label, answers: batch.works.map { _ in [] })
        return !Task.isCancelled
    }

    /// 要用户去改的：写清为什么，隔一会儿自己再试
    private func refused(_ problem: String) async -> Bool {
        let steps = ComebackPace().refused
        refusals += 1
        return await wait(steps[min(refusals, steps.count) - 1], .refused, problem)
    }

    /// 在找的那几行写上等到几点、为什么，等完了接着问
    private func wait(_ seconds: Double, _ why: FindAPI.Waiting.Why, _ problem: String? = nil) async -> Bool {
        await library.waitFinding(seconds, why, problem)
        await nap(seconds)
        await library.waitFinding(nil, why)
        return !Task.isCancelled
    }

    /// 等 seconds 秒；点了「继续」「查找」、后台要关了都马上醒
    private func nap(_ seconds: Double) async {
        let pause = self.pause
        let task = Task { await pause(seconds) }
        napping = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        napping = nil
    }
}
