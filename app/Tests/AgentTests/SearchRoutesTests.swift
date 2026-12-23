import Foundation
import Shared
import Testing
@testable import Agent

// 关键词搜索走真本地接口（第 1 段第 18 张工单，WindowAPI.items 的 q、from、to）：一条收藏里哪些字搜得到（作者名字、@账号、正文、
// 推文串、引用的推文；评论不算），搜索时不数一共几条（counts 另外数），收藏时间、筛选、分类、作者一起用，旧收藏开后台时补上。
// 每个词怎么找、和原文逐条一致在 ItemSearchTests；五十万条在 SearchScaleTests。
@Suite struct SearchRoutesTests {
    typealias T = FakeTweets

    /// 1：阿木讲提示词，引用了 carol 写麒麟的那条；2：作者 bob 的推文串，第二条写了 Okapi，评论区有人写貘獭；3：只有「今天天气」
    static func three(clock: TestClock = TestClock()) async throws -> TestAgent {
        let agent = try await TestAgent.start(clock: clock)
        let quoted = T.tweet("50", handle: "carol", name: "卡萝", text: "被引用的这条写了麒麟")
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [
            T.tweet("100", handle: "amu_tools", name: "工具箱阿木", text: "讲讲提示词工程 Prompt").setting(["quoted_status_result", "result"], quoted),
        ]))
        clock.advance(hours: 30)
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [
            T.tweet("200", handle: "bob", name: "Bob", text: "推文串第一条"),
            T.tweet("201", handle: "bob", text: "@bob 第二条提到 Okapi", replyTo: "200"),
            T.tweet("202", handle: "eve", text: "@bob 评论里写了貘獭", replyTo: "200"),
        ]))
        clock.advance(hours: 30)
        _ = try await agent.post("/v1/collect", T.collect(root: "300", [T.tweet("300", handle: "dan", text: "今天天气")]))
        return agent
    }

    static func encoded(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? text
    }

    /// 搜到哪几条（编号），回话里写没写一共几条
    func search(_ agent: TestAgent, _ query: String, _ more: String = "") async throws -> (ids: [Int64], total: Int64?, hasTotal: Bool) {
        let reply = try await agent.get("/v1/items?q=\(Self.encoded(query))\(more)")
        #expect(reply.status == 200, "\(query)：\(reply.body)")
        guard case .object(let fields) = reply.body else { return ([], nil, false) }
        return ((reply.body["items"].array ?? []).compactMap { $0["id"].int }, reply.body["total"].int, fields["total"] != nil)
    }

    @Test("搜得到作者名字、@账号、正文、推文串、引用的推文和它的作者；评论不算；英文不分大小写") func whatIsSearched() async throws {
        let agent = try await Self.three()
        defer { agent.stop() }
        for (query, ids) in [("提示词", [Int64(1)]), ("阿木", [1]), ("@amu_tools", [1]), ("amu", [1]), ("prompt", [1]), ("麒麟", [1]), ("卡萝", [1]),
                             ("okapi", [2]), ("推文串", [2]), ("bob", [2]), ("今天", [3]), ("天气 今天", [3]), ("提示词 天气", []), ("貘獭", [])] {
            #expect(try await search(agent, query).ids == ids, "\(query)")
        }
    }

    @Test("搜索结果每条带上搜到的那句（待定第 44 张）：推文串、引用里搜到的露出那一句；只在名字、@账号里搜到的不写；不搜时不写") func snippets() async throws {
        let agent = try await Self.three()
        defer { agent.stop() }
        let snippet = { (query: String) async throws -> [String?] in
            (try await agent.get("/v1/items?q=\(Self.encoded(query))").body["items"].array ?? []).map { $0["snippet"].string }
        }
        #expect(try await snippet("okapi").first??.contains("Okapi") == true)
        #expect(try await snippet("麒麟") == ["被引用的这条写了麒麟"])
        #expect(try await snippet("@amu_tools") == [nil])
        let plain = try await agent.get("/v1/items")
        #expect((plain.body["items"].array ?? []).allSatisfy { $0["snippet"].string == nil })
    }

    @Test("搜索时回话里不写一共几条（不挡第一屏），counts 另外数；只搜收藏时间时照常数") func totals() async throws {
        let agent = try await Self.three()
        defer { agent.stop() }
        let found = try await search(agent, "条")
        #expect(found.ids == [2, 1] || found.ids == [2])
        #expect(!found.hasTotal)
        let counts = try await agent.get("/v1/items/counts?q=\(Self.encoded("条"))")
        #expect(counts.body["total"].int == Int64(found.ids.count))
        let all = try await agent.get("/v1/items?from=0")
        #expect(all.body["total"].int == 3)
    }

    @Test("收藏时间：from 含、to 不含；和未读、标星、分类、作者一起用；写了作者也照保存时间排") func combined() async throws {
        let clock = TestClock()
        let agent = try await Self.three(clock: clock)
        defer { agent.stop() }
        let first = Int64(TestAgent.now.timeIntervalSince1970 * 1000)
        let second = first + 30 * 3_600_000
        #expect(try await agent.get("/v1/items?from=\(second)").body["items"].array?.compactMap { $0["id"].int } == [3, 2])
        #expect(try await agent.get("/v1/items?to=\(second)").body["items"].array?.compactMap { $0["id"].int } == [1])
        #expect(try await agent.get("/v1/items?from=\(second)&to=\(second + 1)").body["items"].array?.compactMap { $0["id"].int } == [2])
        #expect(try await search(agent, "条", "&from=\(second)").ids == [2])
        // 标星第 2 条：搜「条」只要星标的只剩它
        _ = try await agent.send("POST", MarkAPI.mark, body: Data(#"{"ids":[2],"starred":true}"#.utf8), origin: nil)
        #expect(try await search(agent, "条", "&filter=starred").ids == [2])
        #expect(try await search(agent, "条", "&source=x&author=u-bob").ids == [2])
        #expect(try await search(agent, "提示词", "&source=x&author=u-bob").ids == [])
        for bad in ["from=abc", "to=-1", "from=\(second)&to=\(first)"] {
            #expect(try await agent.get("/v1/items?\(bad)").status == 400, "\(bad)")
        }
    }

    @Test("以前存的（这一版以前、照旧挑法算的）开后台时照原始数据补上，补完搜得到") func backfill() async throws {
        let agent = try await Self.three()
        try agent.sql("DELETE FROM item_search WHERE item_id = 1")
        try agent.sql("UPDATE item_search SET body = '旧的', version = 0 WHERE item_id = 2")
        #expect(try await search(agent, "提示词").ids == [])
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await search(again, "提示词").ids == [1])
        #expect(try await search(again, "okapi").ids == [2])
        #expect(try await search(again, "旧的").ids == [])
        #expect(try again.rows("SELECT COUNT(*) FROM item_search WHERE version = \(ItemSearch.version)")[0][0].integer == 3)
    }
}
