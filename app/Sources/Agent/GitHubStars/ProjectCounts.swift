import Foundation

/// 墙上的星数每天悄悄换成现在的（GitHub这条线第 07 张）：点过星的跟着星标列表一起换（StarFollower 每天从头看一遍），
/// 自己存下、没点星的在这里一个个照编号问接口，隔一分半钟问一个：不登录每小时 60 次，留着给看星标用。次数用完就等到清零。
/// 问不到的（项目没了、连不上）照旧写原来的数，不提醒。
actor ProjectCounts {
    /// 歇多久（秒）；检查调短
    struct Pace: Sendable {
        /// 后台起来以后先等等，看星标那一遍先走
        var first = 600.0
        var every = 90.0
        /// 多久没问过才问：比一天长一点，点过星的先让星标那一遍换掉
        var stale = 93_600.0
        /// 都是新的了，过多久再看有没有要问的
        var idle = 3600.0
    }

    private let library: Library
    private let client: GitHubClient
    private let secrets: any AISecrets
    private let pace: Pace
    private var notBefore = ContinuousClock.now
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, client: GitHubClient, secrets: any AISecrets, pace: Pace = Pace()) {
        self.library = library
        self.client = client
        self.secrets = secrets
        self.pace = pace
    }

    func resume() async {
        notBefore = .now + .seconds(pace.first)
        await loop.wake()
    }

    func stop() async { await loop.stop() }

    private func step() async -> StepLoop.Next {
        let wait = notBefore - .now
        if wait > .zero { return .rest(wait / .seconds(1)) }
        do {
            guard let project = try await library.stalestProject(before: library.now().addingTimeInterval(-pace.stale)) else {
                notBefore = .now + .seconds(pace.idle)
                return .more
            }
            notBefore = .now + .seconds(pace.every)
            let count = try await client.starCount(of: project.sourceId, key: try secrets.key(for: StarFollower.account))
            guard !Task.isCancelled else { return .rest(nil) }
            try await library.setProjectStars(count, of: project.id)
        } catch GitHubClient.Trouble.tooFast(let wait) {
            notBefore = .now + .seconds(max(wait ?? pace.idle, pace.every))
        } catch is GitHubClient.Trouble {
            notBefore = .now + .seconds(pace.idle)
        } catch {
            AgentLog.write("GitHub 项目的星数没换成：\(error)")
            notBefore = .now + .seconds(pace.idle)
        }
        return .more
    }
}
