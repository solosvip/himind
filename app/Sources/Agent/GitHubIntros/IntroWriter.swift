import Foundation
import Shared

/// 写介绍那件活（GitHub这条线第 08 张）：照队伍一次问一个项目（Library+IntroQueue），后台重开接着写，写好的不重问。
/// - 写回来的不合格（IntroAnswer）当场说清哪里不对再问一回；还不行过一会儿、过一小时各再来，往后等用户点重试。
/// - 模型忙、连不上：整队等着，自己会好。密钥不对、余额不足、连着几个都没写成：整队停住写清原因，改了模型设置、点了重试再接上。
actor IntroWriter {
    struct Pace: Sendable {
        /// 接口没说等多久时，头几回各等多少秒
        var delays: [TimeInterval] = [30, 60, 120, 300, 600]
        /// 没写成的隔多久自己再来
        var retries: [TimeInterval] = [300, 3600]
        /// 连着几个没写成就停，免得后面几百个白花钱
        var most = 3
        /// 读不出密钥时隔多久再试
        var keyless: TimeInterval = 600
    }

    private let library: Library
    private let models: AIModelBook
    private let pace: Pace
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }
    private var pause: (until: Date, why: String)?
    /// 模型忙了几回、连着没写成的是哪几个（同一个自己再试的不重复算）；写成一个清零
    private var busy = 0
    private var missed: Set<Int64> = []

    init(library: Library, models: AIModelBook, pace: Pace = Pace()) {
        self.library = library
        self.models = models
        self.pace = pace
    }

    func wake() async { await loop.wake() }
    /// 后台停了：手上这一个不问了，它还排着
    func stop() async { await loop.stop() }
    /// 眼下能做的都做完（检查用）
    func idle() async { await loop.idle() }

    /// 换了模型、点了重试：停住的、在等的接上
    func carryOn() async {
        (busy, missed, pause) = (0, [], nil)
        do { try await library.setIntrosStopped(nil) } catch { AgentLog.write("项目介绍：没接上：\(error)") }
        await loop.wake()
    }

    func state() async throws -> ProjectIntroAPI.State {
        var state = try await library.introState()
        if state.waiting > 0, state.stopped == nil, let pause, pause.until > Date() { (state.held, state.until) = (pause.why, pause.until) }
        return state
    }

    func act(_ action: ProjectIntroAPI.Act.Action) async throws -> ProjectIntroAPI.State {
        switch action {
        case .fill:
            try await library.fillIntros()
            await carryOn()
        case .stop: try await library.stopFillingIntros()
        case .retry:
            try await library.retryIntros()
            await carryOn()
        }
        return try await state()
    }

    /// 用户点了写这一个：整队停住的也趁这一下再试
    func write(_ item: Int64) async throws -> ProjectIntroAPI.State {
        try await library.askIntro(item)
        await carryOn()
        return try await state()
    }

    // MARK: - 一步

    private func step() async -> StepLoop.Next {
        do {
            guard try await library.introsStopped() == nil else { return .rest(nil) }
            if let left = pause?.until.timeIntervalSinceNow, left > 0 { return .rest(left) }
            pause = nil
            guard let work = try await library.nextIntro() else { return .rest(try await library.introWait()) }
            let chosen = try await library.chosenModel(for: .projectIntro)
            let asker: (any AIAsker)?
            do { asker = try await models.asker(for: .projectIntro) } catch {
                AgentLog.write("项目介绍：读不出所选模型的密钥：\(error)")
                pause = (Date().addingTimeInterval(pace.keyless), "无法读取所选模型的密钥，稍后自动重试")
                return .more
            }
            guard let asker else {
                // 拿起这一个以后用户刚好选了「不使用」：换模型那一下已经清掉，不是模型坏了
                guard try await library.writesIntros() else { return .more }
                // 选着的认不得了（本机 AI 工具卸掉了）
                try await library.setIntrosStopped("所选的模型不可用，请在设置的「AI 功能」中重新选择")
                return .rest(nil)
            }
            let answer = await Self.ask(asker, work.material)
            // 停后台时断掉的不算没写成
            guard !Task.isCancelled else { return .rest(nil) }
            // 问到一半用户换了模型、不用了：写成的照存；没写成的是原来那个模型的事，不拿它停住新选的
            if case .written = answer {} else if try await library.chosenModel(for: .projectIntro) != chosen { return .more }
            try await finish(work.job, answer, by: asker.name)
            return .more
        } catch {
            AgentLog.write("项目介绍出错，过一会儿再看：\(error)")
            return .rest(600)
        }
    }

    enum Outcome<Answer: Sendable>: Sendable {
        case written(Answer)
        case unfit(String)
        case failed(AIClient.Failure)
    }

    /// 问一个项目
    static func ask(_ asker: any AIAsker, _ material: IntroPrompt.Material) async -> Outcome<IntroAnswer> {
        await ask(asker, { IntroPrompt.messages(material, complaint: $0) }) { said throws(IntroAnswer.Unfit) in try IntroAnswer.read(said, of: material) }
    }

    /// 写回来的不合格就告诉它哪里不对再问一回（重新整理时也用它，Reworker）
    static func ask<Answer: Sendable>(_ asker: any AIAsker, _ messages: (String?) -> [AIClient.Message],
                                      read: (String) throws(IntroAnswer.Unfit) -> Answer) async -> Outcome<Answer> {
        var complaint: String?
        for _ in 1...2 {
            switch await asker.askLong(messages(complaint)) {
            case .failure(let failure): return .failed(failure)
            case .success(let reply):
                do { return .written(try read(reply.text)) } catch { complaint = error.why }
            }
            guard !Task.isCancelled else { break }
        }
        return .unfit(complaint ?? "")
    }

    private func finish(_ job: IntroRecords.Job, _ outcome: Outcome<IntroAnswer>, by model: String) async throws {
        switch outcome {
        case .written(let answer):
            try await library.keepIntro(answer, for: job, by: model)
            (busy, missed) = (0, [])
        case .failed(let failure):
            if let temporary = failure.temporary {
                busy += 1
                pause = (Date().addingTimeInterval(failure.wait ?? pace.delays[min(busy, pace.delays.count) - 1]), temporary.waits)
            } else if failure.reach == .everything {
                try await library.setIntrosStopped(failure.plain)
            } else {
                try await miss(job, failure.plain, counts: failure.reach == .unsure)
            }
        case .unfit(let why): try await miss(job, "模型的回复不符合要求：\(why)", counts: true)
        }
    }

    private func miss(_ job: IntroRecords.Job, _ why: String, counts: Bool) async throws {
        AgentLog.write("项目介绍：第 \(job.item) 条没写成：\(why)")
        let again = job.tries < pace.retries.count ? await library.now().addingTimeInterval(pace.retries[job.tries]) : nil
        try await library.missIntro(job, why, again: again)
        guard counts else { return }
        missed.insert(job.item)
        if missed.count >= pace.most { try await library.setIntrosStopped("连续 \(pace.most) 个项目未能生成：\(why)") }
    }
}
