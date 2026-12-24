import Foundation
import Shared

/// 手机发来的 GitHub 项目，himind 自己去收（GitHub这条线第 05 张）：记在收件箱的名单里（WaitingRecords），一个一个打开公开主页存下，存好的划掉。
/// 排着的都在名单里，后台中途退了、电脑关了，下回接着收，不漏。
/// - 一次只取一个，中间歇几秒。
/// - 对方说太快了：停到它说的时间，中间发来的排着；停到几点记在资料库里，后台重开也照它等。
/// - 连不上、GitHub 自己出错：歇一会儿自己再来，越歇越久，最多五分钟。
/// - 项目不在了、读不出来的：写明原因留在收件箱里，等用户点「重试」；后面的照收。
actor GitHubCollector {
    /// 歇多久（秒）；检查调短
    struct Pace: Sendable {
        var gap = 3.0
        /// 对方没说过多久再来时等多久，连着几回一回比一回久
        var tooFast = [60.0, 300, 900]
        var offline = [30.0, 60, 120, 300]
        /// GitHub 对着同一个项目出错几回就不再自己试
        var givesUp = 3
    }

    enum Outcome: Equatable, Sendable {
        case saved(PluginProtocol.Status)
        /// 没收成，为什么
        case failed(String)
        /// 还排着
        case waiting
    }

    /// 整队停着：为什么、停到什么时候
    private struct Rest {
        let why: String
        let until: Date
        let wake: ContinuousClock.Instant
        /// 用户点「重试」能不能提前接着来：GitHub 说了等到几点的不行
        let patient: Bool
    }

    private let library: Library
    private let downloads: Downloads
    private let client: GitHubClient
    private let pace: Pace
    private var rest: Rest?
    private var notBefore = ContinuousClock.now
    /// 正在取的那个地址
    private var current: String?
    /// 连着几回太快了、连不上
    private var stumbles = 0
    /// 哪个地址让 GitHub 出错了几回
    private var errors: [String: Int] = [:]
    /// Telegram 在等结果的那几个项目（GitHubLink.key），和已经出来的
    private var watched: Set<String> = []
    private var outcomes: [String: Outcome] = [:]
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, downloads: Downloads, client: GitHubClient, pace: Pace = Pace()) {
        self.library = library
        self.downloads = downloads
        self.client = client
        self.pace = pace
    }

    /// 后台起来时：上回没收完的接着收
    func resume() async {
        if let until = try? await library.gitHubRest(), until > library.now() {
            hold(Self.tooFast, seconds: until.timeIntervalSince(library.now()), patient: true)
        }
        await loop.wake()
    }

    func stop() async { await loop.stop() }

    /// 刚记进名单了几个：去收
    func wake() async { await loop.wake() }

    /// 用户点了「重试」：这一条重新排上，整队歇着等联网的不等了
    func retry() async {
        if rest?.patient == false { rest = nil }
        await loop.wake()
    }

    /// 去收，并且等这几个收出结果，最多等 limit；整队停着、到时候还没轮到的回「还排着」（Telegram 照它回话，一次发几十个不让人干等）
    func collect(_ links: [GitHubLink], within limit: Duration) async -> [Outcome] {
        let keys = links.map(\.key)
        watched.formUnion(keys)
        await loop.wake()
        let deadline = ContinuousClock.now + limit
        while keys.contains(where: { outcomes[$0] == nil }), rest == nil, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
        }
        watched.subtract(keys)
        return keys.map { outcomes.removeValue(forKey: $0) ?? .waiting }
    }

    /// 收件箱里这一条现在怎样；problem 是名单里记着的没收成的原因
    func fetch(_ url: String, problem: String?) -> PhoneAPI.Fetch {
        if let problem { return .init(state: .failed, why: problem, canRetry: true) }
        if current == url { return .init(state: .running) }
        if let rest { return .init(state: .paused, why: rest.why, until: rest.until, canRetry: !rest.patient) }
        return .init(state: .queued)
    }

    private func step() async -> StepLoop.Next {
        let wait = max(notBefore, rest?.wake ?? notBefore) - .now
        if wait > .zero { return .rest(wait / .seconds(1)) }
        rest = nil
        guard let url = await nextUp(), let link = GitHubLink(url) else { return .rest(nil) }
        current = url
        defer {
            current = nil
            notBefore = .now + .seconds(pace.gap)
        }
        do {
            let (now, raw) = try await client.project(link)
            let status = try await save(now, raw, sent: link)
            (stumbles, errors[url]) = (0, nil)
            tell(link, .saved(status))
        } catch let trouble as GitHubClient.Trouble {
            guard !Task.isCancelled else { return .rest(nil) }
            await stumble(on: link, listed: url, trouble)
        } catch {
            guard !Task.isCancelled else { return .rest(nil) }
            AgentLog.write("GitHub 项目 \(link.fullName) 没存下：\(error)")
            await giveUp(link, listed: url, (error as? Rejection)?.message ?? "保存时出错，详细信息已记录在后台日志中")
        }
        return .more
    }

    private func nextUp() async -> String? {
        do { return try await library.nextGitHub() } catch {
            AgentLog.write("手机发来的 GitHub 项目没读出来：\(error)")
            return nil
        }
    }

    private func tell(_ link: GitHubLink, _ outcome: Outcome) {
        if watched.contains(link.key) { outcomes[link.key] = outcome }
    }

    /// 走插件存下时的同一条路：同一份读法、同一套规矩
    private func save(_ link: GitHubLink, _ raw: JSONValue, sent: GitHubLink) async throws -> PluginProtocol.Status {
        let request = CollectRequest(kind: .project, rootId: raw["id"].string ?? "", rootURL: link.url, pageURL: link.url,
                                     capturedAt: CoreDatabase.timestamp(library.now()), raw: raw)
        let status = try await library.collect(try Source.github.adapter.capture(request))
        if status != .alreadyCollected { await downloads.kick() }
        try await library.crossOffGitHub([sent, link])
        return status
    }

    private func stumble(on link: GitHubLink, listed url: String, _ trouble: GitHubClient.Trouble) async {
        switch trouble {
        case .gone: await giveUp(link, listed: url, "项目不存在，或已设为私密")
        case .blocked: await giveUp(link, listed: url, "GitHub 已停用这个项目")
        case .elsewhere: await giveUp(link, listed: url, "链接跳转到了其他网站")
        case .unreadable: await giveUp(link, listed: url, "未能读取项目内容，可在 Chrome 中打开后保存")
        case .tooFast(let seconds):
            hold(Self.tooFast, seconds: max(seconds ?? Self.next(pace.tooFast, stumbles), pace.gap), patient: true)
            try? await library.setGitHubRest(rest?.until)
        case .offline: hold("无法连接 GitHub", seconds: Self.next(pace.offline, stumbles), patient: false)
        case .down:
            errors[url, default: 0] += 1
            if errors[url, default: 0] >= pace.givesUp { return await giveUp(link, listed: url, "GitHub 暂时无法打开这个项目") }
            hold("GitHub 暂时无法访问", seconds: Self.next(pace.offline, stumbles), patient: false)
        }
    }

    /// url 是名单里记着的那个地址
    private func giveUp(_ link: GitHubLink, listed url: String, _ why: String) async {
        errors[url] = nil
        do { try await library.setWaitingProblem(url, why) } catch {
            // 没记上的话它还排在头一个：歇一会儿，别对着同一个一直取
            AgentLog.write("GitHub 项目没收成的原因没记上：\(error)")
            hold("保存时出错", seconds: Self.next(pace.offline, stumbles), patient: false)
        }
        tell(link, .failed(why))
    }

    private func hold(_ why: String, seconds: Double, patient: Bool) {
        stumbles += 1
        rest = Rest(why: why, until: library.now().addingTimeInterval(seconds), wake: .now + .seconds(seconds), patient: patient)
    }

    private static let tooFast = "GitHub 限制了访问频率"

    private static func next(_ waits: [Double], _ count: Int) -> Double { waits[min(count, waits.count - 1)] }
}

extension Library {
    private static let gitHubRestKey = "githubRest"

    /// 名单里最早发来、还没收也没出问题的那个项目的地址
    func nextGitHub() throws -> String? { try database.waiting.next(.github) }

    func setWaitingProblem(_ url: String, _ problem: String?) throws { try database.waiting.setProblem(url, problem) }

    /// 一个项目存下了：手机发来的那个名字、它现在的名字，名单里都划掉
    func crossOffGitHub(_ links: [GitHubLink]) throws {
        try database.waiting.crossOff(source: .github, articles: links.map(\.key), addresses: [], at: now())
    }

    /// GitHub 说太快了，停到几点；没停着是 nil
    func gitHubRest() throws -> Date? { try database.setting(Self.gitHubRestKey).flatMap(CoreDatabase.date(from:)) }

    func setGitHubRest(_ until: Date?) throws { try database.setSetting(Self.gitHubRestKey, until.map(CoreDatabase.timestamp) ?? "") }
}
