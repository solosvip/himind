import Foundation

// 自动放分类那件活（快速决策和技能第 12 张）：照资料库里的队伍一次问一条（Library+Filing），后台重开接着问。
// 一条：它的文字、每个分类一道是非题、每个收藏原因一道（第 14 张，用户同意过才问）、有没有提示词一道（PromptSpotting）→
// 问设置里给「快速决策」选的那个（AIModelBook.decider）→ 够有把握的放进去。
// - 多有把握才放、多少算拿不准，两个数在 FilingRecords（sure、unsure）；拿不准的不放，详情里写「可能是」（第 13 张）。
// - 子分类中了就不再另放上一层：在子分类里，上一层的列表里本来就看得到它。
// - 没选模型：一条都不问，排着的也清掉。
// 没问通不影响收藏，分三种（待定第 300 张）：
// - 接口一时不通（太频繁、服务出错、没网）：整队等着，自己会好，不记在哪一条上；这一条让到后面，接着先试别的。要等半小时以上的多半是一天的额度用完了，侧栏底部写几点接着归。
// - 密钥、余额、模型不在了，连着几条答非所要的：整队停住，侧栏底部写为什么、几点自己再试（Comeback）；改了模型设置、点了重试马上接上。
// - 就这一条不行的：过 1 分钟、5 分钟、半小时、2 小时、半天各再试一次，还不行就停下，侧栏底部说一句、能点重试。内容不让过的不再自己送。
actor AutoFiler {
    struct Pace: Sendable {
        /// 接口没说等多久时，头几回各等多少秒
        var delays: [TimeInterval] = [30, 60, 120, 300, 600]
        /// 没问通的一条隔多久自己再来
        var retries: [TimeInterval] = [60, 300, 1800, 7200, 43200]
        /// 连着几条答非所要就停
        var most = 3
        /// 读不出密钥时隔多久再试
        var keyless: TimeInterval = 600
        /// 整队停住以后多久自己再试
        var comeback = ComebackPace()
        /// 等得比这还久，才跟用户说一声
        static let long: TimeInterval = 1800
    }

    private let library: Library
    private let models: AIModelBook
    private let pace: Pace
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }
    /// 接口一时不通连着几回了、连着答非所要的是哪几条；问成一条清零
    private var busy = 0
    private var missed: Set<Int64> = []
    private var comeback: Comeback<FilingRecords.Job>
    /// 自己放下过一块「等着」的牌子（Library.filingHold）：牌子被摘了，就是用户改了设置、点了重试
    private var holding = false

    init(library: Library, models: AIModelBook, pace: Pace = Pace()) {
        self.library = library
        self.models = models
        self.pace = pace
        comeback = Comeback(pace.comeback)
    }

    /// 后台启动、有新排上的、换了模型：照队伍问
    func wake() async { await loop.wake() }
    /// 后台停了：手上那条不问了，它还排着，下回开后台接着问
    func stop() async { await loop.stop() }
    /// 等到时候了的都问完（检查用）
    func idle() async { await loop.idle() }

    // MARK: - 一步

    private func step() async -> StepLoop.Next {
        do {
            if let hold = await library.filingHold {
                if case let left = hold.until.timeIntervalSince(library.now()), left > 0 { return .rest(left) }
            } else if holding {
                (busy, missed, holding) = (0, [], false)
                comeback.reset()
            }
            guard let work = try await library.nextFiling(retry: pace.retries, besides: comeback.aside) else {
                return comeback.aside.isEmpty ? .rest(try await library.filingWait()) : try await probe()
            }
            let chosen = try await library.chosenModel(for: .quickDecide), decider: (any DecisionAsker)?
            do { decider = try await models.decider() } catch {
                AgentLog.write("自动放分类：读不出所选模型的密钥：\(error)")
                await hold(pace.keyless, "无法读取所选模型的密钥", work.job.item)
                return .more
            }
            guard let decider else {
                if try await library.usesQuickDecide() {
                    // 选着的认不得了（本机 AI 工具卸掉了）
                    comeback.stopped(library.now())
                    await hold(comeback.left(library.now()), "所选的模型不可用，请在设置的「AI 功能」中重新选择", work.job.item)
                } else {
                    await library.filingModelChanged()
                }
                return .more
            }
            let answer = await decider.decide(work.asking, about: work.material)
            // 停后台时断掉的不算没问通
            guard !Task.isCancelled else { return .rest(nil) }
            switch answer {
            case .success(let answers):
                try await library.settleFiling(work, by: decider.label, answers: answers)
                (busy, missed) = (0, [])
                try await over(work.job.item)
            case .failure(let failure):
                // 问到一半用户换了模型：是原来那个模型的事，不拿它停住新选的
                if try await library.chosenModel(for: .quickDecide) == chosen { try await settle(work.job, failure) }
            }
            return .more
        } catch {
            AgentLog.write("自动放分类出错，过一会儿再看：\(error)")
            return .rest(600)
        }
    }

    /// 停着、又没有别的可以拿来试：问一道不相干的，看接口通没通
    private func probe() async throws -> StepLoop.Next {
        guard let decider = try await models.decider() else { return .rest(nil) }
        let failure = await decider.decide(["一加一等于二吗？"], about: "一加一等于二。").failure, items = comeback.aside
        guard !Task.isCancelled else { return .rest(nil) }
        if let failure {
            comeback.stopped(library.now())
            await hold(comeback.left(library.now()), failure.plain, items[0])
        } else {
            comeback.proved()
            await hold(nil, nil, items[0])
        }
        return .more
    }

    /// 没问通：整队等着、停住，还是记在这一条上
    private func settle(_ job: FilingRecords.Job, _ failure: AIClient.Failure) async throws {
        AgentLog.write("自动放分类：第 \(job.item) 条没问通：\(failure.message)")
        if failure.temporary != nil {
            busy += 1
            let rest = min(failure.rests(busy, pace.delays), CategoryFinder.longestWait)
            // 等满了没回话的说不准是不是它自己的事，记在它头上；别的只是让到后面
            if failure.reach == .unsure {
                try await library.failFiling(job, failure.plain, retry: pace.retries)
            } else {
                try await library.yieldFiling(job, for: rest)
            }
            await hold(rest, rest > Pace.long ? "所选模型的额度已用完" : nil, job.item)
        } else if failure.reach == .everything, !comeback.blames(job.item) {
            comeback.stopped(on: job, job.item, failure, library.now())
            await hold(comeback.left(library.now()), failure.plain, job.item)
        } else {
            try await miss(job, failure, counts: failure.reach == .unsure)
        }
    }

    private func miss(_ job: FilingRecords.Job, _ failure: AIClient.Failure, counts: Bool) async throws {
        try await library.failFiling(job, failure.plain, retry: failure.reach == .thisOne ? [] : pace.retries)
        if counts { missed.insert(job.item) }
        guard counts, missed.count >= pace.most else { return try await over(job.item) }
        comeback.stopped(costly: true, library.now())
        await hold(comeback.left(library.now()), "连续 \(pace.most) 条未能分类：\(failure.plain)", job.item)
    }

    /// 接口答话了：停着的接上；为它们停过整队的几条，记在它们自己头上
    private func over(_ item: Int64) async throws {
        let guilty = comeback.over()
        await hold(nil, nil, item)
        for one in guilty { try await miss(one.job, one.failure, counts: false) }
    }

    /// 整队歇 seconds 秒，why 是要写给用户看的；nil 是不歇了
    private func hold(_ seconds: TimeInterval?, _ why: String?, _ item: Int64) async {
        holding = seconds != nil
        await library.holdFiling(seconds.map { .init(until: library.now().addingTimeInterval($0), why: why) }, item)
    }

    // MARK: - 放哪几个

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
}
