import Foundation
import Shared
import Testing
@testable import Agent

// 手机发来的小红书链接（小红书这条线第 05 张）：iPhone 收件箱、Telegram 发来的记进收件箱，后台不去取笔记；
// App 里「复制链接」给的短链接先问一回跳到哪（只看去处），记带分享凭证的长链接和笔记编号；插件存下那一篇（按笔记编号）就划掉。
// 防：小红书链接还只算「别的网站」、夹在一段话里认不出、短链接存了划不掉、同一篇不同凭证记两回、存过的又进名单、凭证里的 + 被当成空格。
@Suite struct XhsInboxTests {
    typealias F = FakeXhs
    /// App 里复制出来的那一段话：链接后面紧跟着中文逗号
    static let shareText = "38 虚构的博主发布了一篇小红书笔记，快来看吧！ 😆 Ab12Cd 😆 http://xhslink.com/a/AbCdEf123，复制本条信息，打开【小红书】App查看精彩内容！"
    /// 短链接跳过去的那个（App 分享的长链接，凭证里有要转义的字）
    static let jumped = "https://www.xiaohongshu.com/discovery/item/\(F.noteId)?app_platform=ios&app_version=9.10&share_from_user_hidden=true"
        + "&xsec_source=app_share&type=normal&xsec_token=CBfake%2Btoken%2F%3D&author_share=1&xhsshare=CopyLink&apptime=1797400000"
    static let kept = "https://www.xiaohongshu.com/discovery/item/\(F.noteId)?xsec_token=CBfake%2Btoken%2F%3D&xsec_source=app_share"

    static func list(_ agent: TestAgent) async throws -> [JSONValue] {
        try await agent.get(PhoneAPI.waiting, origin: nil).body["links"].array ?? []
    }

