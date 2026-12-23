import Foundation
import Shared
import Testing
@testable import Agent

// 收藏没了以后语义索引里不留它的东西（搜索第 09 张）：彻底删除、合并当场清，以前版本留下的补队伍时清；别的收藏一段不少。
// 看的是索引里还有哪几条的段、队伍里还有没有它，和编号被新存的用上时会不会把旧的几段当成新的。向量服务是假的，推文全是编的。
@Suite struct SemanticLeftoversTests {
    typealias T = FakeTweets
    typealias Ready = SemanticSearchTests.Ready

    let help = SemanticSearchTests()

    @Test("放进废纸篓的留着（还能放回）；彻底删除以后它的几段、排着的都没了，别的不少；编号被新存的用上，旧的几段不会当成它的")
    func purged() async throws {
        let clock = TestClock()
        let ready = try await Ready.start(clock: clock)
        defer { ready.stop() }
        let agent = ready.agent
        for (id, text) in [("100", "留下的一条讲记忆"), ("200", "要彻底删除的一条讲画画")] {
            clock.advance(seconds: 60)
            _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, text: text)]))
        }
        try await help.settled(agent)
        #expect(try await agent.agent.library.semanticComputed() == 2)

        try await post(agent, TrashAPI.trash, #"{"ids": [2], "trashed": true}"#)
        #expect(try await help.passages(agent, 2).count == 1, "防：放进废纸篓就清掉，放回来又要重算")
        try await post(agent, TrashAPI.purge, #"{"ids": [2]}"#)
        #expect(try await help.passages(agent, 2).isEmpty, "防：彻底删除了，原来的正文还留在语义索引里")
        #expect(try await help.passages(agent, 1).map(\.text) == ["留下的一条讲记忆"])
        #expect(try await agent.agent.library.semanticComputed() == 1)

        // 关着语义搜索存一条新的，编号正好是 2：算之前索引里不能有旧的那段
        try await agent.act(.off)
        clock.advance(seconds: 60)
        _ = try await agent.post("/v1/collect", T.collect(root: "300", [T.tweet("300", text: "新存的一条讲跑步")]))
        #expect(try agent.rows("SELECT MAX(id) FROM items") == [[.integer(2)]], "这条检查要编号被再用上才有意义")
        #expect(try await help.passages(agent, 2).isEmpty, "防：新存的这条带着删掉那条的段")

        // 排着还没算的彻底删除：队伍里也没有了
        try await agent.act(.on)
        await agent.agent.localQueue.settled()
        #expect(try await agent.agent.library.semanticLater() == 1)
        try await post(agent, TrashAPI.trash, #"{"ids": [2], "trashed": true}"#)
        try await post(agent, TrashAPI.purge, #"{"ids": [2]}"#)
        #expect(try await agent.agent.library.semanticLater() == 0, "防：删掉的还排着，「本地处理」说还有要处理的")
    }

    @Test("两条合成一条：并掉的那条的几段没了，留下的那条照新的算")
    func merged() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "一段对话的开头讲记忆")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "102", [T.tweet("102", text: "同一段对话的后半截讲画画")]))
        try await help.settled(agent)
        #expect(try await agent.agent.library.semanticComputed() == 2)
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [T.tweet("100", text: "一段对话的开头讲记忆"),
                                                                              T.tweet("102", text: "同一段对话的后半截讲画画", replyTo: "100")]))
        #expect(try agent.rows("SELECT id FROM items") == [[.integer(1)]], "这条检查要真的合并了才有意义")
        try await help.settled(agent)
        #expect(try await help.passages(agent, 2).isEmpty, "防：并掉的那条的段留在索引里，白占地方")
        #expect(try await !help.passages(agent, 1).isEmpty)
    }

    @Test("以前版本留下的：补队伍时清掉，在中间的、编号最大的都清；废纸篓里的、别的收藏一段不少；一小段一小段看也一样")
    func leftovers() async throws {
        let clock = TestClock()
        let ready = try await Ready.start(clock: clock)
        defer { ready.stop() }
        let agent = ready.agent
        for n in 1...6 {
            clock.advance(seconds: 60)
            _ = try await agent.post("/v1/collect", T.collect(root: "\(n * 100)", [T.tweet("\(n * 100)", text: "第 \(n) 条讲的事情")]))
        }
        try await help.settled(agent)
        try await post(agent, TrashAPI.trash, #"{"ids": [4], "trashed": true}"#)

        // 照以前的样子：核心库里没了，索引里还在
        func lose(_ id: Int64) throws {
            for table in ["item_members WHERE item_id", "files WHERE item_id", "items WHERE id"] { try agent.sql("DELETE FROM \(table) = \(id)") }
        }
        try lose(2)
        try lose(6)
        await agent.agent.localQueue.topUp()
        await agent.agent.localQueue.settled()
        #expect(try await left(agent) == [1, 3, 4, 5], "防：以前留下的一直不清")

        try lose(1)
        try lose(5)
        var after: Int64? = 0
        while let from = after { after = try await agent.agent.library.topUpSemantic(after: from, limit: 1) }
        #expect(try await left(agent) == [3, 4], "防：一小段一小段看时，最前、最后那一截漏掉")
        #expect(try await agent.agent.library.semanticComputed() == 2)
        #expect(try await agent.agent.library.semanticLater() == 0, "清掉的不再排进去")
    }

    /// 索引里还有哪几条的段
    private func left(_ agent: TestAgent) async throws -> [Int64] {
        var ids: [Int64] = []
        for id in Int64(1)...6 where try await !help.passages(agent, id).isEmpty { ids.append(id) }
        return ids
    }

    private func post(_ agent: TestAgent, _ path: String, _ body: String) async throws {
        let reply = try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
        guard reply.status == 200 else { throw RawHTTP.Failure(description: "\(path) 回了 \(reply.status)：\(reply.body)") }
    }
}
