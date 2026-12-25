import Foundation
import Shared

/// 手机发来的 Instagram 帖子，himind 自己去收（Instagram这条线第 08 张）：不登录就看得到的公开帖子，一条一条读来存下，存好的从收件箱里划掉。
/// 一次取一条、太快了停到几点、连不上歇多久照 CollectQueue；Instagram 被问烦了会一直叫人登录，歇得最久。
/// 要登录才看得到的、已经删掉的、拿来没有声音的，写明原因留在收件箱里，在 Chrome 里打开、用插件存下以后划掉。
/// 图和视频的地址几天就失效：存下马上去下（和插件存下的一样，设置「收集」里那一行管着）。
actor InsCollector: QueuedCollector {
    static let pace = CollectQueue.Pace(gap: 8, tooFast: [900, 3600, 10_800])
    static let hidden = "已删除或需要登录，可在 Chrome 中打开后保存"
    static let mute = "不登录取不到配乐，需在 Chrome 中打开后保存"
    static let needsChrome = "需在 Chrome 中打开后保存"
    private static let tooFast = "Instagram 限制了访问频率"

    private let library: Library
    private let downloads: Downloads
    private let client: InsClient
    var queue: CollectQueue
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, downloads: Downloads, client: InsClient, pace: CollectQueue.Pace = InsCollector.pace) {
        self.library = library
        self.downloads = downloads
        self.client = client
        queue = CollectQueue(pace: pace)
    }

    /// 没收成的里，再试多少回都一样的不给「重试」
    static func canRetry(_ problem: String?) -> Bool { ![hidden, mute, needsChrome].contains(problem) }

    /// 后台起来时：上回没收完的接着收
    func resume() async {
        if let until = try? await library.collectRest(.ins), until > library.now() { queue.hold(Self.tooFast, until: until, now: library.now()) }
        await loop.wake()
    }

    func stop() async { await loop.stop() }

    func wake() async { await loop.wake() }

    private func step() async -> StepLoop.Next {
        if let seconds = queue.wait() { return .rest(seconds) }
        guard let url = await nextUp() else { return .rest(nil) }
        // 没问到是哪一条的分享链接：himind 不知道去要什么
        guard let code = InsLink(url)?.code else {
            await giveUp(url, url, Self.needsChrome)
            return .more
        }
        queue.begin(url)
        defer { queue.end() }
        do {
            queue.tell(code, .saved(try await save(try await client.read(code), code)))
            queue.went(url)
        } catch let trouble as InsClient.Trouble {
            guard !Task.isCancelled else { return .rest(nil) }
            await stumble(on: code, url, trouble)
        } catch {
            guard !Task.isCancelled else { return .rest(nil) }
            AgentLog.write("Instagram 的 \(code) 没存下：\(error)")
            await giveUp(code, url, (error as? Rejection)?.message ?? "保存时出错，详细信息已记录在后台日志中")
        }
        return .more
    }

    private func nextUp() async -> String? {
        do { return try await library.nextWaiting(.ins) } catch {
            AgentLog.write("排着的 Instagram 链接没读出来：\(error)")
            return nil
        }
    }

    /// 走插件存下时的同一条路：同一份读法、同一套规矩
    private func save(_ raw: JSONValue, _ code: String) async throws -> PluginProtocol.Status {
        let page = InsClient.page(code)
        let request = CollectRequest(kind: .post, rootId: code, rootURL: page, pageURL: page,
                                     capturedAt: CoreDatabase.timestamp(library.now()), raw: raw)
        let status = try await library.collect(try (library.source(Source.ins.id) ?? .ins).adapter.capture(request))
        if status != .alreadyCollected { await downloads.kick() }
        try await library.crossOffWaiting(.ins, articles: [code], addresses: [])
        return status
    }

    private func stumble(on code: String, _ url: String, _ trouble: InsClient.Trouble) async {
        switch trouble {
        case .hidden: await giveUp(code, url, Self.hidden)
        case .mute: await giveUp(code, url, Self.mute)
        case .unreadable: await giveUp(code, url, "未能读取内容，可在 Chrome 中打开后保存")
        case .tooFast:
            let until = queue.tooFast(Self.tooFast, nil, now: library.now())
            try? await library.setCollectRest(.ins, until)
            if !queue.again(url) { await giveUp(code, url, "Instagram 限制了访问，可在 Chrome 中打开后保存") }
        case .offline: queue.offline("无法连接 Instagram", now: library.now())
        case .down:
            if !queue.broke(url, "Instagram 暂时无法访问", now: library.now()) { await giveUp(code, url, "Instagram 暂时无法打开此内容") }
        }
    }

    private func giveUp(_ key: String, _ url: String, _ why: String) async {
        queue.drop(url)
        do { try await library.setWaitingProblem(url, why) } catch {
            // 没记上的话它还排在头一个：歇一会儿，别对着同一个一直取
            AgentLog.write("Instagram 的链接没收成的原因没记上：\(error)")
            queue.offline("保存时出错", now: library.now())
        }
        queue.tell(key, .failed(why))
    }
}
