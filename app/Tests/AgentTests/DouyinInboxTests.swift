import Foundation
import Shared
import Testing
@testable import Agent

// 手机发来的抖音链接（抖音这条线第 05 张）：iPhone 收件箱、Telegram 发来的记进收件箱，后台不去取视频；
// App 里「分享 → 复制链接」给的短链接先问一回跳到哪（只看去处），记作品页和作品编号；插件存下那一条（按作品编号）就划掉。
// 防：抖音链接还只算「别的网站」、夹在一段话里认不出、短链接存了划不掉、作品页和浮层的地址记两回、存过的又进名单、图文作品不认或记成作品页。
@Suite struct DouyinInboxTests {
    typealias F = FakeDouyin
    /// App 里复制出来的那一段话：链接夹在中间
    static let shareText = "7.94 复制打开抖音，看看【虚构的露营博主的作品】虚构的山里露营 # 露营 https://v.douyin.com/AbC12dE/ yGi:/ 02/26 d@N.Wm"
    /// 短链接跳过去的那一页（App 的分享页）
    static let jumped = "https://www.iesdouyin.com/share/video/\(F.awemeId)/?region=CN&mid=7300000000000000009&u_code=fake&did=1&iid=2&with_sec_did=1"
    static let page = "https://www.douyin.com/video/\(F.awemeId)"

