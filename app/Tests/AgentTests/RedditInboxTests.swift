import Foundation
import Shared
import Testing
@testable import Agent

// 手机发来的 Reddit 链接（Reddit这条线第 06 张）：iPhone 收件箱、Telegram 发来的记进收件箱，后台不去取帖子；
// 帖子页、短网址 redd.it 拿得到帖子编号，App「分享 → 复制链接」给的 /r/版块/s/一串 先问一回跳到哪（只看去处）；插件存下那一篇（按帖子编号）就划掉。
// 防：Reddit 链接还只算「别的网站」、夹在一段话里认不出、App 的短链接存了划不掉、同一篇换个地址记两回、存过的又进名单。
@Suite struct RedditInboxTests {
    typealias F = FakeReddit
    /// App 里复制出来的那一段（链接后面跟着字）
    static let shareText = "看看这篇 https://www.reddit.com/r/MadeUpModels/s/AbC12dEfG 挺有意思"
    /// 短链接跳过去的那一页：帖子页带分享的尾巴
    static let jumped = F.url + "?share_id=fakeShare01&utm_content=1&utm_medium=ios_app&utm_name=ioscss&utm_source=share&utm_term=1"
    static let page = "https://www.reddit.com/r/MadeUpModels/comments/\(F.postId)/"

