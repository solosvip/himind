import Foundation
import Shared
import Testing
@testable import Agent

/// 只有链接、himind 自己去拿的推文（手机、Telegram 存来的）：作者页的资料卡和插件存的一样有简介（待定第 141 张）。
/// 简介照最近存的那条的原始数据现读、不另存，以前手机存的不用补，读法改了就有。
@Suite struct XLinkBioTests {
    @Test("手机存来的：资料卡有简介，t.co 换回原链接、&amp; 还原；接口没给简介的照旧没有") func bio() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        let raw: JSONValue = .object([
            "text": .string("每天分享一个免费工具 https://t.co/abc123 &amp; 更多"),
            "facets": .array([.object([
                "type": .string("url"), "indices": .array([.int(11), .int(34)]), "original": .string("https://t.co/abc123"),
                "replacement": .string("https://amu.tools"), "display": .string("amu.tools"),
            ])]),
        ])
        // 接口另给的 description 是改写过的，不该读它
        let tweet = FakeXServer.tweet("100", handle: "amu_tools")
            .setting(["author", "raw_description"], raw)
            .setting(["author", "description"], .string("每天分享一个免费工具 [amu.tools](https://amu.tools) & 更多"))
        remote.reply("/2/conversation/100", FakeXServer.conversation([tweet]))
        _ = try await agent.agent.links.collect("https://x.com/amu_tools/status/100", via: .inbox)
        let profile = try await agent.get("\(AuthorAPI.profile)?source=x&id=u-amu_tools")
        #expect(profile.status == 200)
        #expect(profile.body["bio"].string == "每天分享一个免费工具 https://amu.tools & 更多")

        remote.reply("/2/conversation/200", FakeXServer.conversation([FakeXServer.tweet("200", handle: "quiet")]))
        _ = try await agent.agent.links.collect("https://x.com/quiet/status/200", via: .inbox)
        let quiet = try await agent.get("\(AuthorAPI.profile)?source=x&id=u-quiet")
        #expect(quiet.status == 200)
        #expect(quiet.body["bio"] == .null || quiet.body["bio"].string == nil)
    }
}
