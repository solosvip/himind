import Foundation
import Shared
import Testing
@testable import Agent

// 尚未归类（待定第 31 张）：列表、时间轴的条数写 category=none 只要一个分类都没进的；侧栏的数（tallies 的 unsorted）各来源各算各的，废纸篓里的不算。
// 它不是一个真的分类，资料库里不存它：新存进来的自然就在里面，放进分类自然就离开。
@Suite struct UnsortedTests {
    typealias T = FakeTweets

    private func post(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    private func leads(_ agent: TestAgent, _ query: String) async throws -> [String?] {
        try await agent.get("/v1/items?\(query)").body["items"].array?.map { $0["lead"].string } ?? []
    }

    private func unsorted(_ agent: TestAgent) async throws -> [String: Int] {
        let tallies = try WindowAPI.decoder.decode(MarkAPI.Tallies.self, from: try await agent.get(MarkAPI.tallies).data)
        return Dictionary(uniqueKeysWithValues: tallies.sources.map { ($0.source, $0.unsorted) })
    }

    @Test("只要一个分类都没进的：放进分类的、废纸篓里的、别的来源的不在；条数、侧栏的数对得上；放进去就离开，移出来又回来") func scope() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        for n in 1...4 {
            _ = try await agent.post("/v1/collect", T.collect(root: "\(n * 100)", [T.tweet("\(n * 100)", text: "第 \(n) 条")]))
            clock.advance(days: 1)
        }
        let ids = try agent.rows("SELECT id FROM items ORDER BY id").compactMap { $0[0].integer }
        let tools = try #require(try await post(agent, CategoryAPI.categories, #"{"name":"AI 工具"}"#).body["id"].int)
        #expect(try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0])],"category":\#(tools),"add":true}"#).status == 200)
        #expect(try await post(agent, TrashAPI.trash, #"{"ids":[\#(ids[1])],"trashed":true}"#).status == 200)
        // 第 4 条算别的来源的（防：几个来源的尚未归类混在一起）
        try agent.sql("UPDATE items SET source = 'wechat' WHERE id = \(ids[3])")

        #expect(try await leads(agent, "source=x&limit=50&category=none") == ["第 3 条"])
        #expect(try await leads(agent, "source=wechat&limit=50&category=none") == ["第 4 条"])
        #expect(try await agent.get("\(WindowAPI.counts)?source=x&category=none").body["total"].int == 1)
        #expect(try await unsorted(agent) == ["x": 1, "wechat": 1])

        // 放进分类：离开尚未归类；移出来：又回来（不存「尚未归类」这回事，每次照「没进分类」筛）
        #expect(try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[2])],"category":\#(tools),"add":true}"#).status == 200)
        #expect(try await leads(agent, "source=x&limit=50&category=none") == [])
        #expect(try await unsorted(agent) == ["x": 0, "wechat": 1])
        #expect(try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0]),\#(ids[2])],"category":\#(tools),"add":false}"#).status == 200)
        #expect(try await leads(agent, "source=x&limit=50&category=none") == ["第 3 条", "第 1 条"])
        #expect(try await unsorted(agent) == ["x": 2, "wechat": 1])
    }

    @Test("category 写错了说清楚：要分类的编号，尚未归类写 none") func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for bad in ["0", "abc", "None"] {
            let reply = try await agent.get("/v1/items?source=x&limit=50&category=\(bad)")
            #expect(reply.status == 400 && reply.body["error"].string == "category 要分类的编号，尚未归类写 none", "\(bad)")
        }
    }
}
