import Foundation

// 自动放分类那件活（快速决策和技能第 12 张）：照资料库里的队伍一次问一条（Library+Filing），后台重开接着问。
// 一条：它的文字、每个分类一道是非题、每个收藏原因一道（第 14 张，用户同意过才问）→ 问设置里给「快速决策」选的那个（AIModelBook.decider）→ 够有把握的放进去。
// - 多有把握才放、多少算拿不准，两个数在 FilingRecords（sure、unsure）；拿不准的不放，详情里写「可能是」（第 13 张）。
// - 子分类中了就不再另放上一层：在子分类里，上一层的列表里本来就看得到它。
// - 没问通不影响收藏：过 1 分钟、5 分钟、半小时、2 小时、半天各再试一次，还不行就停下，侧栏底部说一句、能点重试。
//   一条没问通，多半后面的也不通（没网、密钥不对），歇一会儿（pause）再问下一条，不连着撞。
// - 没选模型：一条都不问，排着的也清掉。
actor AutoFiler {
    static let delays: [TimeInterval] = [60, 300, 1800, 7200, 43200]

    private let library: Library
    private let models: AIModelBook
    private let delays: [TimeInterval]
    private let pause: TimeInterval
    private var job: Task<Void, Never>?
    /// 在问的时候又排进来了（或者设置改了）：问完手上的再看一遍队伍
    private var again = false
    /// 等最早的一条到时候
    private var alarm: Task<Void, Never>?
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(library: Library, models: AIModelBook, delays: [TimeInterval] = AutoFiler.delays, pause: TimeInterval = 60) {
        self.library = library
        self.models = models
        self.delays = delays
        self.pause = pause
    }

    /// 后台启动、有新排上的、换了模型：照队伍问
    func wake() {
        alarm?.cancel()
        alarm = nil
        guard job == nil else {
            again = true
            return
        }
        job = Task { await run() }
    }

    /// 后台停了：手上那条不问了，它还排着，下回开后台接着问
    func stop() async {
        alarm?.cancel()
        job?.cancel()
        await job?.value
    }

    /// 等到时候了的都问完（检查用）
    func idle() async {
        guard job != nil else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func run() async {
        var failed = false, wait: TimeInterval?
        repeat {
            again = false
            while !Task.isCancelled, !failed, await askNext(&failed) {}
            // 趁还算「在做」先问好下回什么时候看：先收工再问的话，这一下又开工了，等新这一趟的人会被旧的一趟放走（待定第 238 张）
            wait = Task.isCancelled ? nil : (try? await library.filingWait()) ?? nil
        } while again && !failed && !Task.isCancelled
        job = nil
        if let wait { arm(max(wait, failed ? pause : 0)) }
        for waiter in waiters { waiter.resume() }
        waiters = []
    }

    /// 问一条；没有到时候的、没选模型回 false
    private func askNext(_ failed: inout Bool) async -> Bool {
        do {
            guard let work = try await library.nextFiling(retry: delays) else { return false }
            let decider: (any DecisionAsker)?
            do { decider = try await models.decider() } catch {
                // 钥匙串打不开：当成没问通，过一会儿再试
                failed = true
                try await library.failFiling(work.job, (error as? Rejection)?.message ?? "读不出所选模型的密钥", retry: delays)
                return true
            }
            guard let decider else {
                // 没选：都不问了。选着的认不得了（本机 AI 工具卸掉了）：算没问通
                guard try await library.usesQuickDecide() else {
                    await library.filingModelChanged()
                    return false
                }
                failed = true
                try await library.failFiling(work.job, "所选的模型不可用，请在设置的「AI 功能」中重新选择", retry: delays)
                return true
            }
            let asking = work.questions.map(\.text) + work.whys.map(\.text)
            guard !asking.isEmpty else {
                try await library.settleFiling(work, by: decider.label, answers: [])
                return true
            }
            let answer = await decider.decide(asking, about: work.material)
            // 停后台时断掉的不算没问通
            guard !Task.isCancelled else { return false }
            switch answer {
            case .success(let answers): try await library.settleFiling(work, by: decider.label, answers: answers)
            case .failure(let failure):
                failed = true
                try await library.failFiling(work.job, failure.message, retry: delays)
            }
            return true
        } catch {
            AgentLog.write("自动放分类出错，过一会儿再看：\(error)")
            failed = true
            return true
        }
    }

    /// 够有把握的几个；子分类中了，上一层就不另放
    static func chosen(_ questions: [Library.FilingWork.Question], _ chances: [Double?]) -> [Int64] {
        let hits = zip(questions, chances).filter { ($1 ?? 0) >= FilingRecords.sure }.map(\.0)
        let covered = Set(hits.compactMap(\.parent))
        return hits.map(\.category).filter { !covered.contains($0) }
    }

    /// 够有把握的原因，把握大的在前，最多 ReasonRecords.most 个；一样大的照原因表的顺序
    static func because(_ whys: [Library.FilingWork.Why], _ chances: [Double?]) -> [Int64] {
        let hits = zip(whys, chances).enumerated().compactMap { rank, one in
            one.1.flatMap { $0 >= FilingRecords.sure ? (id: one.0.reason, rank: rank, chance: $0) : nil }
        }
        return hits.sorted { ($1.chance, $0.rank) < ($0.chance, $1.rank) }.prefix(ReasonRecords.most).map(\.id)
    }

    /// 队伍里还有没到时候的：到了再醒
    private func arm(_ wait: TimeInterval) {
        alarm?.cancel()
        alarm = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            await self?.wake()
        }
    }
}
