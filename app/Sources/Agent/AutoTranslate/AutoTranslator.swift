import Foundation
import Shared

/// 存进来的外文自己翻好那件活（待定第 274 张、提示词第 19 张）：照名单（TranslateJobs）一条一条翻，后台重开接着翻，翻好的几段不重翻。
/// - 没翻成的过 5 分钟、1 小时、6 小时各再来，往后等用户点。
/// - 模型忙、连不上：整队等着，自己会好。同一条连着两回都这样，先让开、换下一条试：下一条翻得成，就是让开的自己的事，记成没翻成，不让它挡着后面的；
///   连着几条都不通，才是模型的事，接着等。
/// - 密钥不对、余额不足、连着几条都没成：整队停住写清原因，隔一会儿自己放一条出去试（Comeback）；改了模型设置、点了重试、自己点「翻译」翻成了马上接上。
/// - 用户关掉开关、停下补翻：手上那条马上停，翻好的几段留着。
/// - 没有要翻的时候，把以前存的看一遍有没有外文（Library.scanForeign），设置里好写还有几条没翻。
actor AutoTranslator {
    struct Pace: Sendable {
        /// 接口没说等多久时，头几回各等多少秒
        var delays: [TimeInterval] = [30, 60, 120, 300, 600]
        /// 没翻成的隔多久自己再来
        var retries: [TimeInterval] = [300, 3600, 21600]
        /// 连着几条没翻成就停，免得后面的白花钱；连着几条不通才算模型的事
        var most = 3
        /// 读不出密钥时隔多久再试；用户自己正在翻的那条隔多久再看
        var keyless: TimeInterval = 600, look: TimeInterval = 5
        /// 整队停住以后多久自己再试
        var comeback = ComebackPace()
    }

    /// 提示词的那一份归它翻：用户点的「中文」和自己翻的是同一回，同一条不会翻两遍
    let prompts: PromptTranslator
    private let library: Library
    private let models: AIModelBook
    private let translator: Translator
    private let pace: Pace
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }
    private var pause: (until: Date, why: String)?
    private var busy = 0
    private var missed: Set<TranslateJobs.Target> = []
    private var comeback: Comeback<TranslateJobs.Job>
    /// 没通、还不知道是模型的事还是它自己的事的几条：aside 的先让开，换下一条试
    private var doubts: [(job: TranslateJobs.Job, failure: AIClient.Failure, aside: Bool)] = []
    private var working: (target: TranslateJobs.Target, task: Task<Void, any Error>)?

    init(library: Library, models: AIModelBook, translator: Translator, pace: Pace = Pace()) {
        self.library = library
        self.models = models
        self.translator = translator
        self.pace = pace
        comeback = Comeback(pace.comeback)
        prompts = PromptTranslator(library: library, models: models)
    }

    func wake() async { await loop.wake() }
    /// 眼下能做的都做完（检查用）
    func idle() async { await loop.idle() }

    /// 后台停了：手上那条下回接着翻
    func stop() async {
        await prompts.stop()
        working?.task.cancel()
        await loop.stop()
    }

    /// 换了模型、点了重试：停住的、在等的接上
    func carryOn() async {
        (busy, missed, pause, doubts) = (0, [], nil, [])
        comeback.reset()
        do { try await library.setTranslatingStopped(nil) } catch { AgentLog.write("自动翻译：没接上：\(error)") }
        await loop.wake()
    }

    func state() async throws -> TranslateAPI.Auto {
        var state = try await library.translatingState()
        if state.waiting > 0, state.stopped == nil, let pause, pause.until > Date() { (state.held, state.until) = (pause.why, pause.until) }
        if state.stopped != nil { state.until = comeback.next(library.now()) }
        return state
    }

    func act(_ action: TranslateAPI.Act.Action) async throws -> TranslateAPI.Auto {
        switch action {
        case .on: try await library.setTranslatesNew(true)
        case .off:
            try await library.setTranslatesNew(false)
            await drop()
        case .fill:
            try await library.fillTranslations()
            await carryOn()
        case .stop:
            try await library.stopFillingTranslations()
            await drop()
        case .retry:
            try await library.retryTranslations()
            await carryOn()
        }
        await loop.wake()
        return try await state()
    }

    /// 手上那条已经不在排着的里面了：不往下翻
    private func drop() async {
        guard let working, (try? await library.translationQueued(working.target)) == false else { return }
        if case .prompt(let id) = working.target { await prompts.drop(id) }
        working.task.cancel()
    }

    // MARK: - 一步

    private func step() async -> StepLoop.Next {
        do {
            if let left = pause?.until.timeIntervalSinceNow, left > 0 { return try await library.scanForeign() ? .more : .rest(left) }
            pause = nil
            // 停住了，到时候放一条出去试
            if try await library.translatingStopped() != nil, case let left = comeback.left(library.now()), left > 0 {
                return try await library.scanForeign() ? .more : .rest(left)
            }
            let aside = doubts.filter(\.aside)
            if let job = try await library.nextTranslation(besides: aside.map(\.job.id) + comeback.aside) { return try await work(job) }
            if !comeback.aside.isEmpty { return try await probe() }
            if !aside.isEmpty {
                // 没有别的可以试：等满了没回话的记在它头上，免得一遍遍白花钱；断网、模型忙的接着等
                doubts = []
                for one in aside where one.failure.reach == .unsure { try await miss(one.job, one.failure) }
                return .more
            }
            return try await library.scanForeign() ? .more : .rest(library.translationWait())
        } catch {
            AgentLog.write("自动翻译出错，过一会儿再看：\(error)")
            return .rest(600)
        }
    }

    /// 停着、又没有别的可以拿来试：问一句不相干的，看接口通没通
    private func probe() async throws -> StepLoop.Next {
        guard let asker = try await models.asker(for: .translate) else { return .rest(nil) }
        let failure = await asker.hello()
        guard !Task.isCancelled else { return .rest(nil) }
        if failure != nil { comeback.stopped(library.now()) } else { comeback.proved() }
        try await library.setTranslatingStopped(failure?.plain)
        return .more
    }

    private func work(_ job: TranslateJobs.Job) async throws -> StepLoop.Next {
        // 用户自己点了，正翻着：等他那一回翻完
        if case .item(let item) = job.target, library.desk.drafts(item) != nil { return .rest(pace.look) }
        let chosen = try await library.chosenModel(for: .translate), asker: (any AIAsker)?
        do { asker = try await models.asker(for: .translate) } catch {
            AgentLog.write("自动翻译：读不出所选模型的密钥：\(error)")
            pause = (Date().addingTimeInterval(pace.keyless), "无法读取所选模型的密钥，稍后自动重试")
            return .more
        }
        guard let asker else {
            // 拿起这一条以后用户刚好选了「不使用」：换模型那一下已经放回去了，不是模型坏了
            if try await library.chosenModel(for: .translate) == chosen {
                comeback.stopped(library.now())
                try await library.setTranslatingStopped("所选的模型不可用，请在设置的「AI 功能」中重新选择")
            }
            return .more
        }
        let task = Task { try await translate(job.target, with: asker) }
        working = (job.target, task)
        defer { working = nil }
        let outcome = await task.result
        // 后台停了；用户关掉了、不补了：不算没翻成
        guard !Task.isCancelled else { return .rest(nil) }
        guard !task.isCancelled else { return .more }
        do {
            try outcome.get()
            try await library.finishTranslation(job)
            // 这一条翻得成，模型没事：让开的那几条是自己的事
            for one in doubts where one.aside { try await miss(one.job, one.failure) }
            (busy, missed, doubts) = (0, [], [])
            try await over()
        } catch let failure as AIClient.Failure {
            // 问到一半用户换了模型：是原来那个模型的事，不拿它停住新选的
            guard try await library.chosenModel(for: .translate) == chosen else { return .more }
            try await settle(job, failure)
        } catch let rejection as Rejection where rejection.status != 502 {
            // 收藏、提示词不在了，没有要翻的字：不再排着
            try await library.finishTranslation(job)
        }
        return .more
    }

    private func translate(_ target: TranslateJobs.Target, with asker: any AIAsker) async throws {
        switch target {
        case .prompt(let id): try await prompts.run(id, with: asker)
        case .item(let id):
            await library.turnTranslating(to: id)
            do { try await carry(id, with: asker) } catch {
                await library.turnTranslating(to: nil)
                throw error
            }
            await library.turnTranslating(to: nil)
        }
    }

    /// 正文那一回，接着评论一组组的。接口按内容不让过的那一回跳过，后面的照翻；正文就这样的，最后记在这一条上
    private func carry(_ id: Int64, with asker: any AIAsker) async throws {
        var refused: AIClient.Failure?
        for asked in try await library.autoRequests(id) ?? [] {
            try Task.checkCancellation()
            let pieces = try await library.translationPieces(asked)
            guard !pieces.isEmpty else { continue }
            do {
                _ = try await translator.carry(asked, pieces, in: library, with: asker)
            } catch let failure as AIClient.Failure where failure.reach == .thisOne {
                AgentLog.write("自动翻译：第 \(id) 条的 \(asked.part) 接口不处理，跳过：\(failure.message)")
                if asked.part == TranslateAPI.Request.main { refused = failure }
            }
        }
        if let refused { throw refused }
    }

    /// 没翻成：等一等再来、整队停住，还是记在这一条上
    private func settle(_ job: TranslateJobs.Job, _ failure: AIClient.Failure) async throws {
        if let waits = failure.waits {
            busy += 1
            pause = (Date().addingTimeInterval(failure.rests(busy, pace.delays)), waits)
            // 头一条再给一回；以前就没翻成过的、已经有让开的，这一回不通就让开
            let again = doubts.contains { $0.job.id == job.id }
            doubts.removeAll { !$0.aside }
            doubts.append((job, failure, again || job.tries > 0 || !doubts.isEmpty))
            if doubts.count >= pace.most { doubts = [] }
        } else if failure.reach == .everything, !comeback.blames(job.id) {
            AgentLog.write("自动翻译停住了：\(failure.message)")
            comeback.stopped(on: job, job.id, failure, library.now())
            try await library.setTranslatingStopped(failure.plain)
        } else {
            try await miss(job, failure)
            if failure.reach == .unsure || failure.reach == .shorter { missed.insert(job.target) }
            guard missed.count >= pace.most else { return try await over() }
            comeback.stopped(costly: true, library.now())
            try await library.setTranslatingStopped("连续 \(pace.most) 条未能翻译：\(failure.plain)")
        }
    }

    /// 模型答话了：停着的接上；为它们停过整队的几条，记在它们自己头上
    private func over() async throws {
        let guilty = comeback.over()
        if try await library.translatingStopped() != nil { try await library.setTranslatingStopped(nil) }
        for one in guilty { try await miss(one.job, one.failure) }
    }

    /// 记在这一条上，过一会儿再来；来满几回的等用户点。接口不肯处理的内容原样再送也一样，不自己再来
    private func miss(_ job: TranslateJobs.Job, _ failure: AIClient.Failure) async throws {
        AgentLog.write("自动翻译：\(job.target) 没翻成：\(failure.message)")
        let again = failure.reach != .thisOne && job.tries < pace.retries.count ? library.now().addingTimeInterval(pace.retries[job.tries]) : nil
        try await library.missTranslation(job, failure.plain, again: again)
    }
}
