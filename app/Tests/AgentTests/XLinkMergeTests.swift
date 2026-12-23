import Foundation
import Testing
@testable import Agent

@Suite struct XLinkMergeTests {
    // 手机先各存一条：FxTwitter 每回只回了这一条自己（回复的上文没回），存成两条收藏
    @Test("先各存一条的两条推文，后来插件存整段对话时认出是同一对话：合成一条，旧路径留指引", arguments: [false, true])
    func separateThenConversation(reverse: Bool) async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        remote.reply("/2/conversation/100", FakeXServer.conversation([FakeXServer.tweet("100")]))
        remote.reply("/2/conversation/102", FakeXServer.conversation([FakeXServer.tweet("102", handle: "reader", text: "先收的回复")]))
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        let links = ["https://x.com/tester/status/100", "https://x.com/reader/status/102"]
        for link in reverse ? Array(links.reversed()) : links { #expect(try await agent.agent.links.collect(link, via: .inbox) == .saved(.accepted)) }
        let before = try agent.items()
        let alias = try #require(before.last?["folder"]?.text)
        let note = agent.library.appending(path: alias + "/自己的备注.txt")
        try Data("备注不能丢".utf8).write(to: note)
        try agent.sql("UPDATE items SET read_state = 'read', starred = 1 WHERE id = 2")
        try agent.sql("INSERT INTO categories (id, name, position, created_at) VALUES (1, '工具', 0, '2026-01-01T00:00:00.000Z')")
        try agent.sql("INSERT INTO item_categories (category_id, item_id, added_at) VALUES (1, 2, '2026-01-01T00:00:00.000Z')")
        // 留下的那条是 AI 填的原因，并掉的那条用户动过：照用户的
        try agent.sql("INSERT INTO item_reasons (reason_id, item_id, added_at) VALUES (1, 1, '2026-01-01T00:00:00.000Z'), (3, 2, '2026-01-01T00:00:00.000Z')")
        try agent.sql("INSERT INTO reason_touches (item_id, touched_at) VALUES (2, '2026-01-01T00:00:00.000Z')")
        let events = try await agent.get("/v1/events")
        let seq = try #require(events.body["seq"].int)
        let instance = try #require(events.body["instance"].string)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [
            FakeTweets.tweet("100"), FakeTweets.tweet("102", handle: "reader", replyTo: "100"),
        ]))
        #expect(try agent.items().count == 1)
        #expect(try await agent.get("/v1/items").body["items"].array?.first?["needs_completion"] == .bool(false))
        #expect(try agent.items().first?["folder"] == before.first?["folder"])
        #expect(try agent.contents(alias).contains("打开完整内容"))
        #expect(try agent.rawData(alias)["merged_into"].string == before.first?["folder"]?.text)
        #expect(try agent.items().first?["read_state"] == .text("read"))
        // 防：合并掉的那条标过星，合并后星标丢了
        #expect(try agent.rows("SELECT starred FROM items") == [[.integer(1)]])
        // 防：合并掉的那条放进过分类，合并后不在那个分类里了
        #expect(try agent.rows("SELECT item_categories.item_id = items.id FROM item_categories, items WHERE category_id = 1") == [[.integer(1)]])
        // 防：合并掉的那条用户改过原因，合并后又成了 AI 猜的
        #expect(try agent.rows("SELECT reason_id FROM item_reasons") == [[.integer(3)]])
        #expect(try agent.rows("SELECT COUNT(*) FROM reason_touches JOIN items ON items.id = item_id") == [[.integer(1)]])
        let changed = try await agent.get("/v1/events?after=\(seq)&instance=\(instance)")
        #expect(changed.body["changed"].array == [.int(1), .int(2)])
        #expect(try await agent.get("/v1/items/lookup?ids=1,2").body["items"].array?.count == 1)
        #expect(try String(contentsOf: note, encoding: .utf8) == "备注不能丢")
        #expect(try await agent.agent.links.collect("https://x.com/reader/status/102", via: .inbox) == .saved(.alreadyCollected))
        #expect(try agent.rows("PRAGMA foreign_key_check").isEmpty)
    }

    @Test("已下载的单条后来合成整串：原图复用字节，额外文件保留；合的时候关着下载也照样复用（媒体下载第 01 张）", arguments: [true, false])
    func completedMedia(downloading: Bool) async throws {
        let remote = try FakeXServer.start()
        let images = try FakeImageServer.start()
        defer { remote.stop(); images.stop() }
        let photo = images.url("/photo/1600x900.jpg")
        let entity: JSONValue = .object(["type": .string("photo"), "url": .string(photo), "width": .int(1600), "height": .int(900)])
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        for id in ["100", "102"] {  // 手机先各存一条（FxTwitter 只回这一条自己），各带一张同样的图
            let one = FakeXServer.tweet(id, text: "先收的\(id)").setting(["media"], .object(["all": .array([entity])]))
            remote.reply("/2/conversation/\(id)", FakeXServer.conversation([one]))
            _ = try await agent.agent.links.collect("https://x.com/tester/status/\(id)", via: .inbox)
            await agent.downloaded()
        }
        let before = try agent.items()
        let original = agent.library.appending(path: try #require(before.last?["folder"]?.text) + "/图片/1.webp")
        let bytes = try Data(contentsOf: original)
        let requests = images.requests("/photo/1600x900.jpg")
        if !downloading { try await agent.agent.library.setMediaDownload(.init(enabled: false, sources: ["x"])) }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [
            FakeTweets.tweet("100"), FakeTweets.tweet("102", replyTo: "100"),
        ]))
        await agent.downloaded()
        #expect(try agent.items().count == 1)
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try agent.tweetIds(folder) == ["100", "102"])
        #expect(try Data(contentsOf: agent.library.appending(path: folder + "/图片/2.webp")) == bytes)
        #expect(try Data(contentsOf: original) == bytes)
        #expect(images.requests("/photo/1600x900.jpg") == requests)
        // 防：关着下载时合并，本地明明有，核心库和 内容.md 却指向原网站
        #expect(try agent.rows("SELECT DISTINCT state FROM files") == [[.text("done")]])
        #expect(!(try agent.contents(folder)).contains(photo))
    }

    @Test("手机先存了一条回复（FxTwitter 只回了它自己），插件后来交整串，在原目录扩成整串") func singleReply() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        remote.reply("/2/conversation/102", FakeXServer.conversation([FakeXServer.tweet("102", handle: "reader", text: "先收的回复")]))
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        _ = try await agent.agent.links.collect("https://x.com/reader/status/102", via: .inbox)
        let before = try #require(try agent.items().first)
        let reply = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [
            FakeTweets.tweet("100"), FakeTweets.tweet("102", handle: "reader", replyTo: "100"),
        ]))
        #expect(reply.body["status"].string == "updated")
        #expect(try agent.items().count == 1)
        #expect(try agent.items().first?["source_id"] == .text("100"))
        #expect(try agent.items().first?["folder"] == before["folder"])
        #expect(try agent.tweetIds(try #require(before["folder"]?.text)) == ["100", "102"])
    }
}
