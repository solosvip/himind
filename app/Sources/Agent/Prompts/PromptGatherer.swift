import Foundation
import Shared

/// 整理提示词那件活（提示词第 01 张）：照队伍一条一条来。先把这条收藏的图和视频下到电脑上，认出图里的字，再去问模型，圈好存下。
/// - 图还在下的先跳过、做后面的，下好了有铃响；视频不等，先整理，下好了再补进来。
/// - 长的问到一半后台停了，回来接着问。圈得对不上的过一会儿、过一小时各再来，往后等用户点。
/// - 模型忙、连不上：整队等着。密钥不对、余额不足、连着几条都没成：整队停住写清原因，隔一会儿自己放一条出去试，改了模型设置马上接上（和 IntroWriter 一套）。
actor PromptGatherer {
    struct Pace: Sendable {
        /// 接口没说等多久时，头几回各等多少秒
        var delays: [TimeInterval] = [30, 60, 120, 300, 600]
        /// 没成的隔多久自己再来
        var retries: [TimeInterval] = [300, 3600]
        /// 连着几条没成就停，免得白花钱
        var most = 3
        /// 读不出密钥时隔多久再试
        var keyless: TimeInterval = 600
        /// 图最多等多久；等的时候隔多久看一眼（没下成的不响铃）
        var media: TimeInterval = 600, look: TimeInterval = 5
        /// 整队停住以后多久自己再试
        var comeback = ComebackPace()
    }

    private let library: Library
    private let models: AIModelBook
    private let downloads: Downloads
    private let matcher: PromptMatcher
    private let reader: any PictureReading
    private let pace: Pace
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }
    private var pause: (until: Date, why: String)?
    private var busy = 0
    private var missed: Set<Int64> = []
    private var comeback: Comeback<PromptJobs.Job>
    /// 正在问的是哪一条
    private var working: Int64?

    init(library: Library, models: AIModelBook, downloads: Downloads, matcher: PromptMatcher, reader: any PictureReading = MacPictureReader(),
         pace: Pace = Pace()) {
        self.library = library
        self.models = models
        self.downloads = downloads
        self.matcher = matcher
        self.reader = reader
        self.pace = pace
        comeback = Comeback(pace.comeback)
    }

    func wake() async { await loop.wake() }
    func stop() async { await loop.stop() }
    /// 眼下能做的都做完（检查用）
    func idle() async { await loop.idle() }

    /// 换了模型、用户又点了整理：停住的、在等的接上
    func carryOn() async {
        (busy, missed, pause) = (0, [], nil)
        comeback.reset()
        do { try await library.setPromptsStopped(nil) } catch { AgentLog.write("提示词：没接上：\(error)") }
        await loop.wake()
    }

    /// 用户点了整理这一条
    func gather(_ item: Int64, back: Bool = false) async throws -> PromptAPI.Gathering {
        try await library.askPrompts(item, back: back)
        await carryOn()
        return try await gathering(of: item) ?? .init(phase: .waiting)
    }

    /// 没整理成的都从头再来，停住的接上
    func retry() async throws -> MarkAPI.Marked {
        let items = try await library.retryPrompts()
        await carryOn()
        return .init(changed: items)
    }

    func gathering(of item: Int64) async throws -> PromptAPI.Gathering? {
        guard var one = try await library.promptGathering(of: item) else { return nil }
        (one.phase, one.problem) = live(item, one.phase, one.problem)
        return one
    }

    /// 整份名单，写了 ids 只给那几条提示词的
    func list(_ ids: [Int64]?) async throws -> PromptAPI.Reply {
        var reply = try await library.promptList(ids)
        for index in reply.coming.indices {
            let one = reply.coming[index]
            (reply.coming[index].phase, reply.coming[index].problem) = live(one.item, one.phase, one.problem)
        }
        if let working, !reply.coming.contains(where: { $0.item == working }) { reply.coming.insert(.init(item: working, phase: .finding), at: 0) }
        return reply
    }

    /// 队伍里只记着它排着：正在问的是哪一条、停下来等什么，只有这里知道
    private func live(_ item: Int64, _ phase: PromptAPI.Gathering.Phase, _ problem: String?) -> (PromptAPI.Gathering.Phase, String?) {
        // 圈好了、还在配图拷图的也算在做：一篇长的要配一会儿
        if working == item, [.waiting, .done].contains(phase) { return (.finding, problem) }
        guard phase == .waiting else { return (phase, problem) }
        return (phase, problem ?? pause.flatMap { $0.until > Date() ? $0.why : nil })
    }

    // MARK: - 一步

    private func step() async -> StepLoop.Next {
        await library.fillArrivedPrompts()
        do {
            // 停住了，到时候放一条出去试
            if try await library.promptsStopped() != nil, case let left = comeback.left(library.now()), left > 0 { return .rest(left) }
            if let left = pause?.until.timeIntervalSinceNow, left > 0 { return .rest(left) }
            pause = nil
            var downloading = false
            let aside = comeback.aside
            for job in try await library.waitingPrompts() where !aside.contains(job.item) {
                guard !Task.isCancelled else { return .rest(nil) }
                do {
                    switch try await library.promptReady(job) {
                    case .fetch(let wanted):
                        try await fetch(wanted, of: job.item)
                        return .more
                    case .downloading: downloading = true
                    case .ready(let source): return try await gather(job, source)
                    }
                } catch let rejection as Rejection {
                    try await library.missPrompts(job, rejection.message, again: nil, clean: true)
                    return .more
                }
            }
            if !downloading, !aside.isEmpty { return try await probe() }
            let again = try await library.promptWait()
            return .rest(downloading ? min(pace.look, again ?? pace.look) : again)
        } catch {
            AgentLog.write("整理提示词出错，过一会儿再看：\(error)")
            return .rest(600)
        }
    }

    /// 停着、又没有别的可以拿来试：问一句不相干的，看接口通没通
    private func probe() async throws -> StepLoop.Next {
        guard let asker = try await models.asker(for: .promptGather) else { return .rest(nil) }
        let failure = await asker.hello()
        guard !Task.isCancelled else { return .rest(nil) }
        let items = comeback.aside
        if failure != nil { comeback.stopped(library.now()) } else { comeback.proved() }
        try await library.setPromptsStopped(failure?.plain)
        await library.promptsMoved(items)
        return .more
    }

    /// 先去下。哔哩哔哩的视频要另一样小工具才下得了，用户没同意过下它的，视频不下，图照下
    private func fetch(_ wanted: [Library.PromptWant], of item: Int64) async throws {
        var wanted = wanted
        if wanted.contains(where: \.video) {
            let films = try await library.biliVideosLeft(.init(ids: [item], file: nil))
            do { if !films.isEmpty { try await downloads.fetcher.bili?.allow(films, agreed: false) } } catch is Rejection { wanted.removeAll(where: \.video) }
        }
        try await library.fetchForPrompts(item, wanted.map(\.name), until: library.now().addingTimeInterval(pace.media))
        if !wanted.isEmpty { await downloads.kick() }
    }

    private func gather(_ job: PromptJobs.Job, _ source: Library.PromptSource) async throws -> StepLoop.Next {
        let chosen = try await library.chosenModel(for: .promptGather)
        let asker: (any AIAsker)?
        do { asker = try await models.asker(for: .promptGather) } catch {
            AgentLog.write("提示词：读不出所选模型的密钥：\(error)")
            pause = (Date().addingTimeInterval(pace.keyless), "无法读取所选模型的密钥，稍后自动重试")
            return .more
        }
        guard let asker else {
            // 拿起这一条以后用户刚好选了「不使用」：换模型那一下已经清掉，不是模型坏了
            guard try await library.gathersPrompts() else { return .more }
            comeback.stopped(library.now())
            try await library.setPromptsStopped("所选的模型不可用，请在设置的「AI 功能」中重新选择")
            return .more
        }
        working = job.item
        defer { working = nil }
        await library.promptsMoved([job.item])
        let ready = try await read(source)
        let run = PromptRun(text: ready.text, head: ready.head, categories: try await library.promptChoices())
        let outcome = try await run.go(asker, from: job.progress) { [library] in try await library.keepPromptProgress(job.item, $0) }
        // 停后台时断掉的不算没成
        guard !Task.isCancelled else { return .rest(nil) }
        if case .done(let done) = outcome {
            let made = try await library.keepPrompts(done, from: ready, by: asker.name)
            // 先配图再拷：拷进来的几张照配好的先后编号
            await matcher.match(job.item)
            // 图拷好了再说：先说的话，窗口会去原网站取一遍图，多大也不知道，墙先排错一回
            await library.fillPrompts(of: job.item)
            // 窗口一听到就来要名单：先算做完
            working = nil
            await library.promptsMoved([job.item], made: made)
            (busy, missed) = (0, [])
            try await over()
            return .more
        }
        // 问到一半用户换了模型、不用了：是原来那个模型的事，不拿它停住新选的
        if try await library.chosenModel(for: .promptGather) != chosen { return .more }
        // 记下没成那一下就告诉窗口了：也先不算在做，不然窗口来问时还写着「在找」，后面没有人再叫它问一遍（待定第 304 张）
        working = nil
        try await settle(job, outcome)
        return .more
    }

    /// 图里的字一张张认出来，记在收藏里（认过的不再认）；有新认出来的，原文重读一遍
    private func read(_ source: Library.PromptSource) async throws -> Library.PromptSource {
        let pictures = await library.picturesToRead(source)
        for picture in pictures {
            guard !Task.isCancelled, let path = picture.path else { break }
            do {
                try await library.keepPictureText(picture.url, try await reader.read(source.folder.appending(path: path)), in: source.folder)
            } catch is CancellationError { break } catch {
                AgentLog.write("提示词：\(path) 里的字没认出来：\(error)")
            }
        }
        guard !pictures.isEmpty else { return source }
        try await library.picturesRead(source.item)
        return try await library.promptSource(source.item)
    }

    /// 没圈成：等一等再来、整队停住，还是记在这一条上
    private func settle(_ job: PromptJobs.Job, _ outcome: PromptRun.Outcome) async throws {
        switch outcome {
        case .done, .stopped: break
        case .failed(let failure):
            if let waits = failure.waits {
                busy += 1
                pause = (Date().addingTimeInterval(failure.rests(busy, pace.delays)), waits)
                await library.promptsMoved([job.item])
            } else if failure.reach == .everything, !comeback.blames(job.item) {
                AgentLog.write("整理提示词停住了：\(failure.message)")
                comeback.stopped(on: job, job.item, failure, library.now())
                try await library.setPromptsStopped(failure.plain)
                await library.promptsMoved([job.item])
            } else {
                try await miss(job, failure.plain, counts: failure.reach == .unsure, clean: false, last: failure.reach == .thisOne)
            }
        case .unfit(let why): try await miss(job, "模型的回复不符合要求：\(why)", counts: true, clean: true)
        }
    }

    /// last：接口不肯处理这一条的内容，原样再送也一样，不自己再来
    private func miss(_ job: PromptJobs.Job, _ why: String, counts: Bool, clean: Bool, last: Bool = false) async throws {
        AgentLog.write("提示词：第 \(job.item) 条收藏没整理成：\(why)")
        let again = !last && job.tries < pace.retries.count ? library.now().addingTimeInterval(pace.retries[job.tries]) : nil
        try await library.missPrompts(job, why, again: again, clean: clean)
        if counts { missed.insert(job.item) }
        guard counts, missed.count >= pace.most else { return try await over() }
        comeback.stopped(costly: true, library.now())
        try await library.setPromptsStopped("连续 \(pace.most) 条收藏未能整理：\(why)")
    }

    /// 接口答话了：停着的接上；为它们停过整队的几条，记在它们自己头上
    private func over() async throws {
        let guilty = comeback.over()
        if try await library.promptsStopped() != nil { try await library.setPromptsStopped(nil) }
        for one in guilty { try await miss(one.job, one.failure.plain, counts: false, clean: false) }
    }
}
