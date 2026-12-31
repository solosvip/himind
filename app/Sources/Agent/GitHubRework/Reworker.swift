import Foundation
import Shared

/// 重新整理那件活（GitHub这条线第 16 张）：照名单一次问一个项目（Library+Rework），后台重开接着来，整理好的不重问。
/// 模型忙、连不上：在等，自己会好。密钥不对、余额不足、连着几个都没整理成：写清原因，隔一会儿自己放一个出去试（Comeback）；没轮到的不算没整理成。
actor Reworker {
    typealias API = ProjectReworkAPI

    private let library: Library
    private let models: AIModelBook
    private let pace: IntroWriter.Pace
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }
    private var pause: (until: Date, why: String)?
    /// 模型忙了几回、连着几个没整理成；成一个清零
    private var busy = 0
    private var missed = 0
    private var comeback: Comeback<Never>

    init(library: Library, models: AIModelBook, pace: IntroWriter.Pace = .init()) {
        self.library = library
        self.models = models
        self.pace = pace
        comeback = Comeback(pace.comeback)
    }

    func wake() async { await loop.wake() }
    /// 后台停了：手上这一个不问了，它还排着
    func stop() async { await loop.stop() }
    /// 眼下能做的都做完（检查用）
    func idle() async { await loop.idle() }

    func state() async throws -> API.State {
        var state = try await library.reworkState()
        guard var run = state.run, run.phase == .sampling || run.phase == .running, let pause, pause.until > Date() else { return state }
        (run.held, run.until) = (pause.why, pause.until)
        state.run = run
        return state
    }

    func act(_ act: API.Act) async throws -> API.State {
        switch act.action {
        case .start:
            guard let mode = act.mode else { throw Rejection.badRequest("mode 要写 all、tags 里的一个") }
            try await library.startRework(mode)
        case .proceed: try await library.proceedRework()
        case .pause: try await library.pauseRework()
        case .finish: try await library.finishRework()
        case .retry: try await library.retryRework(act.id)
        }
        if act.action != .pause {
            (busy, missed, pause) = (0, 0, nil)
            comeback.reset()
            await loop.wake()
        }
        return try await state()
    }

    // MARK: - 一步

    private func step() async -> StepLoop.Next {
        do {
            if let left = pause?.until.timeIntervalSinceNow, left > 0 { return .rest(left) }
            pause = nil
            guard let job = try await library.nextRework() else { return .rest(nil) }
            let asker: (any AIAsker)?
            do { asker = try await models.asker(for: .projectIntro) } catch {
                AgentLog.write("重新整理：读不出所选模型的密钥：\(error)")
                pause = (Date().addingTimeInterval(pace.keyless), "无法读取所选模型的密钥，稍后自动重试")
                return .more
            }
            guard let asker else {
                try await library.pauseRework("所选的模型不可用，请在设置的「AI 功能」中为「GitHub 项目介绍」重新选择")
                return .rest(nil)
            }
            let answer = await Self.ask(asker, job)
            // 停后台时断掉的不算没整理成
            guard !Task.isCancelled else { return .rest(nil) }
            try await finish(job, answer)
            return .more
        } catch {
            AgentLog.write("重新整理出错，过一会儿再看：\(error)")
            return .rest(600)
        }
    }

    private static func ask(_ asker: any AIAsker, _ job: Library.ReworkJob) async -> IntroWriter.Outcome<Library.Reworked> {
        switch job.run.mode {
        case .all:
            return await IntroWriter.ask(asker, { IntroPrompt.messages(job.material, complaint: $0) }) { said throws(IntroAnswer.Unfit) in
                let answer = try IntroAnswer.read(said, of: job.material)
                return .init(intro: answer.intro, tags: answer.intro.tags, suggested: answer.suggested)
            }
        case .tags:
            return await IntroWriter.ask(asker, { TagPick.messages(job.material, intro: job.intro, complaint: $0) }) { said throws(IntroAnswer.Unfit) in
                let pick = try TagPick.read(said, of: job.material.tags)
                return .init(intro: nil, tags: pick.tags, suggested: pick.suggested)
            }
        }
    }

    private func finish(_ job: Library.ReworkJob, _ outcome: IntroWriter.Outcome<Library.Reworked>) async throws {
        switch outcome {
        case .written(let fresh):
            try await library.keepRework(fresh, for: job)
            (busy, missed) = (0, 0)
            _ = comeback.over()
        case .failed(let failure):
            if let waits = failure.waits {
                busy += 1
                pause = (Date().addingTimeInterval(failure.rests(busy, pace.delays)), waits)
            } else if failure.reach == .everything {
                hold(failure.plain)
            } else {
                try await miss(job, failure.plain, counts: failure.reach == .unsure)
            }
        case .unfit(let why): try await miss(job, "模型的回复不符合要求：\(why)", counts: true)
        }
    }

    private func miss(_ job: Library.ReworkJob, _ why: String, counts: Bool) async throws {
        AgentLog.write("重新整理：第 \(job.item) 条没整理成：\(why)")
        try await library.missRework(job, why)
        guard counts else { return }
        missed += 1
        if missed >= pace.most { hold("连续 \(pace.most) 个项目未能整理：\(why)", costly: true) }
    }

    /// 停住，写清为什么；隔一会儿自己放一个出去试
    private func hold(_ why: String, costly: Bool = false) {
        AgentLog.write("重新整理停住了：\(why)")
        comeback.stopped(costly: costly, Date())
        pause = (Date().addingTimeInterval(comeback.left(Date())), why + "，稍后自动继续")
    }
}
