import Foundation
import Shared
import Testing
@testable import Agent

// 窗口的列表按段取（第 1 段第 09 张工单，规格「列表与规模」）：从新到旧取一段、告诉窗口这一段排第几、一共几条，
// 按编号再要几条，时间轴每段几条。几十万条时的速度另有规模检查，这里只看取得对不对。
@Suite struct WindowPagesTests {
    typealias T = FakeTweets

    /// 9 条：第 1～7 条每隔 6 小时存一条，第 8、9 条再过 6 小时同一刻存。
    /// 上海时间：11 月 10 日存了 1～3（9 点、15 点、21 点），11 日存了 4～7（3 点、9 点、15 点、21 点），12 日 3 点存了 8、9。
    /// 列表从新到旧是 9 8 7 6 5 4 3 2 1（同一刻存的编号大的在前）
    static func nine() async throws -> TestAgent {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        for n in 1...9 {
            if n > 1 && n < 9 { clock.advance(hours: 6) }
            _ = try await agent.post("/v1/collect", T.collect(root: "\(n)00", [T.tweet("\(n)00", text: "第\(n)条")]))
        }
        return agent
    }

    /// 回话里这一段是哪几条（编号）、排第几、一共几条
    func page(_ agent: TestAgent, _ query: String) async throws -> (ids: [Int64], start: Int64?, total: Int64?) {
        let reply = try await agent.get("/v1/items?\(query)")
        #expect(reply.status == 200, "\(query)：\(reply.body)")
        return ((reply.body["items"].array ?? []).compactMap { $0["id"].int }, reply.body["start"].int, reply.body["total"].int)
    }

    @Test("从新到旧取一段：最新的、比某条早的、比某条晚的，都说清这一段排第几、一共几条") func pages() async throws {
        let agent = try await Self.nine()
        defer { agent.stop() }
        #expect(try await page(agent, "limit=3") == ([9, 8, 7], 0, 9))
        #expect(try await page(agent, "limit=3&before=7") == ([6, 5, 4], 3, 9))
        // 防：同一刻存的两条，用保存时间翻页时跳过另一条
        #expect(try await page(agent, "limit=1&before=9") == ([8], 1, 9))
        #expect(try await page(agent, "limit=5&after=8") == ([9], 0, 9))
        // 往上接着装：挨着这一条的那几条，不是最新的那几条
        #expect(try await page(agent, "limit=2&after=4") == ([6, 5], 3, 9))
        // 到头了：空的一段，位置在最后或最前
        #expect(try await page(agent, "before=1") == ([], 9, 9))
        #expect(try await page(agent, "after=9") == ([], 0, 9))
    }

    @Test("保存时间带毫秒：排第几照库里存的时间算，不差一") func milliseconds() async throws {
        // 防：拿列表里那条的日期再写回成文字去数，毫秒有时少一（.004 写成 .003），这一条自己也被数进「比它晚的」
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        for n in 1...3 {
            if n > 1 { clock.advance(seconds: 0.005) }
            _ = try await agent.post("/v1/collect", T.collect(root: "\(n)00", [T.tweet("\(n)00", text: "第\(n)条")]))
        }
        #expect(try await page(agent, "limit=1&before=3") == ([2], 1, 3))
        #expect(try await page(agent, "limit=1&around=1") == ([1], 2, 3))
    }

    @Test("以某一条为中心取一段：一头不够时另一头多取，凑满") func around() async throws {
        let agent = try await Self.nine()
        defer { agent.stop() }
        #expect(try await page(agent, "limit=3&around=5") == ([6, 5, 4], 3, 9))
        #expect(try await page(agent, "limit=4&around=5") == ([6, 5, 4, 3], 3, 9))
        #expect(try await page(agent, "limit=3&around=9") == ([9, 8, 7], 0, 9))
        #expect(try await page(agent, "limit=3&around=1") == ([3, 2, 1], 6, 9))
        #expect(try await page(agent, "limit=20&around=5") == ([9, 8, 7, 6, 5, 4, 3, 2, 1], 0, 9))
        // 那一条已经没有了：说清楚，窗口回到最新的
        let gone = try await agent.get("/v1/items?around=99")
        #expect(gone.status == 404)
        #expect(gone.body["error"].string == "此收藏不存在，可能已被删除")
    }

    @Test("时间轴跳到某一刻：这一刻以前存的（同一刻存的不算）") func until() async throws {
        let agent = try await Self.nine()
        defer { agent.stop() }
        let fourth = 1_794_272_400 + 3 * 6 * 3_600  // 第 4 条存的那一刻
        #expect(try await page(agent, "limit=5&until=\(fourth * 1000)") == ([3, 2, 1], 6, 9))
        #expect(try await page(agent, "limit=5&until=\(fourth * 1000 + 1)") == ([4, 3, 2, 1], 5, 9))
        #expect(try await page(agent, "until=0") == ([], 9, 9))
    }