    @Test("认哪些小红书链接：长链接只留分享凭证那两项（+ / = 转义），短链接去掉问号后面的；夹在一段话里、后面紧跟中文也认得出；别的不认")
    func links() throws {
        let long = try #require(XhsLink(Self.jumped))
        #expect(long.url == Self.kept && long.note == F.noteId, "笔记编号和插件交来的一样")
        let explore = try #require(XhsLink("http://www.xiaohongshu.com/explore/\(F.noteId)#comments"))
        #expect(explore.url == "https://www.xiaohongshu.com/explore/\(F.noteId)" && explore.note == F.noteId, "没凭证的不加问号")
        let profile = "https://www.xiaohongshu.com/user/profile/\(F.userId)/\(F.noteId)?xsec_token=T&xsec_source=pc_user"
        #expect(XhsLink(profile)?.note == F.noteId && XhsLink(profile)?.url == profile, "作者主页里点开的也认")
        let short = try #require(XhsLink("http://xhslink.com/a/AbCdEf123?from=share，复制本条信息"))
        #expect(short.url == "https://xhslink.com/a/AbCdEf123" && short.isShort, "短链接要跳一回才知道是哪篇")
        for other in ["https://www.xiaohongshu.com/user/profile/5f0000000000000000000001", "https://www.xiaohongshu.com/explore",
                      "https://www.xiaohongshu.com/user/profile/me/\(F.noteId)", "https://www.xiaohongshu.com/a/b/c/\(F.noteId)",
                      "https://www.xiaohongshu.com/explore/6a00", "https://www.xiaohongshu.com.example.com/explore/\(F.noteId)",
                      "https://me@www.xiaohongshu.com/explore/\(F.noteId)", "ftp://www.xiaohongshu.com/explore/\(F.noteId)",
                      "https://xhslink.com/", "https://mp.weixin.qq.com/s/FakeShortLink01"] {
            #expect(XhsLink(other) == nil, "\(other)")
        }
        let found = LinkText.find(in: Self.shareText + "\n" + Self.jumped + " https://x.com/alice/status/100")
        #expect(found.xhs == [short, long] && found.x == ["https://x.com/alice/status/100"] && found.other.isEmpty,
                "防：夹在 App 分享的那段话里认不出、算成别的网站")
    }

    @Test("收件箱：短链接先问到是哪篇，记带凭证的长链接，当场从列表里删掉、不取笔记；同一篇换个凭证又发来不记两回；插件存下就划掉；存过的不再进")
    func inbox() async throws {
        let short = try FakeShortLinks.start()
        short.jump("/a/AbCdEf123", to: Self.jumped)
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)

        phone.put(Self.shareText)
        try await PhoneInboxTests.waitUntil { try await Self.list(agent).count == 1 }
        let listed = try #require(try await Self.list(agent).first)
        #expect(listed["url"].string == Self.kept && listed["source"].string == "xhs" && listed["via"].string == "inbox")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(short.asked == ["/a/AbCdEf123"], "只问短链接跳到哪，问一回")
        #expect(try agent.items().isEmpty, "后台不去取笔记")

        phone.put("https://www.xiaohongshu.com/explore/\(F.noteId)?xsec_token=OTHER&xsec_source=pc_share")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.list(agent).count == 1, "同一篇换个凭证：按笔记编号认出名单里有了，不记两回")
        #expect(short.asked.count == 1, "长链接不用问")

        // 在 Chrome 里打开、插件存下：笔记编号对得上
        #expect(try await agent.post("/v1/collect", F.collect()).status == 200)
        #expect(try await Self.list(agent).isEmpty)

        phone.put(Self.shareText)
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.list(agent).isEmpty, "存过的再发来不进名单")
    }

    @Test("短链接问不到（小红书说没有这一条、没网）：照短链接记进收件箱，打开照样能看")
    func unresolved() async throws {
        let short = try FakeShortLinks.start()
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)

        phone.put("http://xhslink.com/a/Gone99")
        try await PhoneInboxTests.waitUntil { try await Self.list(agent).count == 1 }
        #expect(try await Self.list(agent).first?["url"].string == "https://xhslink.com/a/Gone99")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
    }

    @Test("插件只问「存过没有」时这一篇早就存下了：名单里的划掉；别的来源同一个编号不划")
    func seen() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let waiting = WaitingLinks(library: agent.agent.library)
        _ = try await waiting.record([.xhs(try #require(XhsLink(Self.kept)))], via: .telegram)
        await waiting.seen(.wechat, articles: [F.noteId], pageURL: nil)
        #expect(try await Self.list(agent).count == 1)
        await waiting.seen(.xhs, articles: [F.noteId], pageURL: nil)
        #expect(try await Self.list(agent).isEmpty)
    }

    @Test("Telegram 发来小红书 App 分享的那段话：记进收件箱，回「回电脑在 himind 里打开就能存」；存下以后再发来回「已经存过了」")
    func telegram() async throws {
        let fake = try FakeTelegram.start()
        let short = try FakeShortLinks.start()
        short.jump("/a/AbCdEf123", to: Self.jumped)
        let agent = try await TestAgent.start(shortLinks: short.endpoints, telegramBase: fake.base)
        defer { agent.stop(); fake.stop(); short.stop() }
        _ = try await TelegramBotTests.connect(agent, FakeTelegram.token)
        fake.send(from: 42, username: "me", text: "/start")
        try await PhoneInboxTests.waitUntil { fake.said.count == 1 }

        fake.send(from: 42, text: Self.shareText)
        try await PhoneInboxTests.waitUntil { fake.said.count == 2 }
        #expect(fake.said[1].text == TelegramText.wechatListed)
        #expect(try await Self.list(agent).first?["via"].string == "telegram")

        #expect(try await agent.post("/v1/collect", F.collect()).status == 200)
        fake.send(from: 42, text: Self.shareText)
        try await PhoneInboxTests.waitUntil { fake.said.count == 3 }
        #expect(fake.said[2].text == "这篇小红书笔记已经存过了")
    }
}
