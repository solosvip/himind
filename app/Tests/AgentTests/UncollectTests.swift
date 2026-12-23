import Foundation
import Shared
import Testing
@testable import Agent

// 自动保存存好的提示上的「撤销」（公众号这条线第 06 张）：收下、从废纸篓放回时回一张撤销凭证，插件拿它请后台把这一篇移进废纸篓。
// 防：撤到别的一篇；用过、过期的凭证还能撤；网页、本机别的程序也能拿它删；此前已保存、重新抓取的也给凭证（撤了反倒删掉以前存的）。
@Suite struct UncollectTests {
    typealias W = FakeWechat

    func id(_ agent: TestAgent, _ sourceId: String) throws -> Int64 {
        try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(sourceId)'").first?[0].integer)
    }

    func trashed(_ agent: TestAgent, _ sourceId: String) throws -> Bool {
        try agent.rows("SELECT trashed_at IS NOT NULL FROM items WHERE source_id = '\(sourceId)'").first?[0].integer == 1
    }

    func undo(_ agent: TestAgent, _ token: String?, origin: String? = TestAgent.pluginOrigin) async throws -> TestAgent.Reply {
        var body: [String: JSONValue] = ["version": .int(2), "source": .string("wechat")]
        if let token { body["undo"] = .string(token) }
        return try await agent.post("/v1/uncollect", .object(body), origin: origin)
    }

    @Test("撤销只撤凭证对应的这一篇，进废纸篓、能放回；凭证只能用一回；此前已保存、重新抓取的不给凭证")
    func onlyThisOne() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let other = W.article(title: "另一篇", mid: "2247480009")
        let first = try await agent.post("/v1/collect", W.collect())
        let second = try await agent.post("/v1/collect", W.collect(raw: other))
        let token = try #require(first.body["undo"].string)
        #expect(second.body["undo"].string != nil && second.body["undo"].string != token, "每篇一张，互不相同")

        let again = try await agent.post("/v1/collect", W.collect())
        #expect(again.body["status"].string == "already_collected" && again.body["undo"] == .null, "此前已保存的撤了会删掉以前存的")
        let refreshed = try await agent.post("/v1/collect", W.collect("refresh"))
        #expect(refreshed.body["status"].string == "updated" && refreshed.body["undo"] == .null)

        let undone = try await undo(agent, token)
        #expect(undone.status == 200 && undone.body["status"].string == "ok")
        #expect(try trashed(agent, W.id()), "凭证对应的这一篇进了废纸篓")
        #expect(try !trashed(agent, W.id(mid: "2247480009")), "另一篇不动")
        #expect(try await undo(agent, token).status == 410, "凭证只能用一回")

        // 撤错了：在 himind 的废纸篓里放回（再存一次也一样放回，回的是新凭证）
        let back = try await agent.send("POST", TrashAPI.trash, body: Data(#"{"ids": [\#(try id(agent, W.id()))], "trashed": false}"#.utf8),
                                        origin: nil)
        #expect(back.status == 200)
        #expect(try !trashed(agent, W.id()), "撤掉的在废纸篓里能放回")
        _ = try await undo(agent, second.body["undo"].string)
        let restored = try await agent.post("/v1/collect", W.collect(raw: other))
        #expect(restored.body["status"].string == "restored" && restored.body["undo"].string != nil, "从废纸篓放回的也能撤")
    }

    @Test("凭证过期作废：5 分钟内能撤，过了不撤，这一篇还在")
    func expires() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let early = try await agent.post("/v1/collect", W.collect())
        let late = try await agent.post("/v1/collect", W.collect(raw: W.article(title: "另一篇", mid: "2247480009")))
        clock.advance(seconds: SaveUndo.lifetime - 1)
        #expect(try await undo(agent, early.body["undo"].string).status == 200, "快到 5 分钟还能撤")
        clock.advance(seconds: 2)
        let expired = try await undo(agent, late.body["undo"].string)
        #expect(expired.status == 410 && expired.body["error"].string?.contains("过期") == true)
        #expect(try !trashed(agent, W.id(mid: "2247480009")))
    }

    @Test("不是插件发来的拒收（本机别的程序、网页），凭证不因此作废；没带凭证、乱写的凭证不撤任何一篇")
    func pluginOnly() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let token = try #require(try await agent.post("/v1/collect", W.collect()).body["undo"].string)
        #expect(try await undo(agent, token, origin: nil).status == 403, "命令行、本机别的程序不带 Origin：不收")
        #expect(try await undo(agent, token, origin: "https://mp.weixin.qq.com").status == 403, "网页发来的：不收")
        #expect(try await undo(agent, nil).status == 400)
        #expect(try await undo(agent, "0123456789abcdef0123456789abcdef").status == 410)
        #expect(try !trashed(agent, W.id()))
        #expect(try await undo(agent, token).status == 200, "被拒的那几回没把凭证用掉")
        #expect(try trashed(agent, W.id()))
    }
}