    @Test("认哪些抖音链接：作品页、浮层（modal_id）、App 的分享页都记成作品页，图文作品的记成图文页；短链接去掉问号后面的；夹在一段话里认得出；别的不认")
    func links() throws {
        let share = try #require(DouyinLink(Self.jumped))
        #expect(share.url == Self.page && share.aweme == F.awemeId, "作品编号和插件交来的一样")
        #expect(DouyinLink("http://www.douyin.com/video/\(F.awemeId)?previous_page=app_code_link") == share, "作品页去掉问号后面的")
        #expect(DouyinLink("https://www.douyin.com/user/MS4wLjAB?modal_id=\(F.awemeId)&vid=1") == share, "网页里点开的浮层也认")
        #expect(DouyinLink("https://www.douyin.com/discover?modal_id=\(F.awemeId)") == share)
        let short = try #require(DouyinLink("https://v.douyin.com/AbC12dE/?from=share，复制此链接"))
        #expect(short.url == "https://v.douyin.com/AbC12dE/" && short.isShort, "短链接要跳一回才知道是哪条")
        #expect(DouyinLink("https://v.douyin.com/AbC12dE") == short, "末尾没有斜杠也认、记成同一个")
        let note = try #require(DouyinLink("https://www.douyin.com/note/\(F.photoId)?previous_page=app_code_link"))
        #expect(note.url == "https://www.douyin.com/note/\(F.photoId)" && note.aweme == F.photoId, "图文作品记成图文页（第 06 张）")
        #expect(DouyinLink("https://www.iesdouyin.com/share/note/\(F.photoId)/?region=CN") == note, "App 分享页的图文作品也认")
        for other in ["https://www.douyin.com/note/abc", "https://www.douyin.com/user/MS4wLjAB", "https://www.douyin.com/video/abc",
                      "https://www.douyin.com/video/123", "https://www.douyin.com.example.com/video/\(F.awemeId)", "https://v.douyin.com/",
                      "https://v.douyin.com/a/b/", "https://me@www.douyin.com/video/\(F.awemeId)", "ftp://www.douyin.com/video/\(F.awemeId)",
                      "https://www.iesdouyin.com/share/live/\(F.awemeId)/", "https://xhslink.com/a/AbCdEf123"] {
            #expect(DouyinLink(other) == nil, "\(other)")
        }
        let found = LinkText.find(in: Self.shareText + "\n" + Self.page + " https://x.com/alice/status/100")
        #expect(found.douyin == [short, share] && found.x == ["https://x.com/alice/status/100"] && found.other.isEmpty,
                "防：夹在 App 分享的那段话里认不出、算成别的网站")
    }

    @Test("收件箱：短链接先问到是哪条，记作品页，当场从列表里删掉、不取视频；浮层的地址又发来不记两回；插件存下就划掉；存过的不再进")
    func inbox() async throws {
        let short = try FakeShortLinks.start()
        short.jump("/AbC12dE", to: Self.jumped)
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)

        phone.put(Self.shareText)
        try await PhoneInboxTests.waitUntil { try await XhsInboxTests.list(agent).count == 1 }
        let listed = try #require(try await XhsInboxTests.list(agent).first)
        #expect(listed["url"].string == Self.page && listed["source"].string == "douyin" && listed["via"].string == "inbox")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(short.asked == ["/AbC12dE"], "只问短链接跳到哪，问一回（假服务收到的路径不带末尾的斜杠）")
        #expect(try agent.items().isEmpty, "后台不去取视频")

        phone.put("https://www.douyin.com/discover?modal_id=\(F.awemeId)")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await XhsInboxTests.list(agent).count == 1, "同一条换个地址：按作品编号认出名单里有了，不记两回")

        // 在 Chrome 里打开、插件存下：作品编号对得上
        #expect(try await agent.post("/v1/collect", F.collect()).status == 200)
        #expect(try await XhsInboxTests.list(agent).isEmpty)

        phone.put(Self.shareText)
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await XhsInboxTests.list(agent).isEmpty, "存过的再发来不进名单")
    }

    @Test("短链接问不到：照短链接记进收件箱，打开照样能看；插件只问「存过没有」时这一条早就存下了：按作品编号划掉，别的来源同一个编号不划")
    func unresolvedAndSeen() async throws {
        let short = try FakeShortLinks.start()
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)

        phone.put("https://v.douyin.com/Gone99/")
        try await PhoneInboxTests.waitUntil { try await XhsInboxTests.list(agent).count == 1 }
        #expect(try await XhsInboxTests.list(agent).first?["url"].string == "https://v.douyin.com/Gone99/")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }

        let waiting = WaitingLinks(library: agent.agent.library)
        _ = try await waiting.record(douyin: [try #require(DouyinLink(Self.page))], via: .telegram)
        #expect(try await XhsInboxTests.list(agent).count == 2)
        await waiting.seen(.xhs, articles: [F.awemeId], pageURL: nil)
        #expect(try await XhsInboxTests.list(agent).count == 2)
        await waiting.seen(.douyin, articles: [F.awemeId], pageURL: nil)
        #expect(try await XhsInboxTests.list(agent).map(\.["url"].string) == ["https://v.douyin.com/Gone99/"], "问不到的短链接只能手动移出")
    }

    @Test("Telegram 发来抖音 App 分享的那段话：记进收件箱，回「回电脑在 himind 里打开就能存」；存下以后再发来回「已经存过了」；说明里写了抖音怎么发")
    func telegram() async throws {
        let fake = try FakeTelegram.start()
        let short = try FakeShortLinks.start()
        short.jump("/AbC12dE", to: Self.jumped)
        let agent = try await TestAgent.start(shortLinks: short.endpoints, telegramBase: fake.base)
        defer { agent.stop(); fake.stop(); short.stop() }
        _ = try await TelegramBotTests.connect(agent, FakeTelegram.token)
        fake.send(from: 42, username: "me", text: "/start")
        try await PhoneInboxTests.waitUntil { fake.said.count == 1 }
        #expect(TelegramText.howTo.contains("抖音视频") && TelegramText.unsupported.contains("抖音视频"))

        fake.send(from: 42, text: Self.shareText)
        try await PhoneInboxTests.waitUntil { fake.said.count == 2 }
        #expect(fake.said[1].text == TelegramText.wechatListed)
        #expect(try await XhsInboxTests.list(agent).first?["via"].string == "telegram")

        #expect(try await agent.post("/v1/collect", F.collect()).status == 200)
        fake.send(from: 42, text: Self.shareText)
        try await PhoneInboxTests.waitUntil { fake.said.count == 3 }
        #expect(fake.said[2].text == "这条抖音视频已经存过了")
    }
}
