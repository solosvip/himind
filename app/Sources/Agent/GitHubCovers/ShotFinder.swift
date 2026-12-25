import Foundation

/// 给没有封面的 GitHub 项目找一张（GitHub这条线第 18 张）：项目自己没传、说明书里也没有的，去仓库里找第一张截图，不花钱、不问模型。
/// 一个个来：不登录的接口每小时 60 次，留着给看星标用，隔几分钟才问一个；填了钥匙的隔几秒。次数用完等到清零，连不上过一会儿再来。
actor ShotFinder {
    /// 歇多久（秒）；检查调短
    struct Pace: Sendable {
        /// 后台起来以后先等等，看星标那一遍先走
        var first = 120.0
        var every = 180.0
        var withKey = 5.0
        /// 连不上、GitHub 自己出错
        var trouble = 600.0
        /// 找过没找到的，过多久再找
        var stale = 30 * 86_400.0
        /// 都找过了，过多久再看
        var idle = 6 * 3600.0
    }

    /// 排在前面的几张都用不了，就算没有
    private static let tries = 3

    private let library: Library
    private let client: GitHubClient
    private let fetcher: MediaFetcher
    private let secrets: any AISecrets
    private let pace: Pace
    private var notBefore = ContinuousClock.now
    /// 图一直下不来的，这次开着不再找它，别挡着后面的
    private var skipped: Set<Int64> = []
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, client: GitHubClient, fetcher: MediaFetcher, secrets: any AISecrets, pace: Pace) {
        self.library = library
        self.client = client
        self.fetcher = fetcher
        self.secrets = secrets
        self.pace = pace
    }

    func resume() async {
        notBefore = .now + .seconds(pace.first)
        await loop.wake()
    }

    /// 刚存下了项目
    func wake() async { await loop.wake() }
    func stop() async { await loop.stop() }
    /// 眼下能做的都做完（检查用）
    func idle() async { await loop.idle() }

    private func step() async -> StepLoop.Next {
        let wait = notBefore - .now
        if wait > .zero { return .rest(wait / .seconds(1)) }
        do {
            let before = await library.now().addingTimeInterval(-pace.stale)
            guard let next = try await library.nextShotless(before: before, skipping: skipped) else { return .rest(pace.idle) }
            let key = try secrets.key(for: StarFollower.account)
            rest(key == nil ? pace.every : pace.withKey)
            let addresses = try await client.pictures(of: next.sourceId, next.link, key: key).prefix(Self.tries)
            if await wear(next, from: addresses) || Task.isCancelled { return .more }
            if !skipped.contains(next.item) { try await library.noShot(next.item) }
        } catch GitHubClient.Trouble.tooFast(let wait) {
            rest(max(wait ?? pace.idle, pace.every))
        } catch is GitHubClient.Trouble {
            rest(pace.trouble)
        } catch {
            AgentLog.write("给 GitHub 项目找封面出错，过一会儿再看：\(error)")
            rest(pace.trouble)
        }
        return .more
    }

    private func rest(_ seconds: Double) { notBefore = .now + .seconds(seconds) }

    /// 一张张试，换上第一张能用的；都用不了回 false
    private func wear(_ project: Library.Shotless, from addresses: ArraySlice<String>) async -> Bool {
        for address in addresses {
            do {
                let quality = try await library.imageQuality()
                let picture = try await fetcher.encoded(try await fetcher.picture(client.reach(address), item: nil), quality: quality)
                guard !Task.isCancelled else { return false }
                try await library.wearShot(address, item: project.item, picture: picture, quality: quality)
                return true
            } catch {
                AgentLog.write("GitHub 项目 \(project.link.fullName) 的 \(address) 不能当封面：\(error)")
                if (error as? MediaFetcher.Failure)?.kind == .retryLater { skipped.insert(project.item) }
            }
        }
        return false
    }
}
