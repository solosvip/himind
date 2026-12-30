import Foundation
import Shared
import Testing
@testable import Agent

/// 跟着 GitHub 星标收新的（GitHub这条线第 07 张）：接口、星标网页、项目主页都是本机的假 GitHub（FakeGitHubSite、FakeGitHubStars），不连真的。
@Suite struct GitHubStarsTests {
    typealias API = GitHubStarsAPI
    typealias Star = FakeGitHubStars.Star
    static let me = "made-up-reader"
    static let key = "made_up_read_only_key_0001"

    /// 点过的星：lamp-1 最近点的，往后越早
    static func star(_ n: Int, ago: Double? = nil, count: Int = 1234) -> Star {
        Star(owner: "made-up-author", name: "lamp-\(n)", id: 5000 + n, ago: ago ?? Double(n) * 3600, count: count)
    }

    /// 假 GitHub 上放好这几个项目，me 都点过星
    static func site(_ numbers: ClosedRange<Int>) throws -> FakeGitHubSite {
        let site = try FakeGitHubSite.start()
        for n in numbers { site.put("made-up-author", "lamp-\(n)", id: 5000 + n) }
        site.stars.set(me, numbers.map { star($0) })
        return site
    }

    static func start(_ site: FakeGitHubSite, library: URL? = nil, clock: TestClock? = nil, secrets: MemorySecrets = MemorySecrets(),
                      pace: StarFollower.Pace = .init(gap: 0, tooFast: [1], offline: [0.2])) async throws -> TestAgent {
        try await TestAgent.start(library: library, clock: clock, gitHub: site.endpoints, starPace: pace, starSecrets: secrets)
    }

    static func status(_ reply: TestAgent.Reply) throws -> API.Status { try WindowAPI.decoder.decode(API.Status.self, from: reply.data) }
    static func now(_ agent: TestAgent) async throws -> API.Status { try status(try await agent.get(API.stars)) }

