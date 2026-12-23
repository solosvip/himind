import Foundation
import Shared
import Testing
@testable import Agent

@Suite struct ListSampleTests {
    @Test("真收件后的列表和 lookup 照三方共用样例：有头像和两图、缺省值两种") func replies() async throws {
        #expect(Bool(false))
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let sample = try JSONValue.parse(Data(contentsOf: file))
        func reserve(_ id: Int) throws {
            try agent.sql("""
                INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead)
                VALUES (\(id), 'x', 'dummy-\(id)', 'https://x.com/dummy/status/0', 'dummy', 'dummy', '2020-01-01T00:00:00Z',
                        '2020-01-01T00:00:00Z', '2020-01-01T00:00:00Z', '收藏/样例占位\(id)', '')
                """)
        }
        try reserve(6)
        let tweet = ListFixtures.tweet("1", handle: "amu_tools", name: "工具箱阿木", avatar: images.url("/photo/200x200.jpg"), media: [
            ListFixtures.photo(images.url("/photo/1200x800.jpg"), width: 1200, height: 800),
            ListFixtures.gif(images.url("/page.mp4"), width: 720, height: 720),
        ]).setting(["legacy", "user_id_str"], .string("123456"))
            .setting(["core", "user_results", "result", "rest_id"], .string("123456"))
            .setting(["legacy", "full_text"], .string("第一行\n第二行"))
            .setting(["legacy", "reply_count"], .int(128)).setting(["legacy", "retweet_count"], .int(860))
            .setting(["legacy", "favorite_count"], .int(5400)).setting(["views", "count"], .string("410000"))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "1", [tweet]))
        await agent.downloaded()
        try reserve(8)
        clock.advance(hours: -24)
        let plain = FakeTweets.tweet("2", handle: "quiet", text: "没有配图的旧收藏").setting(["legacy", "favorite_count"], nil)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "2", [plain]))
        _ = try await agent.send("POST", MarkAPI.mark, body: Data(#"{"ids":[7],"read":true,"starred":true}"#.utf8), origin: nil)
        // 样例里第 7 条在「生图提示词」（2）里
        for name in ["AI 工具", "生图提示词"] { _ = try await agent.send("POST", CategoryAPI.categories, body: Data(#"{"name":"\#(name)"}"#.utf8), origin: nil) }
        _ = try await agent.send("POST", CategoryAPI.file, body: Data(#"{"ids":[7],"category":2,"add":true}"#.utf8), origin: nil)
        let actual = try #require(try await agent.get("/v1/items/lookup?ids=7,9").body["items"].array)
        var expected = try #require(sample["lookup"]["items"].array)
        // 版本由真实落盘产生，样例用固定版本；其余字段一字不差。
        expected[0] = expected[0].setting(["avatar"], .string(try #require(actual[0]["avatar"].string)))
            .setting(["media"], .array([
                expected[0]["media"].array![0].setting(["thumb"], .string(try #require(actual[0]["media"].array?.first?["thumb"].string))),
                expected[0]["media"].array![1],
            ]))
        #expect(actual == expected)
        let page = try #require(try await agent.get("/v1/items?limit=2").body["items"].array)
        #expect(page == actual)
    }
}
