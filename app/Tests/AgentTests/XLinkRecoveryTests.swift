import Foundation
import Shared
import Testing
@testable import Agent

@Suite struct XLinkRecoveryTests {
    @Test("重启后收件箱里的推文还在；接口恢复后再交同一链接就存下、从收件箱划掉（公众号这条线第 17 张）") func restart() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let first = try await TestAgent.start(linkEndpoints: remote.endpoints)
        #expect(try await first.agent.links.collect("https://x.com/tester/status/100", via: .inbox) == .waiting)
        first.stop(keepLibrary: true)
        let restarted = try await TestAgent.start(library: first.library, linkEndpoints: remote.endpoints)
        defer { restarted.stop() }
        #expect(try await restarted.get(PhoneAPI.waiting).body["links"].array?.count == 1)
        remote.reply("/2/conversation/100", FakeXServer.conversation([FakeXServer.tweet("100")]))
        #expect(try await restarted.agent.links.collect("https://x.com/tester/status/100", via: .telegram) == .saved(.accepted))
        #expect(try await restarted.get(PhoneAPI.waiting).body["links"].array?.isEmpty == true, "防：存下了，收件箱里还挂着")
        #expect(try restarted.items().count == 1)
        #expect(try restarted.contents("收藏/X/@tester/2026-10-22 手机收来的推文").contains("手机收来的推文"))
    }

    @Test("后续评论页失败或重复游标，已拿到的内容留下且不继续循环", arguments: [false, true])
    func partialPage(repeats: Bool) async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let root = FakeXServer.tweet("100")
        let reply = FakeXServer.tweet("102", handle: "reader", text: "已拿到的评论", replyTo: "100")
        remote.reply("/2/conversation/100", FakeXServer.conversation([root], replies: [reply], cursor: "next"))
        if repeats { remote.reply("/2/conversation/100", cursor: "next", FakeXServer.conversation([], replies: [reply], cursor: "next")) }
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        #expect(try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox) == .saved(.accepted))
        let folder = "收藏/X/@tester/2026-10-22 手机收来的推文"
        #expect(try agent.tweetIds(folder) == ["100", "102"])
        #expect(try agent.contents(folder).contains("已拿到的评论"))
        #expect(remote.requests.map(\.path) == ["/2/conversation/100", "/2/conversation/100"])
        if !repeats {
            let error = try #require(try agent.rawData(folder)["completion_errors"].array?.first)
            #expect(error["cursor"].string == "next")
            #expect(error["reason"].string?.contains("404") == true)
            remote.reply("/2/conversation/100", cursor: "next", FakeXServer.conversation([], replies: [
                FakeXServer.tweet("103", handle: "reader", text: "重试补来的评论", replyTo: "100"),
            ]))
            #expect(try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox) == .saved(.updated))
            #expect(try agent.contents(folder).contains("重试补来的评论"))
            #expect(try agent.rawData(folder)["completion_errors"] == .array([]))
        }
    }

    @Test("FxTwitter 回了不完整的内容，不能当成拿到原帖：不存，进收件箱", arguments: [JSONValue.object(["code": .int(404)]), FakeXServer.conversation([FakeXServer.tweet("999")])])
    func missingOriginal(response: JSONValue) async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        remote.reply("/2/conversation/100", response)
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        #expect(try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox) == .waiting)
        #expect(try agent.items().isEmpty)
        #expect(remote.requests.map(\.path) == ["/2/conversation/100"])
    }

    @Test("无效链接不请求接口，也不落收藏", arguments: [
        "http://x.com/tester/status/100", "https://x.com.evil.example/tester/status/100",
        "https://user@x.com/tester/status/100", "https://x.com:1234/tester/status/100",
        "https://x.com/tester", "https://x.com/tester/status/0", "https://x.com/tester/status/abc",
        "https://x.com/tester/status/18446744073709551616",
    ]) func invalid(url: String) async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        await #expect(throws: Rejection.self) { try await agent.agent.links.collect(url, via: .inbox) }
        #expect(remote.requests.isEmpty)
        #expect(try agent.items().isEmpty)
    }

    @Test("网络等待时插件已经存好：晚到的「拿不全」不进收件箱（公众号这条线第 17 张）") func lateWaiting() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [
            FakeTweets.tweet("100"), FakeTweets.tweet("102", handle: "reader", replyTo: "100"),
        ]))
        let waiting = WaitingLinks(library: agent.agent.library)
        #expect(try await waiting.record([.x(try XLink("https://x.com/reader/status/102"))], via: .inbox) == [.saved])
        #expect(try await agent.get(PhoneAPI.waiting).body["links"].array?.isEmpty == true)
        #expect(try await agent.get("/v1/items").body["total"].int == 1)
    }
}