    @discardableResult
    static func tell(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue] = [:]) async throws -> TestAgent.Reply {
        try await agent.post(path, .object(body), origin: nil)
    }

    /// 等到这样；不行时说清楚停在什么样子。拿等到的那一份来判，不另读一遍：隔 0.2 秒就看一回的，再读又在看了
    static func until(_ agent: TestAgent, _ good: (API.Status) throws -> Bool) async throws {
        var last = API.Status()
        try await PhoneInboxTests.waitUntil {
            last = try await now(agent)
            return try good(last)
        }
        #expect(try good(last), "\(last)")
    }

    /// 填好用户名、数完、选好
    static func follow(_ agent: TestAgent, _ user: String = me, all: Bool) async throws {
        #expect(try await tell(agent, API.user, ["user": .string(user)]).status == 200)
        try await until(agent) { $0.stage == .choosing }
        try await tell(agent, API.start, ["all": .bool(all)])
        try await until(agent) { $0.stage == .following && $0.left == 0 && !$0.looking }
    }

    static func names(_ agent: TestAgent) throws -> [String] {
        try agent.rows("SELECT lead FROM items WHERE trashed_at IS NULL ORDER BY saved_at DESC").compactMap { $0[0].text }
    }

    @Test("星标网页：项目、星数、下一页的记号读得出来；一个都没点过是空的，没有星标那一块是读不出来")
    func page() async throws {
        let site = try Self.site(1...31)
        defer { site.stop() }
        let client = GitHubClient(network: Downloads.offlineNetwork, endpoints: site.endpoints)
        let first = try await client.stars(of: Self.me, .web(nil))
        #expect(first.stars.count == 30 && first.stars.first == .init(link: GitHubLink(owner: "made-up-author", name: "lamp-1")!, count: 1234))
        #expect(first.next == .web("30"))
        let last = try await client.stars(of: Self.me, .web("30"))
        #expect(last.stars.map(\.link.name) == ["lamp-31"] && last.next == nil, "「上一页」不能当成下一页：\(last)")
        #expect(GitHubStarsPage("<turbo-frame id=\"user-starred-repos\"><h2>Stars</h2></turbo-frame>")?.stars == [])
        #expect(GitHubStarsPage("<main>没有那一块</main>") == nil)
    }

    @Test("填一次用户名：先数出点过几个、已经有几个，选了才收；收下的保存时间是点星的时间，先后和 GitHub 上一样")
    func first() async throws {
        let site = try Self.site(1...4)
        let agent = try await Self.start(site)
        defer { agent.stop(); site.stop() }
        #expect(try await Self.now(agent) == API.Status())
        _ = try await agent.post("/v1/collect", FakeGitHub.collect(id: "5003", raw: FakeGitHub.project(name: "lamp-3", id: "5003")))
        // 主页地址也认
        #expect(try await Self.tell(agent, API.user, ["user": .string(" https://github.com/\(Self.me)?tab=stars ")]).status == 200)
        try await Self.until(agent) { $0.stage == .choosing }
        let counted = try await Self.now(agent)
        #expect(counted.user == Self.me && counted.on && !counted.looking && counted.lookedAt == TestAgent.now)
        #expect(counted.total == 4 && counted.kept == 1 && counted.left == 3, "\(counted)")
        try await Task.sleep(for: .milliseconds(300))
        #expect(site.asked.isEmpty, "还没选，一个都不去收：\(site.asked)")

        try await Self.tell(agent, API.start, ["all": .bool(true)])
        try await Self.until(agent) { $0.left == 0 && $0.got == 3 }
        #expect(try Self.names(agent) == ["lamp-3", "lamp-1", "lamp-2", "lamp-4"], "lamp-3 是刚才自己存的")
        let saved = try agent.rows("SELECT saved_at, published_at FROM items WHERE source_id = '5002'")
        #expect(saved == [[.text(CoreDatabase.timestamp(TestAgent.now - 7200)), .text(CoreDatabase.timestamp(TestAgent.now - 7200))]])
        #expect(!site.asked.contains { $0.contains("lamp-3") }, "已经有的不去取")
    }

    @Test("只收以后点的：以前的不收，新点了两个墙上多两个；himind 里删掉的、GitHub 上取消的都不来回变；重新点一次星才再收")
    func later() async throws {
        let site = try Self.site(1...3), clock = TestClock()
        for n in [11, 12] { site.put("made-up-author", "lamp-\(n)", id: 5000 + n) }
        let agent = try await Self.start(site, clock: clock)
        defer { agent.stop(); site.stop() }
        try await Self.follow(agent, all: false)
        #expect(try agent.items().isEmpty && site.asked.isEmpty)
        #expect(try await Self.now(agent).skipped == 3)

        func look() async throws {
            try await Self.tell(agent, API.look)
            try await Self.until(agent) { !$0.looking && $0.left == 0 }
        }
        site.stars.add(Self.me, Self.star(11, ago: -60))
        site.stars.add(Self.me, Self.star(12, ago: -120))
        try await look()
        #expect(try Self.names(agent) == ["lamp-12", "lamp-11"])
        #expect(try await Self.now(agent).got == 2)

        // 一个放进废纸篓，一个彻底删掉；GitHub 上取消一个
        let ids = try agent.rows("SELECT id FROM items ORDER BY source_id").compactMap { $0[0].integer }
        try await Self.tell(agent, TrashAPI.trash, ["ids": .array(ids.map(JSONValue.int)), "trashed": .bool(true)])
        try await Self.tell(agent, TrashAPI.purge, ["ids": .array([.int(ids[1])])])
        site.stars.remove(Self.me, "lamp-3")
        clock.advance(days: 1.1)  // 这一趟从头看
        try await look()
        #expect(try Self.names(agent).isEmpty, "删掉的不自己回来")
        #expect(try await Self.now(agent).total == 4)

        // 取消以后又点了一次：再收一回，废纸篓里的放回来
        for n in [11, 12] {
            site.stars.remove(Self.me, "lamp-\(n)")
            site.stars.add(Self.me, Self.star(n, ago: -Double(n) * 3600))
        }
        try await look()
        #expect(try Self.names(agent).sorted() == ["lamp-11", "lamp-12"])

        // 又想要以前的：把当时没收的收进来（取消了星的也在里面，himind 不跟着删）
        try await Self.tell(agent, API.start, ["all": .bool(true)])
        try await Self.until(agent) { $0.left == 0 && $0.skipped == 0 }
        #expect(try Self.names(agent).count == 5)
    }

    @Test("接口的次数用完了：换公开的星标网页看，照样一个不漏，没有点星时间的按看见的先后排；两边都不行就等着，过后自己补上")
    func usedUp() async throws {
        let site = try Self.site(1...45)
        site.stars.usedUp = 3600
        let first = try await Self.start(site)
        defer { site.stop() }
        try await Self.follow(first, all: true)
        #expect(try Self.names(first) == (1...45).map { "lamp-\($0)" })
        #expect(site.stars.asked.filter { $0 == "网页 30" }.count == 1 && !site.stars.asked.contains("接口 1"))

        // 网页也读不出来：说到几点再看；接口缓过来了自己补上
        first.stop(keepLibrary: true)
        site.stars.pageBroken = true
        site.stars.usedUp = 2
        for n in 46...48 {
            site.put("made-up-author", "lamp-\(n)", id: 5000 + n)
            site.stars.add(Self.me, Self.star(n, ago: -Double(n)))
        }
        let agent = try await Self.start(site, library: first.library)
        defer { agent.stop() }
        try await Self.until(agent) { $0.trouble == .tooFast && !$0.looking }
        let waiting = try await Self.now(agent)
        #expect(waiting.until.map { $0 > TestAgent.now && $0 <= TestAgent.now + 3 } == true, "\(waiting)")
        #expect(try await Self.status(try await Self.tell(agent, API.look)).trouble == .tooFast, "GitHub 说了等到几点的，点了也等")
        site.stars.usedUp = nil
        try await Self.until(agent) { $0.trouble == nil && $0.left == 0 && $0.total == 48 }
        #expect(try Self.names(agent).count == 48)
    }

    @Test("五分钟看一眼星标（用户 2026-12-30 定）；连着问星数的一起算，一小时不超过不登录能问的 60 次（防：调快了把次数用光）")
    func pace() {
        let pace = StarFollower.Pace()
        #expect(pace.every == 300)
        #expect(3600 / pace.every + 3600 / pace.counts.every <= 60)
    }

    @Test("开着就自己隔一会儿看一次；后台重开（开机、装新版）先看一次；电脑睡着、断网那会儿点的，过后都收进来")
    func byItself() async throws {
        let site = try Self.site(1...2)
        for n in 10...115 { site.put("made-up-author", "lamp-\(n)", id: 5000 + n) }
        let first = try await Self.start(site, pace: .init(every: 0.4, gap: 0, tooFast: [1], offline: [0.2]))
        defer { site.stop() }
        try await Self.follow(first, all: false)
        site.stars.add(Self.me, Self.star(10, ago: -10))
        try await Self.until(first) { $0.got == 1 }

        site.offline = true
        try await Self.until(first) { $0.trouble == .offline }
        // 点了一百零五个，接口一页一百个：翻到认得的那一个为止
        for n in 11...115 { site.stars.add(Self.me, Self.star(n, ago: -Double(n))) }
        first.stop(keepLibrary: true)
        site.offline = false
        let agent = try await Self.start(site, library: first.library)
        defer { agent.stop() }
        try await Self.until(agent) { $0.got == 106 }
        #expect(try Self.names(agent).count == 106)
    }

    @Test("关掉开关：一次都不再问，排着的也不收了；再打开接着来")
    func off() async throws {
        let site = try Self.site(1...3)
        let agent = try await Self.start(site, pace: .init(every: 0.2, gap: 0, tooFast: [1], offline: [0.2],
                                                           counts: .init(first: 0, every: 0.1, stale: -60, idle: 0.1)))
        defer { agent.stop(); site.stop() }
        _ = try await agent.post("/v1/collect", FakeGitHub.collect(id: "7007", raw: FakeGitHub.project(name: "own-lamp", id: "7007")))
        try await Self.follow(agent, all: false)
        try await PhoneInboxTests.waitUntil { site.stars.asked.contains("星数 7007") }
        let off = try Self.status(try await agent.send("PUT", API.stars, body: Data(#"{"on":false}"#.utf8), origin: nil))
        #expect(!off.on && !off.looking && off.trouble == nil)
        try await Task.sleep(for: .milliseconds(300))  // 正好在路上的那一下
        site.put("made-up-author", "lamp-9", id: 5009)
        site.stars.add(Self.me, Self.star(9, ago: -5))
        let asked = site.stars.asked.count
        try await Self.tell(agent, API.start, ["all": .bool(true)])
        try await Self.tell(agent, API.look)
        try await Task.sleep(for: .seconds(1))
        #expect(site.stars.asked.count == asked && site.asked.isEmpty, "\(site.stars.asked) \(site.asked)")
        #expect(try agent.items().count == 1, "只有自己存的那个")
        _ = try await agent.send("PUT", API.stars, body: Data(#"{"on":true}"#.utf8), origin: nil)
        try await Self.until(agent) { $0.got == 4 && $0.left == 0 }
    }

    @Test("用户名不对、主页私密、钥匙过期各说各的；填了钥匙私密的也看得到；钥匙只在钥匙串，回话、资料库里都没有")
    func troubles() async throws {
        let site = try Self.site(1...2), secrets = MemorySecrets()
        site.stars.key(Self.key, of: Self.me)
        site.stars.key("made_up_key_of_somebody_else", of: "somebody-else")
        let agent = try await Self.start(site, secrets: secrets)
        defer { agent.stop(); site.stop() }
        let nobody = try await Self.tell(agent, API.user, ["user": .string("no-such-reader")])
        #expect(nobody.status == 400 && nobody.body["error"].string == "GitHub 上没有「no-such-reader」这个用户，请核对后重试")
        #expect(try await Self.tell(agent, API.user, ["user": .string("名字 不对")]).status == 400)
        #expect(try await Self.now(agent).stage == .off, "没有这个人的不记下")
        #expect(try await Self.tell(agent, API.key, ["key": .string(Self.key)]).status == 400, "先填用户名")

        site.stars.close(Self.me)
        #expect(try await Self.tell(agent, API.user, ["user": .string(Self.me)]).status == 200)
        try await Self.until(agent) { $0.trouble == .hidden && $0.stage == .counting }

        #expect(try await Self.tell(agent, API.key, ["key": .string("made_up_key_of_somebody_else")]).body["error"].string
            == "该密钥属于 somebody-else，不是 \(Self.me)")
        #expect(try await Self.tell(agent, API.key, ["key": .string("made_up_key_that_never_was")]).body["error"].string
            == "密钥无效、已过期，或缺少「Starring」只读权限")
        #expect(secrets.all.isEmpty)
        let set = try await Self.tell(agent, API.key, ["key": .string(" \(Self.key)\n")])
        #expect(set.status == 200 && set.body["has_key"] == .bool(true) && !String(decoding: set.data, as: UTF8.self).contains(Self.key))
        #expect(secrets.all == [StarFollower.account: Self.key])
        try await Self.until(agent) { $0.stage == .choosing && $0.trouble == nil && $0.total == 2 }
        #expect(try agent.rows("SELECT value FROM settings").allSatisfy { $0[0].text?.contains(Self.key) != true })

        try await Self.tell(agent, API.start, ["all": .bool(false)])
        site.stars.key(Self.key, of: nil)
        try await Self.until(agent) { !$0.looking }
        try await Self.tell(agent, API.look)
        try await Self.until(agent) { $0.trouble == .badKey }

        // 不跟了：用户名、钥匙都忘掉
        let gone = try Self.status(try await Self.tell(agent, API.remove))
        #expect(gone == API.Status() && secrets.all.isEmpty)
        #expect(try await agent.get(API.stars, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await Self.tell(agent, API.start, ["all": .string("是")]).status == 400)
    }

    @Test("接口答一个都没有、网页上又没有星标那一块：说看不到，不说「点过 0 个」；真没点过的说 0 个，以后点的照收")
    func nothing() async throws {
        let site = try Self.site(1...1)
        site.stars.set("quiet-reader", [])
        let agent = try await Self.start(site)
        defer { agent.stop(); site.stop() }
        site.stars.pageBroken = true
        try await Self.tell(agent, API.user, ["user": .string("quiet-reader")])
        try await Self.until(agent) { $0.trouble == .hidden }
        site.stars.pageBroken = false
        try await Self.tell(agent, API.look)
        try await Self.until(agent) { $0.stage == .following && $0.total == 0 && $0.kept == 0 && !$0.looking }
        site.stars.set("quiet-reader", [Self.star(1)])
        try await Self.tell(agent, API.look)
        try await Self.until(agent) { $0.got == 1 }
    }

    @Test("有一个没收成：写着原因列在收件箱里，不耽误别的；重试收到了就移走，保存时间还是点星的时间；移出去的不再列，撤销放回来")
    func failing() async throws {
        let site = try Self.site(1...3)
        site.remove("/made-up-author/lamp-2")
        site.remove("/made-up-author/lamp-3")
        let agent = try await Self.start(site)
        defer { agent.stop(); site.stop() }
        try await Self.follow(agent, all: true)
        #expect(try Self.names(agent) == ["lamp-1"])
        let left = try await GitHubInboxTests.waiting(agent)
        #expect(Set(left.map(\.url)) == ["https://github.com/made-up-author/lamp-2", "https://github.com/made-up-author/lamp-3"])
        #expect(left.allSatisfy { $0.via == .stars && $0.source == "github" && $0.fetch == .init(state: .failed, why: "项目不存在，或已设为私密", canRetry: true) })

        site.put("made-up-author", "lamp-2", id: 5002)
        try await Self.tell(agent, PhoneAPI.retryWaiting, ["url": .string("https://github.com/made-up-author/lamp-2")])
        try await PhoneInboxTests.waitUntil { try Self.names(agent) == ["lamp-1", "lamp-2"] }
        try await PhoneInboxTests.waitUntil { try await GitHubInboxTests.waiting(agent).count == 1 }

        let third: [String: JSONValue] = ["url": .string("https://github.com/made-up-author/lamp-3")]
        #expect(try await Self.tell(agent, PhoneAPI.removeWaiting, third).body["links"].array?.isEmpty == true)
        #expect(try await Self.tell(agent, PhoneAPI.restoreWaiting, third).body["links"].array?.first?["fetch"]["state"].string == "failed")
        // 自己在 Chrome 里存下了：不再列着
        _ = try await agent.post("/v1/collect", FakeGitHub.collect(id: "5003", raw: FakeGitHub.project(name: "lamp-3", id: "5003")))
        try await PhoneInboxTests.waitUntil { try await GitHubInboxTests.waiting(agent).isEmpty }
    }

    @Test("换成另一个人的用户名：两个人都点过的不算重新点了星，himind 里删掉的不回来，选了只收以后点的一个都不收")
    func another() async throws {
        let site = try Self.site(1...3), agent = try await Self.start(site)
        defer { agent.stop(); site.stop() }
        try await Self.follow(agent, all: true)
        let ids = try agent.rows("SELECT id FROM items ORDER BY source_id").compactMap { $0[0].integer }
        try await Self.tell(agent, TrashAPI.trash, ["ids": .array([.int(ids[0])]), "trashed": .bool(true)])

        // 另一个人点得更晚；lamp-4 只有这个人点过
        site.put("made-up-author", "lamp-4", id: 5004)
        site.stars.set("made-up-friend", (1...4).map { Self.star($0, ago: Double($0) * 60) })
        try await Self.follow(agent, "made-up-friend", all: false)
        let status = try await Self.now(agent)
        #expect(status.user == "made-up-friend" && status.total == 4 && status.kept == 2 && status.skipped == 1, "\(status)")
        #expect(try Self.names(agent) == ["lamp-2", "lamp-3"])
    }

    @Test("改了名、转让了的认得是同一个：himind 里彻底删掉的，换了名字也不回来，从网页上看见的也一样")
    func renamed() async throws {
        let site = try Self.site(1...2), clock = TestClock()
        let agent = try await Self.start(site, clock: clock)
        defer { agent.stop(); site.stop() }
        try await Self.follow(agent, all: true)
        let ids = try agent.rows("SELECT id FROM items").compactMap { $0[0].integer }.map(JSONValue.int)
        try await Self.tell(agent, TrashAPI.trash, ["ids": .array(ids), "trashed": .bool(true)])
        try await Self.tell(agent, TrashAPI.purge, ["ids": .array(ids)])

        site.put("new-author", "bright-lamp", id: 5001)
        site.put("new-author", "warm-lamp", id: 5002)
        site.stars.set(Self.me, [Star(owner: "new-author", name: "bright-lamp", id: 5001, ago: 3600), Self.star(2)])
        try await Self.tell(agent, API.look)
        try await Self.until(agent) { !$0.looking && $0.left == 0 }
        #expect(site.asked.filter { $0.contains("new-author") }.isEmpty, "编号认得，不用去取：\(site.asked)")

        site.stars.set(Self.me, [Star(owner: "new-author", name: "bright-lamp", id: 5001, ago: 3600),
                                  Star(owner: "new-author", name: "warm-lamp", id: 5002, ago: 7200)])
        site.stars.usedUp = 3600
        clock.advance(days: 1.1)
        try await Self.tell(agent, API.look)
        try await Self.until(agent) { !$0.looking && $0.left == 0 }
        #expect(site.asked.contains("/new-author/warm-lamp"))
        #expect(try agent.items().isEmpty, "取回来一看编号是删过的那个")
    }

    @Test("墙上的星数每天换一遍：点过星的跟着星标列表，没点星的照编号问；照原始数据重写不会变回去，重新抓取照新抓的")
    func counts() async throws {
        let site = try Self.site(1...1), clock = TestClock()
        site.stars.set("somebody", [Star(owner: "made-up-author", name: "own-lamp", id: 7007, ago: 0, count: 88)])
        let agent = try await Self.start(site, clock: clock, pace: .init(gap: 0, tooFast: [1], offline: [0.2],
                                                                         counts: .init(first: 0, every: 0, idle: 0.1)))
        defer { agent.stop(); site.stop() }
        _ = try await agent.post("/v1/collect", FakeGitHub.collect(id: "7007", raw: FakeGitHub.project(name: "own-lamp", id: "7007")))
        try await Self.follow(agent, all: true)
        func likes(_ id: String) throws -> [SQLite.Value] {
            try agent.rows("SELECT COALESCE(likes_now, likes) FROM items JOIN item_previews ON item_id = id WHERE source_id = '\(id)'").first ?? []
        }
        #expect(try likes("5001") == [.integer(1234)] && likes("7007") == [.integer(1234)])
        #expect(!site.stars.asked.contains("星数 7007"), "刚存的今天不用问")

        site.stars.set(Self.me, [Self.star(1, count: 2345)])
        clock.advance(hours: 25)
        try await Self.tell(agent, API.look)
        try await PhoneInboxTests.waitUntil { try likes("5001") == [.integer(2345)] }
        clock.advance(hours: 2)
        try await PhoneInboxTests.waitUntil { try likes("7007") == [.integer(88)] }
        #expect(!site.stars.asked.contains("星数 5001"), "列表里有的不另外问：\(site.stars.asked)")
        let shown = try await agent.get("/v1/items?source=github&limit=5").body["items"].array?.compactMap { $0["stats"]["likes"].int }
        #expect(shown.map(Set.init) == [2345, 88])

        let item = try #require(try agent.rows("SELECT id FROM items WHERE source_id = '7007'").first?.first?.integer)
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = \(item)").first?.first?.text)
        try await agent.agent.library.rewriteForCheck(item, folder: folder)
        #expect(try likes("7007") == [.integer(88)])
        let fresh = FakeGitHub.project(name: "own-lamp", id: "7007", extra: ["stars": .int(99)])
        _ = try await agent.post("/v1/collect", FakeGitHub.collect("refresh", id: "7007", raw: fresh))
        #expect(try likes("7007") == [.integer(99)])
    }

    @Test("以前点过的那一大批不交给模型自动归类，以后新点的才交")
    func filing() async throws {
        let desk = try await AutoFilingTests.Desk.open()
        defer { desk.close() }
        func collect(_ n: Int, old: Bool) async throws {
            let raw = FakeGitHub.project(name: "lamp-\(n)", id: "\(5000 + n)")
            let link = try #require(GitHubLink(owner: "made-up-author", name: "lamp-\(n)"))
            let request = CollectRequest(kind: .project, rootId: "\(5000 + n)", rootURL: link.url, pageURL: link.url,
                                         capturedAt: "2026-11-10T01:00:00.000Z", raw: raw)
            let star = StarRecords.Waiting(link: link, at: TestAgent.now - 86_400, old: old, again: false)
            #expect(try await desk.agent.agent.library.collectStar(star, try Source.github.adapter.capture(request)) == .accepted)
            await desk.settled()
        }
        try await collect(1, old: true)
        #expect(desk.fake.asked.isEmpty)
        try await collect(2, old: false)
        #expect(!desk.fake.asked.isEmpty)
    }
}

private extension Library {
    /// 照存下的原始数据把这一条重写一遍（翻译、转文字以后也这样）
    func rewriteForCheck(_ item: Int64, folder: String) throws {
        let home = root.appending(path: folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: home) else { return }
        try rebuild(item: item, source: .github, raw: raw, saved: TestAgent.now, in: home, rule: DownloadRecords.Rule(download: []))
    }
}
