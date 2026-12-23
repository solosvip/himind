import Foundation
import Shared
import Testing
@testable import Agent

@Suite struct XLinkRetryTests {
    @Test("迟到的整串也不能覆盖合并对象里较新的插件内容", arguments: [false, true])
    func mergedItemWhileWaiting(replyLink: Bool) async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        // 手机发来的是评论的链接：插件早先只存了对话的第一条
        if replyLink { _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100")])) }
        let linkId = replyLink ? "102" : "100"
        let changedId = replyLink ? "100" : "102"
        let path = "/2/conversation/\(linkId)"
        remote.reply(path, FakeXServer.conversation([FakeXServer.tweet("100", text: "旧根帖")], replies: [
            FakeXServer.tweet("102", handle: "reader", text: "旧回复", replyTo: "100"),
        ]))
        remote.hold(path)
        let pending = Task { try await agent.agent.links.collect("https://x.com/i/status/\(linkId)", via: .inbox) }
        defer { pending.cancel(); remote.release(path) }
        try await waitForRequest(remote, after: 0)
        let newer = FakeTweets.tweet(changedId, text: "合并对象的新正文").setting(["legacy", "favorite_count"], .int(99))
        _ = try await agent.post("/v1/collect", FakeTweets.collect("refresh", root: changedId, [newer]))
        remote.release(path)

        #expect(try await pending.value == .saved(.alreadyCollected))
        let item = try #require(try agent.items().first { $0["source_id"] == .text(changedId) })
        let folder = try #require(item["folder"]?.text)
        let raw = try agent.rawData(folder)
        #expect(raw["tweets"].array?.first?["legacy"]["full_text"].string == "合并对象的新正文")
        #expect(raw["tweets"].array?.first?["legacy"]["favorite_count"].int == 99)
        #expect(try agent.contents(folder).contains("合并对象的新正文"))
    }

    @Test("网络等候期间保存无关收藏，不会挡住这次链接收件")
    func unrelatedItemWhileWaiting() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        remote.reply("/2/conversation/100", FakeXServer.conversation([FakeXServer.tweet("100")]))
        remote.hold("/2/conversation/100")
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        let pending = Task { try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox) }
        defer { pending.cancel(); remote.release("/2/conversation/100") }
        try await waitForRequest(remote, after: 0)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "999", [FakeTweets.tweet("999")]))
        remote.release("/2/conversation/100")
        #expect(try await pending.value == .saved(.accepted))
        #expect(Set(try agent.items().compactMap { $0["source_id"]?.text }) == Set(["100", "999"]))
    }

    @Test("评论重试等待网络时插件已刷新，迟到的链接结果不盖更新的内容")
    func refreshWhileWaiting() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        remote.reply("/2/conversation/100", FakeXServer.conversation([FakeXServer.tweet("100")], cursor: "next"))
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        _ = try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox)
        let folder = try #require(try agent.items().first?["folder"]?.text)

        remote.reply("/2/conversation/100", FakeXServer.conversation([FakeXServer.tweet("100", text: "网络开始时的旧正文")]))
        remote.hold("/2/conversation/100")
        let baseline = remote.requests.count
        let pending = Task { try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox) }
        defer { pending.cancel(); remote.release("/2/conversation/100") }
        try await waitForRequest(remote, after: baseline)
        let newer = FakeTweets.tweet("100", text: "插件更新后的正文").setting(["legacy", "favorite_count"], .int(99))
        _ = try await agent.post("/v1/collect", FakeTweets.collect("refresh", root: "100", [newer]))
        remote.release("/2/conversation/100")

        #expect(try await pending.value == .saved(.alreadyCollected))
        let raw = try agent.rawData(folder)
        #expect(raw["tweets"].array?.first?["legacy"]["full_text"].string == "插件更新后的正文")
        #expect(raw["tweets"].array?.first?["legacy"]["favorite_count"].int == 99)
        #expect(raw["completion_errors"].array?.count == 1)
        #expect(try agent.contents(folder).contains("插件更新后的正文"))
    }

    @Test("插件刷新保留尚未完成的评论重试，接口恢复后能接着补")
    func pluginRefreshPreservesRetry() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        remote.reply("/2/conversation/100", FakeXServer.conversation([FakeXServer.tweet("100")], cursor: "next"))
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        _ = try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox)
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try agent.rawData(folder)["completion_errors"].array?.count == 1)

        _ = try await agent.post("/v1/collect", FakeTweets.collect("refresh", root: "100", [FakeTweets.tweet("100")]))
        #expect(try agent.rawData(folder)["completion_errors"].array?.count == 1)
        remote.reply("/2/conversation/100", cursor: "next", FakeXServer.conversation([], replies: [
            FakeXServer.tweet("102", handle: "reader", text: "重试补来的评论", replyTo: "100"),
        ]))
        #expect(try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox) == .saved(.updated))
        #expect(try agent.contents(folder).contains("重试补来的评论"))
        #expect(try agent.rawData(folder)["completion_errors"] == .array([]))
    }

    @Test("重试评论时 FxTwitter 拿不到：原样留着、不进收件箱，接口恢复后接着补（公众号这条线第 17 张去掉了嵌入接口的单条回退）", arguments: ["100", "102"])
    func partialFallback(id: String) async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let initial = FakeXServer.conversation([FakeXServer.tweet("100")], replies: [
            FakeXServer.tweet("102", handle: "reader", replyTo: "100"),
        ], cursor: "next")
        remote.reply("/2/conversation/100", initial)
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        _ = try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox)
        let folder = try #require(try agent.items().first?["folder"]?.text)
        remote.reply("/2/conversation/\(id)", .object([:]), status: 404)
        #expect(try await agent.agent.links.collect("https://x.com/i/status/\(id)", via: .inbox) == .saved(.alreadyCollected))
        #expect(try await agent.get(PhoneAPI.waiting).body["links"].array?.isEmpty == true, "防：存过的推文只是评论没拿全，也进了收件箱")
        #expect(try agent.items().count == 1)
        #expect(try agent.items().first?["source_id"] == .text("100"))
        #expect(try agent.rawData(folder)["id"].string == "100")
        #expect(try agent.rawData(folder)["completion_errors"].array?.isEmpty == false)

        let complete = FakeXServer.conversation([FakeXServer.tweet("100")], replies: [
            FakeXServer.tweet("102", handle: "reader", replyTo: "100"),
            FakeXServer.tweet("103", handle: "reader", text: "后来补齐的评论", replyTo: "100"),
        ])
        remote.reply("/2/conversation/\(id)", complete)
        #expect(try await agent.agent.links.collect("https://x.com/i/status/\(id)", via: .inbox) == .saved(.updated))
        #expect(try agent.rawData(folder)["completion_errors"] == .array([]))
        #expect(try agent.contents(folder).contains("后来补齐的评论"))
    }

    @Test("插件先存整段，晚到的成员单条不把整段改成回复") func lateSingle() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [
            FakeTweets.tweet("100"), FakeTweets.tweet("102", handle: "reader", replyTo: "100"),
        ]))
        let single = try FakeTweets.capture(FakeTweets.collect(root: "102", [FakeTweets.tweet("102", handle: "reader")]))
        #expect(try await agent.agent.library.collect(single) == .alreadyCollected)
        #expect(try agent.items().first?["source_id"] == .text("100"))
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try agent.rawData(folder)["id"].string == "100")
    }

    private func waitForRequest(_ remote: FakeXServer, after count: Int) async throws {
        for _ in Patience() {
            if remote.requests.count > count { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(remote.requests.count > count, "链接请求应在插件刷新前进入本地假接口")
    }
}
