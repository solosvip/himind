import Foundation
import Shared
import Testing
@testable import Agent

/// 只有链接、himind 自己去拿的推文（手机、Telegram 存来的）和插件存的一样出「翻译」。
/// 2026-12-14 用户说「详情里的翻译功能怎么没了」：接口给了语言，读的时候只认插件那种写法，外文全都不出。
@Suite struct XLinkTranslateTests {
    private func root(_ remote: FakeXServer) async throws -> ItemDetail.Detail {
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        _ = try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox)
        return try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data)
    }

    @Test("外文的出「翻译」：第一条、它引用的、别人的评论；中文的、只有表情的不出") func conversation() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        func tweet(_ id: String, _ text: String, _ lang: String, replyTo: String? = nil) -> JSONValue {
            FakeXServer.tweet(id, handle: replyTo == nil ? "tester" : "reader", text: text, replyTo: replyTo).setting(["lang"], .string(lang))
        }
        remote.reply("/2/conversation/100", FakeXServer.conversation(
            [tweet("100", "Read the docs first", "en").setting(["quote"], tweet("90", "まず読む", "ja"))],
            replies: [tweet("101", "So true", "en", replyTo: "100"), tweet("102", "说得对", "zh", replyTo: "100"), tweet("103", "👍", "qme", replyTo: "100")]
        ))
        let detail = try await root(remote)
        #expect(detail.root.translatable == true)
        #expect(detail.root.quote.first?.translatable == true)
        #expect(detail.comments.map(\.post.translatable) == [true, nil, nil])
    }
}
