import Foundation
import Shared
import Testing
@testable import Agent

// 作者（第 1 段第 14 张工单，Shared 的 AuthorAPI）：从本地接口喂收件请求，像外框那样要全部作者、作者页、资料卡、置顶，再看核心库。
@Suite struct AuthorRoutesTests {
    typealias T = FakeTweets

    /// 一条推文换成这个账号（编号 account）发的，发布时间换成 published（X 的写法）
    private func tweet(_ id: String, account: String, handle: String, name: String, published: String = T.createdAt,
                       bio: JSONValue? = nil) -> JSONValue {
        var tweet = T.tweet(id, handle: handle, name: name)
            .setting(["legacy", "user_id_str"], .string(account))
            .setting(["core", "user_results", "result", "rest_id"], .string(account))
            .setting(["legacy", "created_at"], .string(published))
        if let bio { tweet = tweet.setting(["core", "user_results", "result", "legacy"], bio) }
        return tweet
    }

    private func save(_ agent: TestAgent, _ tweet: JSONValue) async throws {
        let id = try #require(tweet["rest_id"].string)
        let reply = try await agent.post("/v1/collect", T.collect(root: id, [tweet]))
        #expect(reply.status == 200)
    }

    private func post(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    private func leads(_ agent: TestAgent, _ query: String) async throws -> [String?] {
        try await agent.get("/v1/items?\(query)").body["items"].array?.map { $0["lead"].string } ?? []
    }

    @Test("同一个账号改过名：算一个作者，作者页里新旧推文在一起；名字、@名字写最近存的那条的，拼音首字母照新名字") func renamed() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        try await save(agent, tweet("100", account: "9001", handle: "old_amu", name: "阿木"))
        clock.advance(days: 1)
        try await save(agent, tweet("200", account: "7002", handle: "promptlab", name: "Prompt 研究所"))
        clock.advance(days: 1)
        try await save(agent, tweet("300", account: "9001", handle: "amu_tools", name: "工具箱阿木"))

        let authors = try await agent.get("\(AuthorAPI.authors)?source=x")
        #expect(authors.status == 200)
        let list = try #require(authors.body["authors"].array)
        #expect(list.count == 2)
        let amu = try #require(list.first { $0["id"].string == "9001" })
        #expect(amu["name"].string == "工具箱阿木")
        #expect(amu["handle"].string == "amu_tools")
        #expect(amu["count"].int == 2)
        #expect(amu["initials"].string == "gjxam")
        #expect(amu["letter"].string == "G")
        #expect(amu["pinned"] == .bool(false))
        let prompt = try #require(list.first { $0["id"].string == "7002" })
        // 最近一次存他：改名以后存的那一回（比 Prompt 研究所晚）
        #expect((amu["last_saved"].string ?? "") > (prompt["last_saved"].string ?? "~"))
        #expect(prompt["initials"].string == "pyjs")
        #expect(prompt["letter"].string == "P")

        // 作者页：只有他的，旧名字存的也在；每条带着作者编号（点名字去作者页）
        let page = try await agent.get("/v1/items?source=x&author=9001")
        #expect(page.body["items"].array?.map { $0["lead"].string } == ["虚构推文 300", "虚构推文 100"])
        #expect(page.body["items"].array?.map { $0["author_id"].string } == ["9001", "9001"])
        #expect(page.body["total"].int == 2)
        let counts = try await agent.get("/v1/items/counts?source=x&author=9001")
        #expect(counts.body["total"].int == 2)
    }

