import Foundation
import Shared

/// 手机发来的（GitHub这条线第 05 张）、跟着星标收的（第 07 张）GitHub 项目，himind 自己去收：手机发来的记在收件箱的名单里（WaitingRecords），
/// 点过星的记在 StarRecords，手机发来的先收。一个一个打开公开主页存下，存好的划掉。
/// 从 HiGitHub 搬来、还没有说明书的（第 06 张，ReadmeRecords）也排在这条队里，排最后；用户点开了哪个，先取哪个。
/// 排着的都记在资料库里，后台中途退了、电脑关了，下回接着收，不漏。
/// - 一次取一个、太快了停到几点、连不上歇多久照 CollectQueue（和收哔哩哔哩的一套）。
/// - 项目不在了、读不出来的：写明原因留在收件箱里，等用户点「重试」；后面的照收。
actor GitHubCollector: QueuedCollector {
    /// 要收的一个
    private enum Errand {
        /// 手机发来的，名单里记着的地址
        case sent(String)
        case star(StarRecords.Waiting)
        /// 补说明书：哪一条收藏；opened 是用户正开着它
        case readme(Int64, GitHubLink, opened: Bool)

        var url: String {
            switch self {
            case .sent(let url): url
            case .star(let star): star.link.url
            case .readme(_, let link, _): link.url
            }
        }
    }

    private let library: Library
    private let downloads: Downloads
    private let client: GitHubClient
    var queue: CollectQueue
    /// 用户点开的、还没有说明书的那个项目（收藏编号）：先取它
    private var opened: Int64?
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, downloads: Downloads, client: GitHubClient, pace: CollectQueue.Pace = .init()) {
        self.library = library
        self.downloads = downloads
        self.client = client
        queue = CollectQueue(pace: pace)
    }

    /// 后台起来时：上回没收完的接着收
    func resume() async {
        if let until = try? await library.collectRest(.github), until > library.now() { queue.hold(Self.tooFast, until: until, now: library.now()) }
        await loop.wake()
    }

    func stop() async { await loop.stop() }

    /// 刚记进名单了几个：去收
    func wake() async { await loop.wake() }

    /// 用户点开了一个项目：还没有说明书的先取它的
    func open(_ item: Int64) async {
        guard (try? await library.wantsReadme(item)) == true else { return }
        opened = item
        await loop.wake()
    }

    private func step() async -> StepLoop.Next {
        if let seconds = queue.wait() { return .rest(seconds) }
        guard let errand = await nextUp(), let link = GitHubLink(errand.url) else { return .rest(nil) }
        queue.begin(errand.url)
        defer { queue.end() }
        do {
            let (now, raw) = try await client.project(link)
            if case .readme(let item, _, let opened) = errand {
                try await library.fillReadme(item, try Self.capture(now, raw, .refresh, at: library.now()), soon: opened)
                await downloads.kick()
            } else {
                queue.tell(link.key, .saved(try await save(now, raw, for: errand, sent: link)))
            }
            queue.went(errand.url)
        } catch let trouble as GitHubClient.Trouble {
            guard !Task.isCancelled else { return .rest(nil) }
            await stumble(on: link, errand, trouble)
        } catch {
            guard !Task.isCancelled else { return .rest(nil) }
            AgentLog.write("GitHub 项目 \(link.fullName) 没存下：\(error)")
            await giveUp(link, errand, (error as? Rejection)?.message ?? "保存时出错，详细信息已记录在后台日志中")
        }
        return .more
    }

    private func nextUp() async -> Errand? {
        do {
            if let item = opened {
                opened = nil
                if let next = try await library.nextReadme(opened: item), next.item == item { return .readme(item, next.link, opened: true) }
            }
            if let url = try await library.nextWaiting(.github) { return .sent(url) }
            if let star = try await library.nextStar() { return .star(star) }
            return try await library.nextReadme(opened: nil).map { .readme($0.item, $0.link, opened: false) }
        } catch {
            AgentLog.write("排着的 GitHub 项目没读出来：\(error)")
            return nil
        }
    }

    /// 走插件存下时的同一条路：同一份读法、同一套规矩
    private func save(_ link: GitHubLink, _ raw: JSONValue, for errand: Errand, sent: GitHubLink) async throws -> PluginProtocol.Status {
        let capture = try Self.capture(link, raw, .save, at: library.now())
        let status = if case .star(let star) = errand { try await library.collectStar(star, capture) } else { try await library.collect(capture) }
        if status != .alreadyCollected { await downloads.kick() }
        try await library.crossOffGitHub([sent, link])
        return status
    }

    private static func capture(_ link: GitHubLink, _ raw: JSONValue, _ action: PluginProtocol.Action, at time: Date) throws -> Capture {
        let request = CollectRequest(kind: .project, action: action, rootId: raw["id"].string ?? "", rootURL: link.url, pageURL: link.url,
                                     capturedAt: CoreDatabase.timestamp(time), raw: raw)
        return try Source.github.adapter.capture(request)
    }

    private func stumble(on link: GitHubLink, _ errand: Errand, _ trouble: GitHubClient.Trouble) async {
        switch trouble {
        case .gone: await giveUp(link, errand, "项目不存在，或已设为私密")
        case .blocked: await giveUp(link, errand, "GitHub 已停用这个项目")
        case .elsewhere: await giveUp(link, errand, "链接跳转到了其他网站")
        case .unreadable: await giveUp(link, errand, "未能读取项目内容，可在 Chrome 中打开后保存")
        case .tooFast(let seconds):
            let until = queue.tooFast(Self.tooFast, seconds, now: library.now())
            try? await library.setCollectRest(.github, until)
        case .offline: queue.offline("无法连接 GitHub", now: library.now())
        case .down:
            if !queue.broke(errand.url, "GitHub 暂时无法访问", now: library.now()) { await giveUp(link, errand, "GitHub 暂时无法打开这个项目") }
        }
    }

    private func giveUp(_ link: GitHubLink, _ errand: Errand, _ why: String) async {
        queue.drop(errand.url)
        do {
            switch errand {
            case .sent(let url): try await library.setWaitingProblem(url, why)
            case .star(let star): try await library.failStar(star.link, why)
            case .readme(let item, _, _): try await library.failReadme(item, why)
            }
        } catch {
            // 没记上的话它还排在头一个：歇一会儿，别对着同一个一直取
            AgentLog.write("GitHub 项目没收成的原因没记上：\(error)")
            queue.offline("保存时出错", now: library.now())
        }
        queue.tell(link.key, .failed(why))
    }

    private static let tooFast = "GitHub 限制了访问频率"
}

extension Library {
    /// 一个项目存下了：手机发来的那个名字、它现在的名字，名单里都划掉
    func crossOffGitHub(_ links: [GitHubLink]) throws {
        try database.waiting.crossOff(source: .github, articles: links.map(\.key), addresses: [], at: now())
        try crossOffStars(links)
    }
}