    @Test("只要某个来源的；不写来源是全部") func source() async throws {
        let agent = try await Self.nine()
        defer { agent.stop() }
        #expect(try await page(agent, "limit=2&source=x") == ([9, 8], 0, 9))
        #expect(try await page(agent, "source=weibo") == ([], 0, 0))
    }

    @Test("按编号再要几条：从新到旧，已经没有的不在里面") func lookup() async throws {
        let agent = try await Self.nine()
        defer { agent.stop() }
        let reply = try await agent.get("/v1/items/lookup?ids=3,99,7")
        #expect(reply.status == 200)
        #expect((reply.body["items"].array ?? []).map { $0["lead"].string } == ["第7条", "第3条"])
    }

    @Test("时间轴：一共几条、最近和最早什么时候存的，按上海的日子每天各几条") func counts() async throws {
        let agent = try await Self.nine()
        defer { agent.stop() }
        // 上海 11 月 10、11、12、13 日零点
        let midnights = [1_794_240_000, 1_794_326_400, 1_794_412_800, 1_794_499_200].map { $0 * 1000 }
        let reply = try await agent.get("/v1/items/counts?source=x&edges=\(midnights.map(String.init).joined(separator: ","))")
        #expect(reply.status == 200)
        #expect(reply.body["counts"] == .array([.int(3), .int(4), .int(2)]))
        #expect(reply.body["total"].int == 9)
        #expect(reply.body["newest"].string == "2026-11-11T19:00:00Z")
        #expect(reply.body["oldest"].string == "2026-11-10T01:00:00Z")
        // 一段含前不含后：正好在第 4 条存的那一刻分开，它算后一段
        let fourth = (1_794_272_400 + 3 * 6 * 3_600) * 1000
        let edge = try await agent.get("/v1/items/counts?edges=\(fourth - 1),\(fourth),\(fourth + 1)")
        #expect(edge.body["counts"] == .array([.int(0), .int(1)]))
        // 不写 edges：只要一共几条
        let summary = try await agent.get("/v1/items/counts")
        #expect(summary.body["counts"] == .array([]))
        #expect(summary.body["total"].int == 9)
        // 一条都没有：时间不写，网页不当成 1970 年
        let empty = try await agent.get("/v1/items/counts?source=weibo")
        #expect(empty.body["total"].int == 0)
        #expect(empty.body["newest"] == .null)
    }

    @Test("网页发的样例请求后台都读得懂（app/Tests/Samples/WindowMessages.json）") func samplesFromWeb() async throws {
        let agent = try await Self.nine()
        defer { agent.stop() }
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONValue.parse(Data(contentsOf: file))["webToShell"]
        for name in ["request", "requestLookup", "requestCounts", "requestUnread"] {
            let path = try #require(samples[name]["path"].string, "样例里没有 \(name)")
            let reply = try await agent.get(path)
            // 防：网页那边改了参数的写法（名字、分隔符），后台不认，列表一直要不到
            #expect(reply.status == 200, "\(name)：\(reply.body)")
        }
    }

    @Test("参数写错了说清楚哪里不对") func badQueries() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let bad: [(String, String)] = [
            ("/v1/items?before=1&after=2", "before、after、around、until 只能写一个"),
            ("/v1/items?before=abc", "before 要收藏的编号"),
            ("/v1/items?around=0", "around 要收藏的编号"),
            ("/v1/items?until=-5", "until 要时间（毫秒）"),
            ("/v1/items?source=", "source 要来源的编号，例如 x"),
            ("/v1/items/lookup", "ids 要 1～3000 个收藏的编号，用逗号隔开"),
            ("/v1/items/lookup?ids=1,a", "ids 要 1～3000 个收藏的编号，用逗号隔开"),
            ("/v1/items/lookup?ids=\((1...3001).map(String.init).joined(separator: ","))", "ids 要 1～3000 个收藏的编号，用逗号隔开"),
            ("/v1/items/counts?edges=5,3", "edges 要从早到晚的时间（毫秒），用逗号隔开，最多 1001 个"),
            ("/v1/items/counts?edges=1,1", "edges 要从早到晚的时间（毫秒），用逗号隔开，最多 1001 个"),
            ("/v1/items/counts?edges=1,x", "edges 要从早到晚的时间（毫秒），用逗号隔开，最多 1001 个"),
            ("/v1/items/counts?edges=\((1...1002).map(String.init).joined(separator: ","))", "edges 要从早到晚的时间（毫秒），用逗号隔开，最多 1001 个"),
        ]
        for (path, message) in bad {
            let reply = try await agent.get(path)
            #expect(reply.status == 400, "\(path.prefix(60))")
            #expect(reply.body["error"].string == message, "\(path.prefix(60))")
        }
    }
}
