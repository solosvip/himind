import Foundation
import Testing
@testable import Agent

@Suite struct ListPresentationTests {
    @Test("长文动图或视频封面的原始尺寸在下载前就给列表", arguments: ["ApiGif", "ApiVideo"])
    func articleCover(kind: String) async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let cover: JSONValue = .object([
            "__typename": .string(kind), "original_info": .object(["width": .int(1280), "height": .int(720)]),
            "variants": .array([.object(["content_type": .string("video/mp4"), "url": .string("https://images.example/clip.mp4")])]),
            "preview_image": .object(["original_img_url": .string("https://images.example/poster.jpg")]),
        ])
        let article: JSONValue = .object(["title": .string("虚构长文"), "cover_media": .object(["media_info": cover])])
        let tweet = FakeTweets.tweet("100").setting(["article", "article_results", "result"], article)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        let media = try #require(try await agent.get("/v1/items").body["items"].array?.first?["media"].array?.first)
        // 视频的封面写 video（媒体下载第 03 张：列表画播放标记，拿不到写「原视频已不可访问」）
        #expect(media["kind"].string == (kind == "ApiGif" ? "clip" : "video"))
        #expect(media["width"].int == 1280 && media["height"].int == 720)
    }

    @Test("列表和按编号再要都给作者、原始尺寸及保存时互动数，下载未完成也能排版")
    func metadata() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        var tweet = FakeTweets.tweet("100", name: "工具箱阿木", media: .photos(5))
        let photos = try #require(tweet["legacy"]["extended_entities"]["media"].array).enumerated().map { n, value in
            value.setting(["original_info"], .object(["width": .int(Int64(1200 + n)), "height": .int(800)]))
        }
        tweet = tweet.setting(["legacy", "extended_entities", "media"], .array(photos))
            .setting(["legacy", "reply_count"], .int(128)).setting(["legacy", "retweet_count"], .int(860))
            .setting(["legacy", "favorite_count"], .int(5400)).setting(["views"], .object(["count": .string("410000")]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        let item = try #require(try await agent.get("/v1/items").body["items"].array?.first)
        #expect(item["author_name"].string == "工具箱阿木")
        #expect(item["avatar"] == .null)
        let media = try #require(item["media"].array)
        #expect(media.count == 5)
        #expect(media.map { $0["kind"].string } == Array(repeating: "image", count: 5))
        #expect(media.map { $0["width"].int } == [1200, 1201, 1202, 1203, 1204])
        #expect(media.allSatisfy { $0["height"].int == 800 && $0["thumb"] == .null })
        #expect(item["stats"] == .object(["replies": .int(128), "reposts": .int(860), "likes": .int(5400), "views": .int(410000)]))
        #expect(try await agent.get("/v1/items/lookup?ids=1").body["items"].array?.first == item)
    }

    @Test("无显示名退回账号；缺一项计数是 null，全不知是 null；引用配图不冒充主帖配图")
    func missingFields() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let quote = FakeTweets.tweet("99", media: .photos(1))
        let tweet = FakeTweets.tweet("100").setting(["legacy", "favorite_count"], nil)
            .setting(["quoted_status_result"], .object(["result": quote]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        let item = try #require(try await agent.get("/v1/items").body["items"].array?.first)
        #expect(item["author_name"].string == "tester")
        #expect(item["media"] == .array([]))
        #expect(item["stats"] == .null)
        let changed = tweet.setting(["legacy", "favorite_count"], .int(0))
        _ = try await agent.post("/v1/collect", FakeTweets.collect("refresh", root: "100", [changed]))
        let stats = try #require(try await agent.get("/v1/items").body["items"].array?.first?["stats"])
        #expect(stats == .object(["likes": .int(0), "replies": .null, "reposts": .null, "views": .null]))
    }
}
