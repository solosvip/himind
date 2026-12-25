import Foundation
import Shared

/// 手机发来的哔哩哔哩视频、动态、专栏，himind 自己去收（哔哩哔哩这条线第 10 张）：记在收件箱的名单里（WaitingRecords），一条一条问来存下，存好的划掉。
/// 一次取一条、太快了停到几点、连不上歇多久照 CollectQueue（和收 GitHub 项目的一套），歇得比 GitHub 久一点。
/// 对着同一条接连说几回太快了，多半是这一条不登录不给看：不再拿它去问，后面的照收。
/// 已经删掉的、不登录拿不到的（视频动态、转发的动态、老专栏）写明原因留在收件箱里；拿不到的在 Chrome 里打开、用插件存下以后划掉。
/// 这样存的没有字幕和评论，在 Chrome 里打开再抓一次能补上。
actor BiliCollector: QueuedCollector {
    static let pace = CollectQueue.Pace(gap: 5, tooFast: [300, 900, 1800])
    /// 不登录拿不到的：再试多少回都一样
    static let needsChrome = "需在 Chrome 中打开后保存"
    private static let tooFast = "哔哩哔哩限制了访问频率"

    private let library: Library
    private let downloads: Downloads
    private let client: BiliClient
    var queue: CollectQueue
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, downloads: Downloads, client: BiliClient, pace: CollectQueue.Pace = BiliCollector.pace) {
        self.library = library
        self.downloads = downloads
        self.client = client
        queue = CollectQueue(pace: pace)
    }

    /// 后台起来时：上回没收完的接着收
    func resume() async {
        if let until = try? await library.collectRest(.bili), until > library.now() { queue.hold(Self.tooFast, until: until, now: library.now()) }
        await loop.wake()
    }

    func stop() async { await loop.stop() }

    func wake() async { await loop.wake() }

    private func step() async -> StepLoop.Next {
        if let seconds = queue.wait() { return .rest(seconds) }
        guard let url = await nextUp(), let link = BiliLink(url) else { return .rest(nil) }
        queue.begin(url)
        defer { queue.end() }
        do {
            queue.tell(link.key, .saved(try await save(try await client.read(link), from: link)))
            queue.went(url)
        } catch let trouble as BiliClient.Trouble {
            guard !Task.isCancelled else { return .rest(nil) }
            await stumble(on: link, url, trouble)
        } catch {
            guard !Task.isCancelled else { return .rest(nil) }
            AgentLog.write("哔哩哔哩的 \(link.key) 没存下：\(error)")
            await giveUp(link, url, (error as? Rejection)?.message ?? "保存时出错，详细信息已记录在后台日志中")
        }
        return .more
    }

    private func nextUp() async -> String? {
        do { return try await library.nextWaiting(.bili) } catch {
            AgentLog.write("排着的哔哩哔哩链接没读出来：\(error)")
            return nil
        }
    }

    /// 走插件存下时的同一条路：同一份读法、同一套规矩
    private func save(_ found: BiliClient.Found, from link: BiliLink) async throws -> PluginProtocol.Status {
        let page = found.kind == .video ? BiliVideo.watch(found.id) : BiliOpus.page(found.id)
        let request = CollectRequest(kind: found.kind, rootId: found.id, rootURL: page, pageURL: page,
                                     capturedAt: CoreDatabase.timestamp(library.now()), raw: found.raw)
        let capture = try Source.bili.adapter.capture(request)
        let status = try await library.collect(capture)
        if status != .alreadyCollected { await downloads.kick() }
        try await library.crossOffWaiting(.bili, articles: [link.key] + capture.memberIds, addresses: [])
        return status
    }

    private func stumble(on link: BiliLink, _ url: String, _ trouble: BiliClient.Trouble) async {
        let video = if case .video = link.kind { true } else { false }
        switch trouble {
        case .gone: await giveUp(link, url, video ? "视频已不可访问" : "内容已不可访问")
        case .reviewing: await giveUp(link, url, "视频正在审核，暂时无法保存")
        case .needsChrome: await giveUp(link, url, Self.needsChrome)
        case .unreadable: await giveUp(link, url, "未能读取内容，可在 Chrome 中打开后保存")
        case .tooFast:
            let until = queue.tooFast(Self.tooFast, nil, now: library.now())
            try? await library.setCollectRest(.bili, until)
            if !queue.again(url) { await giveUp(link, url, "哔哩哔哩限制了访问，可在 Chrome 中打开后保存") }
        case .offline: queue.offline("无法连接哔哩哔哩", now: library.now())
        case .down:
            if !queue.broke(url, "哔哩哔哩暂时无法访问", now: library.now()) { await giveUp(link, url, "哔哩哔哩暂时无法打开此内容") }
        }
    }

    private func giveUp(_ link: BiliLink, _ url: String, _ why: String) async {
        queue.drop(url)
        do { try await library.setWaitingProblem(url, why) } catch {
            // 没记上的话它还排在头一个：歇一会儿，别对着同一个一直取
            AgentLog.write("哔哩哔哩的链接没收成的原因没记上：\(error)")
            queue.offline("保存时出错", now: library.now())
        }
        queue.tell(link.key, .failed(why))
    }
}