    @Test("认哪些 Reddit 链接：帖子页（各种开头、带标题、连到一条评论的）、个人主页上发的、只写编号的、redd.it 短网址都记成帖子页；App 的短链接要问；别的不认")
    func links() throws {
        let post = try #require(RedditLink(Self.jumped))
        #expect(post.url == Self.page && post.post == F.postId, "帖子编号和插件交来的一样，分享的尾巴去掉")
        for same in ["https://reddit.com/r/MadeUpModels/comments/\(F.postId)", "https://old.reddit.com/r/MadeUpModels/comments/\(F.postId)/title/",
                     "https://m.reddit.com/r/MadeUpModels/comments/\(F.postId)/title/c9fake/?context=3",
                     "http://new.reddit.com/r/MadeUpModels/comments/\(F.postId.uppercased())/"] {
            #expect(RedditLink(same) == post, "\(same)")
        }
        #expect(RedditLink("https://www.reddit.com/user/made_up_maker/comments/\(F.postId)/x/")?.url
                == "https://www.reddit.com/user/made_up_maker/comments/\(F.postId)/")
        #expect(RedditLink("https://www.reddit.com/u/made_up_maker/comments/\(F.postId)/")?.post == F.postId)
        let bare = try #require(RedditLink("https://redd.it/\(F.postId)"))
        #expect(bare.url == "https://www.reddit.com/comments/\(F.postId)/" && bare.post == F.postId && !bare.isShort, "短网址里就有编号，不用问")
        #expect(RedditLink("https://www.reddit.com/comments/\(F.postId)/")?.post == F.postId)
        let short = try #require(RedditLink("https://www.reddit.com/r/MadeUpModels/s/AbC12dEfG?utm_source=share"))
        #expect(short.url == "https://www.reddit.com/r/MadeUpModels/s/AbC12dEfG" && short.isShort, "App 的短链接要跳一回才知道是哪篇")
        for other in ["https://www.reddit.com/r/MadeUpModels/", "https://www.reddit.com/user/made_up_maker/", "https://www.reddit.com/r/x/comments/",
                      "https://www.reddit.com/r/x/comments/a!b/", "https://www.reddit.com.example.com/r/x/comments/\(F.postId)/",
                      "https://me@www.reddit.com/r/x/comments/\(F.postId)/", "ftp://www.reddit.com/r/x/comments/\(F.postId)/", "https://redd.it/",
                      "https://i.redd.it/abc.png", "https://v.redd.it/abc", "https://www.reddit.com/r/x/s/", "https://v.douyin.com/AbC12dE/"] {
            #expect(RedditLink(other) == nil, "\(other)")
        }
        let found = LinkText.find(in: Self.shareText + "\n" + Self.page + " https://x.com/alice/status/100")
        #expect(found.reddit == [short, post] && found.x == ["https://x.com/alice/status/100"] && found.other.isEmpty,
                "防：Reddit 链接算成别的网站")
    }

    @Test("收件箱：App 的短链接先问到是哪篇，记帖子页，当场从列表里删掉、不取帖子；redd.it 又发来不记两回；插件存下就划掉；存过的不再进")
    func inbox() async throws {
        let short = try FakeShortLinks.start()
        short.jump("/r/MadeUpModels/s/AbC12dEfG", to: Self.jumped)
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)

        phone.put(Self.shareText)
        try await PhoneInboxTests.waitUntil { try await XhsInboxTests.list(agent).count == 1 }
        let listed = try #require(try await XhsInboxTests.list(agent).first)
        #expect(listed["url"].string == Self.page && listed["source"].string == "reddit" && listed["via"].string == "inbox")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(short.asked == ["/r/MadeUpModels/s/AbC12dEfG"], "只问短链接跳到哪，问一回")
        #expect(try agent.items().isEmpty, "后台不去取帖子")

        phone.put("https://redd.it/\(F.postId)")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await XhsInboxTests.list(agent).count == 1, "同一篇换个地址：按帖子编号认出名单里有了，不记两回")
        #expect(short.asked.count == 1, "redd.it 不用问")

        #expect(try await agent.post("/v1/collect", F.collect()).status == 200)
        #expect(try await XhsInboxTests.list(agent).isEmpty)

        phone.put(Self.page)
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await XhsInboxTests.list(agent).isEmpty, "存过的再发来不进名单")
    }

    @Test("短链接问不到：照短链接记进收件箱；插件只问「存过没有」时那一篇早就存下了：按帖子编号划掉，别的来源同一个编号不划")
    func unresolvedAndSeen() async throws {
        let short = try FakeShortLinks.start()
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)

        phone.put("https://www.reddit.com/r/MadeUpModels/s/Gone99zz")
        try await PhoneInboxTests.waitUntil { try await XhsInboxTests.list(agent).count == 1 }
        #expect(try await XhsInboxTests.list(agent).first?["url"].string == "https://www.reddit.com/r/MadeUpModels/s/Gone99zz")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }

        let waiting = WaitingLinks(library: agent.agent.library)
        _ = try await waiting.record(reddit: [try #require(RedditLink(Self.page))], via: .telegram)
        #expect(try await XhsInboxTests.list(agent).count == 2)
        await waiting.seen(.douyin, articles: [F.postId], pageURL: nil)
        #expect(try await XhsInboxTests.list(agent).count == 2)
        await waiting.seen(.reddit, articles: [F.postId], pageURL: nil)
        #expect(try await XhsInboxTests.list(agent).map(\.["url"].string) == ["https://www.reddit.com/r/MadeUpModels/s/Gone99zz"], "问不到的短链接只能手动移出")
    }

    @Test("Telegram 发来 Reddit 的链接：记进收件箱，回「回电脑在 himind 里打开就能存」；存下以后再发来回「已经存过了」；说明里写了 Reddit 怎么发")
    func telegram() async throws {
        let fake = try FakeTelegram.start()
        let short = try FakeShortLinks.start()
        short.jump("/r/MadeUpModels/s/AbC12dEfG", to: Self.jumped)
        let agent = try await TestAgent.start(shortLinks: short.endpoints, telegramBase: fake.base)
        defer { agent.stop(); fake.stop(); short.stop() }
        _ = try await TelegramBotTests.connect(agent, FakeTelegram.token)
        fake.send(from: 42, username: "me", text: "/start")
        try await PhoneInboxTests.waitUntil { fake.said.count == 1 }
        #expect(TelegramText.howTo.contains("Reddit 帖子") && TelegramText.unsupported.contains("Reddit 帖子"))

        fake.send(from: 42, text: Self.shareText)
        try await PhoneInboxTests.waitUntil { fake.said.count == 2 }
        #expect(fake.said[1].text == TelegramText.wechatListed)
        #expect(try await XhsInboxTests.list(agent).first?["via"].string == "telegram")

        #expect(try await agent.post("/v1/collect", F.collect()).status == 200)
        fake.send(from: 42, text: Self.shareText)
        try await PhoneInboxTests.waitUntil { fake.said.count == 3 }
        #expect(fake.said[2].text == "这篇 Reddit 帖子已经存过了")
    }
}
