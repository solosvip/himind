import Foundation
import Shared
import Testing
@testable import Agent

@Suite struct XLinkCollectionTests {
    @Test("拿不全的评论链接进收件箱、不存；插件存下整段对话时，名单按整串里的每一条划掉（公众号这条线第 17 张）") func waitingReply() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        #expect(try await agent.agent.links.collect("https://x.com/reader/status/102", via: .telegram) == .waiting)
        #expect(try await agent.get("/v1/items").body["total"].int == 0, "防：拿不全的又存成只有链接的半截")
        let waiting = try await agent.get(PhoneAPI.waiting).body["links"].array ?? []
        #expect(waiting.map { [$0["source"].string, $0["url"].string, $0["via"].string] } == [["x", "https://x.com/reader/status/102", "telegram"]])
        let reply = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [
            FakeTweets.tweet("100", text: "对话的第一条"),
            FakeTweets.tweet("102", handle: "reader", replyTo: "100"),
        ]))
        #expect(reply.body["status"].string == "accepted")
        #expect(try await agent.get(PhoneAPI.waiting).body["links"].array?.isEmpty == true, "防：存的是整串的第一条，名单里的评论划不掉")
        #expect(try await agent.agent.links.collect("https://x.com/reader/status/102", via: .inbox) == .saved(.alreadyCollected))
        #expect(try await agent.get("/v1/items").body["total"].int == 1)
    }

    @Test("免费接口的配图、动图、引用、评论和头像共用图片流水线，原文保留") func media() async throws {
        let remote = try FakeXServer.start()
        let images = try FakeImageServer.start()
        defer { remote.stop(); images.stop() }
        let photo: JSONValue = .object(["type": .string("photo"), "url": .string(images.url("/photo/1600x900.jpg")),
                                        "width": .int(1600), "height": .int(900)])
        let gif: JSONValue = .object(["type": .string("gif"), "url": .string(images.url("/clip.mp4")),
                                      "width": .int(720), "height": .int(480)])
        let quote = FakeXServer.tweet("90", handle: "quoted", text: "引用的正文")
            .setting(["media"], .object(["photos": .array([photo])]))
        let root = FakeXServer.tweet("100").setting(["media"], .object(["all": .array([photo, gif])]))
            .setting(["quote"], quote).setting(["author", "avatar_url"], .string(images.url("/photo/200x200.jpg")))
            .setting(["views"], .int(410000))
        let comment = FakeXServer.tweet("102", handle: "reader", text: "带图的评论", replyTo: "100")
            .setting(["media"], .object(["all": .array([photo])]))
        remote.reply("/2/conversation/100", FakeXServer.conversation([root], replies: [comment]))
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        _ = try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox)
        let item = try #require(try await agent.get("/v1/items").body["items"].array?.first)
        let media = try #require(item["media"].array)
        #expect(media.map { $0["width"].int } == [1600, 720])
        #expect(media.map { $0["height"].int } == [900, 480])
        #expect(media.map { $0["kind"].string } == ["image", "clip"], "列表只取根帖自身，不混入引用和评论的图")
        #expect(item["stats"] == .object(["likes": .int(3), "reposts": .int(2), "replies": .int(4), "views": .int(410000)]))
        #expect(item["needs_completion"] == .bool(false))
        await agent.downloaded()
        let ready = try #require(try await agent.get("/v1/items").body["items"].array?.first)
        #expect(try await agent.get("/v1/items/lookup?ids=1").body["items"].array?.first == ready)
        let folder = "收藏/X/@tester/2026-10-22 手机收来的推文"
        let contents = try agent.contents(folder)
        #expect(contents.contains("引用的正文"))
        for file in ["1.webp", "2.mp4", "3.webp", "4.webp"] {
            #expect(contents.contains("图片/\(file)"))
            #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: folder + "/图片/" + file).path))
        }
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: "收藏/X/.头像/u-tester.webp").path))
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: "缓存/缩略图/1/1.webp").path))
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: "缓存/缩略图/1/3.webp").path))
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "缓存/缩略图/1/4.webp").path))
        #expect(try agent.rawData(folder)["tweets"].array?.first?["_himind_remote"]["data"] == root)
    }

    @Test("FxTwitter 拿不到：不存、不再去问嵌入接口，进收件箱；再发一次不重复记；插件存了就划掉（公众号这条线第 17 张）") func waitingThenPlugin() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        let url = "https://x.com/i/status/100"
        #expect(try await agent.agent.links.collect(url, via: .inbox) == .waiting)
        #expect(try await agent.agent.links.collect("https://x.com/tester/status/100?s=20", via: .telegram) == .waiting)
        #expect(remote.requests.map(\.path) == ["/2/conversation/100", "/2/conversation/100"], "防：还去问嵌入接口，拿回单条又当成整条存")
        #expect(try agent.items().isEmpty)
        let waiting = try await agent.get(PhoneAPI.waiting).body["links"].array ?? []
        #expect(waiting.map { $0["url"].string } == [url], "防：同一条推文换个写法又记一行")

        let reply = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100", text: "电脑上存的全文")]))
        #expect(reply.body["status"].string == "accepted")
        #expect(try await agent.get(PhoneAPI.waiting).body["links"].array?.isEmpty == true)
        #expect(try agent.items().count == 1)
    }

    @Test("评论只拿前 3 页；游标完整传递") func threePages() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let root = FakeXServer.tweet("100")
        let replies = (200..<300).map { FakeXServer.tweet(String($0), handle: "reader", text: "评论\($0 - 199)", replyTo: "100") }
        remote.reply("/2/conversation/100", FakeXServer.conversation([root], replies: Array(replies[0..<35]), cursor: "second +/&="))
        remote.reply("/2/conversation/100", cursor: "second +/&=", FakeXServer.conversation([], replies: Array(replies[35..<70]), cursor: "third"))
        remote.reply("/2/conversation/100", cursor: "third", FakeXServer.conversation([], replies: Array(replies[70..<100]), cursor: "fourth"))
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        #expect(try await agent.agent.links.collect("https://twitter.com/tester/status/100", via: .inbox) == .saved(.accepted))
        let folder = "收藏/X/@tester/2026-10-22 手机收来的推文"
        #expect(try agent.tweetIds(folder).count == 101)
        #expect(try agent.contents(folder).contains("评论100"))
        #expect(remote.requests.map { $0.query["cursor"] } == [nil, "second +/&=", "third"])
    }

    @Test("只有链接：FxTwitter 的整串和评论照插件的文件夹规矩保存") func conversation() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        remote.reply("/2/conversation/100", FakeXServer.conversation([
            FakeXServer.tweet("100"), FakeXServer.tweet("101", text: "作者接着说", replyTo: "100"),
        ], replies: [FakeXServer.tweet("102", handle: "reader", text: "读者的评论", replyTo: "100")]))
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }

        let result = try await agent.agent.links.collect("https://x.com/tester/status/100?s=20", via: .inbox)
        #expect(result == .saved(.accepted))
        let page = try await agent.get("/v1/items?source=x")
        let item = try #require(page.body["items"].array?.first)
        #expect(item["lead"].string == "手机收来的推文")
        #expect(item["needs_completion"] == .bool(false))
        let folder = "收藏/X/@tester/2026-10-22 手机收来的推文"
        #expect(try agent.tweetIds(folder) == ["100", "101", "102"])
        let contents = try agent.contents(folder)
        #expect(contents.contains("作者接着说"))
        #expect(contents.contains("读者的评论"))
        #expect(remote.requests.map(\.path) == ["/2/conversation/100"])
    }
}
