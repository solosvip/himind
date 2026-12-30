import Foundation
import Shared

/// 跟着用户的 GitHub 星标（GitHub这条线第 07 张，docs/adr/0023）：每五分钟看一眼点了哪些星，新的记下排上，交给 GitHubCollector 一个个去收。
/// - 头一回从头数一遍，数完等用户选剩下的收不收；之后翻到认得的那一个就停；每天从头看一遍，顺带把墙上的星数换成现在的。
/// - 先问接口，次数用完了换公开的星标网页；填了只读钥匙的只问接口。两边都不行就等着，过后从断的地方接着翻。
/// - 从头看完、名单上少了的，再去 GitHub 问一声项目还在不在：还在就是取消了星标，归档；项目自己没了的留着（第 14 张）。
/// - 一趟看完才一起记下：看到一半断了、后台退了，下回从头看，不会漏掉中间的。
/// - 隔多久是照真的过了多久算的，电脑睡着也算：醒来一看过了点，马上看一次。
actor StarFollower {
    /// 歇多久（秒）；检查调短
    struct Pace: Sendable {
        /// 看一眼问一次接口：不带钥匙每小时只有 60 次，和 ProjectCounts 问星数的合用，再调短先算算够不够
        var every = 300.0
        /// 多久从头看一遍
        var daily = 86_400.0
        /// 翻下一页以前
        var gap = 3.0
        /// 一趟最多去问几个少了的，剩下的明天再问：不带钥匙一小时只能问六十次
        var asks = 30
        /// GitHub 没说过多久再来时
        var tooFast = [300.0, 900, 1800]
        var offline = [60.0, 120, 300, 600]
        var counts = ProjectCounts.Pace()
    }

    private struct Walk {
        var door: GitHubClient.Door
        var seen: [GitHubClient.Star] = []
        let full: Bool
    }

    private struct Rest {
        let trouble: GitHubStarsAPI.Trouble
        let until: Date
        let wake: ContinuousClock.Instant
        /// 用户点「现在看一次」能不能提前：GitHub 说了等到几点的不行
        let patient: Bool
    }

    static let account = "key"

    private let library: Library
    private let client: GitHubClient
    private let collector: GitHubCollector
    private let secrets: any AISecrets
    private let pace: Pace
    private var walk: Walk?
    private var rest: Rest?
    private var nextLook = ContinuousClock.now
    /// 用户点了「现在看一次」：从头看，取消了的星标也认得出
    private var wantsAll = false
    private var notBefore = ContinuousClock.now
    /// 接口的次数用完了，到这时候以前直接看网页
    private var apiBack: ContinuousClock.Instant?
    private var stumbles = 0
    /// 没点星、自己存下的那些项目的星数
    private let counts: ProjectCounts
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, client: GitHubClient, collector: GitHubCollector, secrets: any AISecrets, pace: Pace = Pace()) {
        self.library = library
        self.client = client
        self.collector = collector
        self.secrets = secrets
        self.pace = pace
        counts = ProjectCounts(library: library, client: client, secrets: secrets, pace: pace.counts)
    }

    func resume() async {
        await loop.wake()
        await counts.resume()
    }

    func stop() async {
        await loop.stop()
        await counts.stop()
    }

    func status() async throws -> GitHubStarsAPI.Status {
        guard let follow = try await library.starFollow() else { return .init() }
        let counts = try await library.starCounts()
        let paused = follow.collects && counts.left > 0 ? await collector.pause() : nil
        let looking = follow.on && follow.stage != .choosing && rest == nil && (walk != nil || nextLook <= .now)
        return .init(stage: .init(rawValue: follow.stage.rawValue) ?? .following, on: follow.on, user: follow.user,
                     hasKey: (try? secrets.hasKey(for: Self.account)) ?? false,
                     counted: follow.stage == .counting ? walk?.seen.count ?? 0 : nil, total: follow.total, kept: follow.kept,
                     left: counts.left, skipped: counts.skipped, got: counts.got, looking: looking,
                     lookedAt: follow.lookedAt, trouble: follow.on ? rest?.trouble : nil, until: follow.on ? rest?.until : nil,
                     paused: paused?.why, pausedUntil: paused?.until)
    }

    /// 填用户名、换一个：先去看一眼，没有这个人、连不上的当场说，不记下。看不到星标的（主页私密）照样记下，用户好填钥匙
    func follow(_ typed: String) async throws -> GitHubStarsAPI.Status {
        guard let user = Self.name(typed) else { throw Rejection.badRequest("用户名格式不正确：只包含字母、数字和连字符，也可以粘贴 GitHub 主页地址") }
        do { _ = try await client.stars(of: user, .api(1)) } catch {
            switch error {
            case .noUser: throw Rejection.badRequest("GitHub 上没有「\(user)」这个用户，请核对后重试")
            case .other(.offline): throw Rejection(status: 502, message: "无法连接 GitHub，请检查网络后重试")
            default: break  // 次数用完、看不到星标：记下，后面照着说原因
            }
        }
        let same = try await library.starFollow()?.user.lowercased() == user.lowercased()
        if !same { try? secrets.removeKey(for: Self.account) }  // 钥匙是上一个人的
        try await library.startStars(StarFollow(user: user))
        return try await again()
    }

    func turn(_ on: Bool) async throws -> GitHubStarsAPI.Status {
        guard var follow = try await library.starFollow() else { return .init() }
        follow.on = on
        try await library.setStarFollow(follow)
        await collector.wake()
        return on ? try await again() : try await status()
    }

    func choose(all: Bool) async throws -> GitHubStarsAPI.Status {
        try await library.chooseStars(all: all)
        await collector.wake()
        return try await look(all: false)
    }

    /// 现在看一次；GitHub 说了等到几点的，点了也等到那时候
    func look(all: Bool = true) async throws -> GitHubStarsAPI.Status {
        if rest?.patient == true { return try await status() }
        rest = nil
        if all, walk == nil { wantsAll = true }
        nextLook = .now
        await loop.wake()
        return try await status()
    }

    func setKey(_ typed: String) async throws -> GitHubStarsAPI.Status {
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let follow = try await library.starFollow() else { throw Rejection.badRequest("请先填写用户名") }
        guard !key.isEmpty else {
            try secrets.removeKey(for: Self.account)
            return try await again()
        }
        guard key.wholeMatch(of: /[A-Za-z0-9_]{20,255}/) != nil else { throw Rejection.badRequest("密钥格式不正确，请完整粘贴 GitHub 提供的密钥") }
        do {
            let owner = try await client.owner(of: key)
            guard owner.lowercased() == follow.user.lowercased() else { throw Rejection.badRequest("该密钥属于 \(owner)，不是 \(follow.user)") }
            _ = try await client.stars(of: follow.user, .api(1), key: key)
        } catch let trouble as GitHubClient.StarTrouble {
            switch trouble {
            case .badKey: throw Rejection.badRequest("密钥无效、已过期，或缺少「Starring」只读权限")
            case .other(.offline): throw Rejection(status: 502, message: "无法连接 GitHub，请检查网络后重试")
            default: throw Rejection(status: 502, message: "GitHub 暂时无法核对密钥，请稍后重试")
            }
        }
        try secrets.setKey(key, for: Self.account)
        return try await again()
    }

    /// 不跟了：忘掉用户名、删掉钥匙，收进来的都留着
    func forget() async throws -> GitHubStarsAPI.Status {
        try secrets.removeKey(for: Self.account)
        try await library.startStars(nil)
        await collector.wake()
        return try await again()
    }

    /// 换了人、换了钥匙、重新打开：手上看到一半的不要了，从头看
    private func again() async throws -> GitHubStarsAPI.Status {
        (walk, rest, apiBack, stumbles) = (nil, nil, nil, 0)
        nextLook = .now
        await loop.wake()
        return try await status()
    }

    private func step() async -> StepLoop.Next {
        // 等用户选的时候不用看：选完马上看一次
        guard let follow = try? await library.starFollow(), follow.on, follow.stage != .choosing else {
            walk = nil
            return .rest(nil)
        }
        let due = [rest?.wake, notBefore, walk == nil ? nextLook : nil].compactMap { $0 }.max()! - .now
        if due > .zero { return .rest(due / .seconds(1)) }
        let full = wantsAll || follow.stage == .counting || follow.fullAt.map { library.now().timeIntervalSince($0) >= pace.daily } ?? true
        let going = walk ?? Walk(door: .api(1), full: full)
        (walk, wantsAll) = (going, false)
        do {
            let page = try await page(follow.user, going.door)
            // 等的时候换了人、关了、不跟了：这一页不要了
            guard !Task.isCancelled, let now = try await library.starFollow(), now.on, now.user == follow.user, now.stage == follow.stage else { return .more }
            (rest, stumbles) = (nil, 0)
            try await take(page, of: going, user: follow.user)
        } catch let trouble as GitHubClient.StarTrouble {
            guard !Task.isCancelled else { return .rest(nil) }
            hold(trouble)
        } catch {
            AgentLog.write("GitHub 星标没记下：\(error)")
            walk = nil
            nextLook = .now + .seconds(pace.every)
        }
        return .more
    }

    /// 翻过一页：没到头接着翻，到头了（或者翻到认得的了）一起记下
    private func take(_ page: GitHubClient.StarPage, of walk: Walk, user: String) async throws {
        var walk = walk
        let have = Set(walk.seen.map(\.link.key))
        walk.seen += page.stars.filter { !have.contains($0.link.key) }
        let reached = if !walk.full, let last = page.stars.last { try await library.knowsStar(last) } else { false }
        if let next = page.next, !page.stars.isEmpty, !reached {
            walk.door = next
            self.walk = walk
            notBefore = .now + .seconds(pace.gap)
            return
        }
        let gone = walk.full ? try await unstarred(walk.seen, of: user) : []
        // 问的时候换了人、关了：这一趟不要了
        guard let now = try await library.starFollow(), now.on, now.user == user else { return self.walk = nil }
        try await library.recordStars(walk.seen, full: walk.full, gone: gone)
        self.walk = nil
        nextLook = .now + .seconds(pace.every)
        await collector.wake()
    }

    /// 名单上少了的里，项目还在的：取消了星标。项目自己没了、转成私密的，用户没取消过，照旧留在墙上；问不成的明天再问
    private func unstarred(_ seen: [GitHubClient.Star], of user: String) async throws -> [StarRecords.Missing] {
        let key = try secrets.key(for: Self.account)
        var gone: [StarRecords.Missing] = []
        for one in try await library.missingStars(seen, of: user).prefix(pace.asks) {
            do throws(GitHubClient.Trouble) { if try await client.starCount(of: one.id, key: key) != nil { gone.append(one) } } catch { break }
        }
        return gone
    }

    /// 先问接口；次数用完了、接口出错了，不带钥匙的换网页从头看（接口断在半路也从头：网页的页和它对不上）
    private func page(_ user: String, _ door: GitHubClient.Door) async throws -> GitHubClient.StarPage {
        let key = try secrets.key(for: Self.account)
        guard case .api(let number) = door else { return try await client.stars(of: user, door) }
        if key == nil, number == 1, let apiBack, apiBack > .now { return try await client.stars(of: user, .web(nil)) }
        do throws(GitHubClient.StarTrouble) { return try await client.stars(of: user, door, key: key) } catch {
            guard key == nil, case .other(let trouble) = error, trouble != .offline else { throw error }
            if case .tooFast(let wait) = trouble { apiBack = .now + .seconds(wait ?? pace.every) }
            do throws(GitHubClient.StarTrouble) { return try await client.stars(of: user, .web(nil)) } catch let second {
                // 网页也不行：照接口说的等；网页上看出来是没有这个人、不让看的照网页说
                switch second {
                case .noUser, .hidden: throw second
                default: throw error
                }
            }
        }
    }

    private func hold(_ trouble: GitHubClient.StarTrouble) {
        defer { stumbles += 1 }
        func rest(_ kind: GitHubStarsAPI.Trouble, _ seconds: Double, patient: Bool = false) {
            self.rest = Rest(trouble: kind, until: library.now().addingTimeInterval(seconds), wake: .now + .seconds(seconds), patient: patient)
        }
        func next(_ waits: [Double]) -> Double { waits[min(stumbles, waits.count - 1)] }
        switch trouble {
        case .noUser: rest(.noUser, pace.every)
        case .hidden: rest(.hidden, pace.every)
        case .badKey: rest(.badKey, pace.every)
        case .other(.tooFast(let wait)): rest(.tooFast, max(wait ?? next(pace.tooFast), pace.gap), patient: true)
        case .other(.offline): rest(.offline, next(pace.offline))
        case .other: rest(.down, pace.every)
        }
        // 太快了、断网的，翻到一半的留着，过后接着翻；别的从头来：网页读不懂了的，到时候接口可能又能问了
        if ![.tooFast, .offline].contains(self.rest?.trouble) { walk = nil }
    }

    /// 「@名字」「github.com/名字」「名字」都认
    private static func name(_ typed: String) -> String? {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if let address = text.firstMatch(of: /^(?:https?:\/\/)?(?:www\.)?github\.com\/([^\/?#]+)/.ignoresCase()) { text = String(address.output.1) }
        if text.hasPrefix("@") { text.removeFirst() }
        return text.wholeMatch(of: /[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})/) != nil ? text : nil
    }
}
