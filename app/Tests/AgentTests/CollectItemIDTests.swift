import Foundation
import Shared
import Testing
@testable import Agent

// 收件的回话带这一条在 himind 里的编号（item_id，公众号这条线第 05 张）：插件提示里「在 himind 里看」带着它打开 himind，定位到这一条。
// 防：回的编号和核心库里的对不上（打开的是别的一条）；存过的、重新抓取的、从废纸篓放回的不带编号（这几种也能「在 himind 里看」）。
@Suite struct CollectItemIDTests {
    typealias W = FakeWechat
    typealias T = FakeTweets

    func id(_ agent: TestAgent, _ sourceId: String) throws -> Int64? {
        try agent.rows("SELECT id FROM items WHERE source_id = '\(sourceId)'").first?[0].integer
    }

    @Test("公众号：收下、再存（此前已保存）、重新抓取、从废纸篓放回，回的都是核心库里这一条的编号；另一篇是另一个编号")
    func wechat() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.article(title: "先存的一篇", mid: "2247480009")))
        let first = try await agent.post("/v1/collect", W.collect())
        let id = try #require(try id(agent, W.id()))
        #expect(first.body["status"].string == "accepted" && first.body["item_id"].int == id)
        #expect(try self.id(agent, W.id(mid: "2247480009")) != id, "前面先存了一篇：编号不是 1，回的要真是这一篇的")

        let again = try await agent.post("/v1/collect", W.collect())
        #expect(again.body["status"].string == "already_collected" && again.body["item_id"].int == id)
        let refreshed = try await agent.post("/v1/collect", W.collect("refresh"))
        #expect(refreshed.body["status"].string == "updated" && refreshed.body["item_id"].int == id)

        let trashed = try await agent.send("POST", TrashAPI.trash, body: Data(#"{"ids": [\#(id)], "trashed": true}"#.utf8), origin: nil)
        #expect(trashed.status == 200)
        let restored = try await agent.post("/v1/collect", W.collect())
        #expect(restored.body["status"].string == "restored" && restored.body["item_id"].int == id)
    }

    @Test("推特：一整个对话是一条，存下和再存回的都是这一条的编号")
    func tweets() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let conversation = [T.tweet("100"), T.tweet("101", text: "接着说")]
        let saved = try await agent.post("/v1/collect", T.collect(root: "100", conversation))
        let id = try #require(try id(agent, "100"))
        #expect(saved.body["status"].string == "accepted" && saved.body["item_id"].int == id)
        let again = try await agent.post("/v1/collect", T.collect(root: "100", conversation))
        #expect(again.body["status"].string == "already_collected" && again.body["item_id"].int == id)
    }
}
