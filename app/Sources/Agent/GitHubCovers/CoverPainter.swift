import Foundation
import Shared

/// 重做封面那件活（GitHub这条线第 09、18 张）：用户点一次画一张，照先后来，最多同时画设置里定的那几张，画好自己换上。
/// 画一张要花钱：下单以前先记下，一单只发一回，没成的写原因、等用户点重试，绝不自己再来。
/// 只有接口说太频繁、没收这一单的（没花钱）放回去，大家都歇一会儿再发，几回都不收才算没画成。
/// 后台重开时：拿到过任务号的接着等同一个任务；发出去了、没拿到任务号的取不回来了，照实说。
/// 有任务号、没等到的（等满了、网断了、图下载不了）也留着任务号：钱多半已经花了，用户再点是接着取这一张，不重新下单。
/// 接口说没画成、没有这个任务，或者下单过了 giveUp 还没有的，才放掉它，下回重新画。
/// 图拿到了、存不进资料库的（磁盘满了）也当场写明，有任务号的一样留着。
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
        /// 接口说太频繁、没说几秒再来时歇多久；第二回歇两倍
        var breather = Duration.seconds(20)
        /// 同一张最多歇几回
        var breathers = 3
    }

    /// 接口说太频繁，没收这一单
    private struct Crowded: Error {
        let failure: AIClient.Failure
    }

    /// 图拿到了，存不进资料库
    private struct Unsaved: Error {
        let reason: any Error
    }

    private let library: Library
    private let models: AIModelBook
    private let fetcher: MediaFetcher
    private let desk: CoverDesk
    private let pace: Pace
    /// 能同时画几张就有几路，每一路一张接一张；眼下画满了的那几路闲着
    private lazy var lanes = (0..<AIModelAPI.Drawing.maxParallel).map { _ in StepLoop { [weak self] in await self?.step() ?? .rest(nil) } }
    /// 手上正画着的
    private var busy: Set<Int64> = []
    /// 接口说太频繁：到这时候再发
    private var held: ContinuousClock.Instant?
    /// 图拿到了、没存进资料库的：磁盘满了时原因多半也写不进去，记在这里，能写了再写
    private var unsaved: Set<Int64> = []
    /// 哪一张歇过几回
    private var crowded: [Int64: Int] = [:]

    init(library: Library, models: AIModelBook, fetcher: MediaFetcher, desk: CoverDesk, pace: Pace) {
        self.library = library
        self.models = models
        self.fetcher = fetcher
        self.desk = desk
        self.pace = pace
    }

    func wake() async { for lane in lanes { await lane.wake() } }
    /// 后台停了：手上这几张不等了，记着的任务号下回接着等
    func stop() async {
        let lanes = lanes
        await withTaskGroup { group in for lane in lanes { group.addTask { await lane.stop() } } }
    }

    /// 眼下能做的都做完（检查用）：一路做完会叫别的几路再看一眼，所以等到一圈下来都闲着
    func idle() async {
        while true {
            var ran = false
            for lane in lanes where await lane.running {
                ran = true
                await lane.idle()
            }
            if !ran { return }
        }
    }

    func draw(_ item: Int64) async throws -> ProjectCoverAPI.Redraw {
        try await library.askCover(item)
        await wake()
        return try await library.redraw(of: item)
    }

    /// 几个项目一起；order 是 false 只看一眼要花多少
    func draw(_ items: [Int64], order: Bool) async throws -> ProjectCoverAPI.Quote {
        let quote = try await library.askCovers(items, order: order)
        if order { await wake() }
        return quote
    }

    private func step() async -> StepLoop.Next {
        do {
            if let held, held > .now { return .rest((held - .now) / .seconds(1)) }
            guard let job = try await claim() else { return .rest(nil) }
            let next = try await carry(job)
            // 设置里调大了同时画几张的，闲着的几路从这时候起跟着画
            if case .more = next { await wake() }
            return next
        } catch {
            AgentLog.write("重做封面出错，过一会儿再看：\(error)")
            return .rest(600)
        }
    }

    /// 领下一张；问的这一会儿别的一路先拿走了的，再问一次
    private func claim() async throws -> CoverRecords.Job? {
        while let job = try await library.nextRedraw(except: busy) {
            if busy.insert(job.item).inserted { return job }
        }
        return nil
    }

    private func carry(_ job: CoverRecords.Job) async throws -> StepLoop.Next {
        defer { busy.remove(job.item) }
        if job.sent != nil, unsaved.contains(job.item) {
            try await tellUnsaved(job.item)
            return .more
        }
        do {
            guard let picture = try await paint(job) else { return .more }
            // 停后台时断掉的不算没画成：照记着的那一步，下回接着来
            guard !Task.isCancelled else { return .rest(nil) }
            try await wear(picture, item: job.item)
            try await library.redrawDone(job.item)
            crowded[job.item] = nil
        } catch let refusal as Crowded {
            guard !Task.isCancelled else { return .rest(nil) }
            return try await breathe(job.item, refusal.failure)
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
        } catch let failure as Unsaved {
            guard !Task.isCancelled else { return .rest(nil) }
            AgentLog.write("重做封面：第 \(job.item) 条画好了，没存进去：\(failure.reason)")
            unsaved.insert(job.item)
            try await tellUnsaved(job.item)
        }
        return .more
    }

    private func tellUnsaved(_ item: Int64) async throws {
        try await library.redrawFailed(item, "图片已生成，但无法存入资料库，请检查电脑的可用空间", kept: true)
        unsaved.remove(item)
    }

    /// 接口没收这一单：放回去，都歇一会儿；歇够了几回还不收的写原因
    private func breathe(_ item: Int64, _ failure: AIClient.Failure) async throws -> StepLoop.Next {
        let turn = crowded[item, default: 0] + 1
        guard turn <= pace.breathers else {
            crowded[item] = nil
            AgentLog.write("重做封面：第 \(item) 条没画成：\(failure.message)")
            try await library.redrawFailed(item, failure.message, kept: false)
            return .more
        }
        crowded[item] = turn
        let pause = failure.wait.map { Duration.seconds($0) } ?? pace.breather * turn
        held = max(held ?? .now, .now + pause)
        AgentLog.write("重做封面：接口说太频繁，第 \(item) 条放回去，\(Int(pause / .seconds(1))) 秒后再发")
        try await library.redrawBack(item)
        return .more
    }

    /// 拿到画好的那张；刚被取消、没发出去的是 nil；没成的抛 Rejection，写着给用户看的原因；下过单没等到的抛 ImageClient.Lost
    private func paint(_ job: CoverRecords.Job) async throws -> Data? {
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
        guard try await library.redrawSent(job.item, to: drawer.id) else { return nil }
        switch await drawer.client(pace.pause).order(prompt, drawer.target) {
        case .failure(let failure) where failure.temporary == .busy: throw Crowded(failure: failure)
        case .failure(let failure): throw Self.trouble(failure.message)
        case .success(.picture(let data)): return data
        case .success(.task(let task)):
            try await library.redrawGot(task, for: job.item)
            return try await drawer.client(pace.pause).collect(task, drawer.target, until: deadline).get()
        }
    }

    /// 缩到够用的大小，留一份，换上
    private func wear(_ picture: Data, item: Int64) async throws {
        let kept: Data
        do { kept = try await fetcher.fitted(picture, width: ProjectCover.widest) } catch { throw Self.trouble("接口返回的内容不是可用的图片") }
        do {
            _ = try await desk.use(try await library.addCover(kept, item: item, drawn: true), item: item)
        } catch let rejection as Rejection { throw rejection } catch { throw Unsaved(reason: error) }
    }

    private static func trouble(_ message: String) -> Rejection { Rejection(status: 502, message: message) }
}
