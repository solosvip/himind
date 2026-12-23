import Foundation
import Shared
import Testing
@testable import Agent

// 收件按来源分开（公众号这条线第 01 张）：别的来源（检查用的假来源，适配器是 FakeAdapter）从收件、重建、详情、作者，
// 到删评论、翻译、转文字，都走它自己的适配器或说「暂不支持」，不拿 X 的办法去读它的原始数据。
// 防：接公众号时哪一处还写死只认 X，公众号的文章存不进、打不开，或者被当成推文读坏。
@Suite struct SourceDispatchTests {
    typealias T = FakeTweets

    func start(library: URL? = nil) async throws -> TestAgent {
        try await TestAgent.start(library: library, sources: Source.all + [FakeAdapter.source])
    }

    func folder(_ agent: TestAgent) throws -> String {
        try #require(try agent.items().first?["folder"]?.text, "假来源的那一条没有收下")
    }

    @Test("收件、重新抓取、查哪些收过走它自己的适配器，和 X 各管各的") func collectsThroughItsOwnAdapter() async throws {
        let agent = try await start()
        defer { agent.stop() }
        #expect(try await agent.post("/v1/collect", FakeAdapter.collect(id: "a-1", title: "假文章标题")).body["status"].string == "accepted")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("fake") && item["source_id"] == .text("a-1") && item["author_handle"] == .text("writer"))
        let folder = try folder(agent)
        #expect(folder == "收藏/假来源/@writer/2026-09-21 假文章标题")
        #expect(try agent.rawData(folder) == FakeAdapter.collect(id: "a-1", title: "假文章标题")["raw"])
        #expect(try agent.contents(folder) == "# 假文章标题\n\n正文\n")
        #expect(try await agent.get("/v1/items?q=假文章").body["items"].array?.count == 1)

        #expect(try await agent.post("/v1/collect", FakeAdapter.collect("refresh", id: "a-1", title: "假文章标题", text: "改过的正文")).body["status"].string == "updated")
        #expect(try agent.contents(folder) == "# 假文章标题\n\n改过的正文\n")

        #expect(try await agent.post("/v1/collected", FakeAdapter.query(["a-1", "100"])).body["collected_ids"] == .array([.string("a-1")]))
        // 同一个编号在 X 那边不算收过；X 照旧收
        #expect(try await agent.post("/v1/collected", T.query(["a-1"])).body["collected_ids"] == .array([]))
        #expect(try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100")])).body["status"].string == "accepted")
        #expect(try agent.items().count == 2)
    }

    @Test("别的来源发来的请求缺东西，由它自己的适配器说") func rejectsThroughItsOwnAdapter() async throws {
        let agent = try await start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", FakeAdapter.collect(id: "a-1", title: ""))
        #expect(reply.status == 400 && reply.body["error"].string == "假来源：收件请求里没有标题")
        #expect(try agent.items().isEmpty)
    }

    @Test("详情、作者资料卡照它的适配器；没有评论区的不能删评论，翻译、转文字说不支持") func dispatchesTheRest() async throws {
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeAdapter.collect(id: "a-1", title: "假文章标题"))

        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.source == "fake" && detail.url == "https://fake.example/a-1")
        #expect(detail.root.text == "正文" && detail.root.authorName == "假作者 writer")

        let profile = try await agent.get("\(AuthorAPI.profile)?source=fake&id=a1")
        #expect(profile.body["bio"].string == "写字的人")
        #expect(profile.body["url"].string == "https://fake.example/@writer")

        let deleted = try await agent.send("POST", CommentAPI.delete, body: Data(#"{"id": 1, "comments": ["1"]}"#.utf8), origin: nil)
        #expect(deleted.status == 409)

        let library = agent.agent.library
        await #expect(throws: Rejection(status: 400, message: "此来源暂不支持翻译")) {
            try await library.translationPieces(TranslateAPI.Request(id: 1, part: TranslateAPI.Request.main))
        }
        #expect(try await library.enqueueTranscriptions([1], youtube: false).queued == 0)
        #expect(try agent.contents(try folder(agent)) == "# 假文章标题\n\n正文\n")
    }

    @Test("重开资料库时补列表信息、要搜的字，照它的适配器重算") func rebuildsThroughItsOwnAdapter() async throws {
        let agent = try await start()
        defer { try? FileManager.default.removeItem(at: agent.library) }
        do {
            defer { agent.stop(keepLibrary: true) }
            _ = try await agent.post("/v1/collect", FakeAdapter.collect(id: "a-1", title: "假文章标题"))
        }
        try agent.sql("DELETE FROM item_previews")
        try agent.sql("DELETE FROM item_search")

        let library = try Library(root: agent.library, sources: Source.all + [FakeAdapter.source])
        #expect(try await library.lookup([1]).first?.authorName == "假作者 writer")
        #expect(try agent.rows("SELECT body FROM item_search") == [[.text("假文章标题\n正文")]])
    }
}
