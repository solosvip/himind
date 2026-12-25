import Foundation
import Shared

/// 重做封面那件活（GitHub这条线第 09 张）：用户点一次画一张，照先后一张一张来，画好自己换上。
/// 画一张要花钱：下单以前先记下，一单只发一回，没成的写原因、等用户点重试，绝不自己再来。
/// 后台重开时：拿到过任务号的接着等同一个任务；发出去了、没拿到任务号的取不回来了，照实说。
/// 有任务号、没等到的（等满了、网断了、图下载不了）也留着任务号：钱多半已经花了，用户再点是接着取这一张，不重新下单。
/// 接口说没画成、没有这个任务，或者下单过了 giveUp 还没有的，才放掉它，下回重新画。
actor CoverPainter {
    struct Pace: Sendable {
        /// 隔多久去看一眼画好没有
        var pause = Duration.seconds(3)
        /// 有任务号的一张最多等多久：排队的时候十几分钟也有
        var patience = Duration.seconds(20 * 60)
        /// 接着取的（后台重开、用户点了继续获取）至少再等这么久
        var again = Duration.seconds(5 * 60)
        /// 下单以后过了这么多秒还没有，不再指望它
        var giveUp: TimeInterval = 3600
    }

    private let library: Library
    private let models: AIModelBook
    private let fetcher: MediaFetcher
    private let desk: CoverDesk
    private let pace: Pace
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, models: AIModelBook, fetcher: MediaFetcher, desk: CoverDesk, pace: Pace) {
        self.library = library
        self.models = models
        self.fetcher = fetcher
        self.desk = desk
        self.pace = pace
    }

    func wake() async { await loop.wake() }
    /// 后台停了：手上这一张不等了，记着的任务号下回接着等
    func stop() async { await loop.stop() }
    /// 眼下能做的都做完（检查用）
    func idle() async { await loop.idle() }

    func draw(_ item: Int64) async throws -> ProjectCoverAPI.Redraw {
        try await library.askCover(item)
        await loop.wake()
        return try await library.redraw(of: item)
    }

    private func step() async -> StepLoop.Next {
        do {
            guard let job = try await library.nextRedraw() else { return .rest(nil) }
            do {
                let picture = try await paint(job)
                // 停后台时断掉的不算没画成：照记着的那一步，下回接着来
                guard !Task.isCancelled else { return .rest(nil) }
                try await wear(picture, item: job.item)
                try await library.redrawDone(job.item)
            } catch let rejection as Rejection {
                guard !Task.isCancelled else { return .rest(nil) }
                AgentLog.write("重做封面：第 \(job.item) 条没画成：\(rejection.message)")
                try await library.redrawFailed(job.item, rejection.message, kept: false)
            } catch let lost as ImageClient.Lost {
                guard !Task.isCancelled else { return .rest(nil) }
                let late = job.sent.map { sent in sent.addingTimeInterval(pace.giveUp) } ?? .distantFuture
                let kept = await library.now() < late && lost.alive
                AgentLog.write("重做封面：第 \(job.item) 条没拿到\(kept ? "，任务号留着" : "")：\(lost.failure.message)")
                try await library.redrawFailed(job.item, lost.failure.message, kept: kept)
            }
            return .more
        } catch {
            AgentLog.write("重做封面出错，过一会儿再看：\(error)")
            return .rest(600)
        }
    }

    /// 拿到画好的那张；没成的抛 Rejection，写着给用户看的原因；下过单没等到的抛 ImageClient.Lost
    private func paint(_ job: CoverRecords.Job) async throws -> Data {
        if let sent = job.sent {
            guard let task = job.task else { throw Self.trouble("himind 在生成途中退出，未收到图片，接口可能已计费") }
            guard let drawer = try await models.drawer(job.model) else { throw Self.trouble("所用的图片生成模型已删除，无法取回图片") }
            // 关掉了很久才重开的也去问一问：多半早就画好了
            let left = max(pace.again, pace.patience - .seconds((await library.now()).timeIntervalSince(sent)))
            return try await drawer.client(pace.pause).collect(task, drawer.target, until: .now + left).get()
        }
        guard let drawer = try await models.drawer() else { throw Self.trouble("未选择图片生成模型，请在设置的「AI 功能」中为「重做封面」选择") }
        let prompt = try await library.coverOrder(job.item)
        let deadline = ContinuousClock.now + pace.patience
        try await library.redrawSent(job.item, to: drawer.id)
        switch try Self.got(await drawer.client(pace.pause).order(prompt, drawer.target)) {
        case .picture(let data): return data
        case .task(let task):
            try await library.redrawGot(task, for: job.item)
            return try await drawer.client(pace.pause).collect(task, drawer.target, until: deadline).get()
        }
    }

    /// 缩到够用的大小，留一份，换上
    private func wear(_ picture: Data, item: Int64) async throws {
        let kept: Data
        do { kept = try await fetcher.fitted(picture, width: ProjectCover.widest) } catch { throw Self.trouble("接口返回的内容不是可用的图片") }
        _ = try await desk.use(try await library.addCover(kept, item: item, drawn: true), item: item)
    }

    private static func got<T>(_ result: Result<T, AIClient.Failure>) throws -> T {
        switch result {
        case .success(let value): return value
        case .failure(let failure): throw trouble(failure.message)
        }
    }

    private static func trouble(_ message: String) -> Rejection { Rejection(status: 502, message: message) }
}