    @Test("作者页按发布时间排（不按保存时间）：一段一段取、以一条为中心、数第几条、时间轴分段都照发布时间") func published() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        // 存的先后：B（10 月 20 日发）、C（10 月 25 日发）、A（10 月 10 日发）
        for (id, published) in [("200", "Tue Oct 20 08:00:00 +0000 2026"), ("300", "Sun Oct 25 08:00:00 +0000 2026"), ("100", "Sat Oct 10 08:00:00 +0000 2026")] {
            try await save(agent, tweet(id, account: "9001", handle: "amu_tools", name: "工具箱阿木", published: published))
            clock.advance(days: 1)
        }
        // 全部推文照旧按保存时间：最后存的在前
        #expect(try await leads(agent, "source=x") == ["虚构推文 100", "虚构推文 300", "虚构推文 200"])
        // 作者页按发布时间：最近发的在前
        #expect(try await leads(agent, "source=x&author=9001") == ["虚构推文 300", "虚构推文 200", "虚构推文 100"])
        let ids = try agent.rows("SELECT source_id, id FROM items").reduce(into: [String: Int64]()) { $0[$1[0].text ?? ""] = $1[1].integer }
        let b = try #require(ids["200"])
        #expect(try await leads(agent, "source=x&author=9001&before=\(b)") == ["虚构推文 100"])
        #expect(try await leads(agent, "source=x&author=9001&after=\(b)") == ["虚构推文 300"])
        let around = try await agent.get("/v1/items?source=x&author=9001&around=\(b)&limit=1")
        #expect(around.body["start"].int == 1, "它在作者页里排第 2（发布时间第二新）")
        // 时间轴跳到 10 月 21 日以前发的：B 和 A
        let oct21: Int64 = 1_792_540_800_000  // 2026-10-21 00:00 UTC
        #expect(try await leads(agent, "source=x&author=9001&until=\(oct21)") == ["虚构推文 200", "虚构推文 100"])
        let oct1 = oct21 - 20 * 86_400_000, nov1 = oct21 + 11 * 86_400_000
        let counts = try await agent.get("/v1/items/counts?source=x&author=9001&edges=\(oct1),\(oct21),\(nov1)")
        #expect(counts.body["counts"] == .array([.int(2), .int(1)]))
        #expect(counts.body["newest"].string == "2026-10-25T08:00:00Z")
        #expect(counts.body["oldest"].string == "2026-10-10T08:00:00Z")
    }

    @Test("作者页走来源＋作者＋发布时间的索引（防：几十万条时点开一个作者，把整张收藏表挨个比一遍再排）") func index() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let database = try SQLite(path: agent.library.appending(path: "数据库/\(CoreDatabase.fileName)").path)
        let scope = ItemPages.Scope(source: "x", author: "9001")
        let plan = try database.rows("EXPLAIN QUERY PLAN SELECT id FROM items WHERE \(scope.sql) ORDER BY \(scope.order) DESC, id DESC LIMIT 50", scope.values)
        let steps = plan.compactMap { $0.last?.text }
        #expect(steps.contains { $0.contains("items_by_author_published") }, "\(steps)")
        #expect(!steps.contains { $0.contains("TEMP B-TREE") }, "不另外排一遍：\(steps)")
    }

    @Test("置顶到侧栏、取消置顶：回改完的样子，关掉后台再开还是那样") func pin() async throws {
        let agent = try await TestAgent.start()
        try await save(agent, tweet("100", account: "9001", handle: "amu_tools", name: "工具箱阿木"))
        let pinned = try await post(agent, AuthorAPI.pin, #"{"source":"x","id":"9001","pinned":true}"#)
        #expect(pinned.status == 200)
        #expect(pinned.body["pinned"] == .bool(true))
        #expect(pinned.body["name"].string == "工具箱阿木")

        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await again.get("\(AuthorAPI.authors)?source=x").body["authors"].array?.first?["pinned"] == .bool(true))
        let unpinned = try await post(again, AuthorAPI.pin, #"{"source":"x","id":"9001","pinned":false}"#)
        #expect(unpinned.body["pinned"] == .bool(false))
        #expect(try await again.get("\(AuthorAPI.authors)?source=x").body["authors"].array?.first?["pinned"] == .bool(false))
        // 没有这个作者存的：说清楚
        let missing = try await post(again, AuthorAPI.pin, #"{"source":"x","id":"404","pinned":true}"#)
        #expect(missing.status == 404)
        #expect(missing.body["error"].string == ItemAuthors.Problem.missing.message)
    }

    @Test("资料卡：简介照最近存的那条，短链换回原链接；写着主页地址；没写简介的不写") func profile() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let old: JSONValue = .object(["description": .string("旧的简介")])
        let new: JSONValue = .object([
            "description": .string("每天分享一个免费工具 https://t.co/abc &amp; 更多"),
            "entities": .object(["description": .object(["urls": .array([.object(["url": .string("https://t.co/abc"), "expanded_url": .string("https://amu.tools")])])])]),
        ])
        try await save(agent, tweet("100", account: "9001", handle: "old_amu", name: "阿木", bio: old))
        clock.advance(days: 1)
        try await save(agent, tweet("200", account: "9001", handle: "amu_tools", name: "工具箱阿木", bio: new))
        let profile = try await agent.get("\(AuthorAPI.profile)?source=x&id=9001")
        #expect(profile.status == 200)
        #expect(profile.body["bio"].string == "每天分享一个免费工具 https://amu.tools & 更多")
        #expect(profile.body["url"].string == "https://x.com/amu_tools")
        #expect(profile.body["author"]["count"].int == 2)

        try await save(agent, tweet("300", account: "7002", handle: "quiet", name: "不写简介的人"))
        let quiet = try await agent.get("\(AuthorAPI.profile)?source=x&id=7002")
        #expect(quiet.status == 200)
        #expect(quiet.body["bio"] == .null || quiet.body["bio"].string == nil)
        let missing = try await agent.get("\(AuthorAPI.profile)?source=x&id=404")
        #expect(missing.status == 404)
    }

    @Test("拼音首字母：中文每个字的头一个字母，英文每个词的；数字、符号开头的分在 #") func spelling() {
        #expect(NameSpelling.spell("工具箱阿木") == ("gjxam", "G"))
        #expect(NameSpelling.spell("Prompt 研究所") == ("pyjs", "P"))
        #expect(NameSpelling.spell("效率控 Leo") == ("xlkl", "X"))
        #expect(NameSpelling.spell("Ada Lovelace") == ("al", "A"))
        #expect(NameSpelling.spell("2049 实验室").letter == "#")
        #expect(NameSpelling.spell("🚀 火箭").letter == "#")
        // 分类也照它算（第 19 张工单）
        #expect(NameSpelling.spell("生图提示词").initials == "sttsc")
        #expect(NameSpelling.spell("AI 工具").initials == "agj")
    }

    @Test("写错了说清哪里不对；插件和网页脚本用不了（带 Origin 的不收）") func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.get(AuthorAPI.authors).status == 400)
        #expect(try await agent.get("\(AuthorAPI.profile)?source=x").status == 400)
        #expect(try await agent.get("/v1/items?author=9001").body["error"].string == "author 要和 source 一起写")
        #expect(try await agent.get("/v1/items?source=x&author=").status == 400)
        #expect(try await post(agent, AuthorAPI.pin, #"{"source":"x","id":"9001"}"#).status == 400)
        #expect(try await post(agent, AuthorAPI.pin, #"{"source":"x","id":"9001","pinned":true,"name":"改名"}"#).body["error"].string == "不认识的一项：name")
        #expect(try await agent.send("GET", AuthorAPI.pin, origin: nil).status == 405)
        #expect(try await agent.get("\(AuthorAPI.authors)?source=x", origin: "chrome-extension://abc").status == 403)
        #expect(try await agent.send("POST", AuthorAPI.pin, body: Data(#"{"source":"x","id":"9001","pinned":true}"#.utf8), origin: "https://x.com").status == 403)
    }
}
