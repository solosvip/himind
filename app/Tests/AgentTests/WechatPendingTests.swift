import Foundation
import Shared
import Testing
@testable import Agent

// 手机发来的公众号链接（公众号这条线第 09 张）：iPhone 收件箱、Telegram 发来的记进「还没存的公众号文章」，后台不去取；
// 插件存下那一篇（按打开的那个地址、或者文章编号对上）就从名单里划掉，收件箱里那个小文件也删掉。
// 防：公众号链接还只算「别的网站」、存了还挂在名单上、小文件删不掉、存过的又进名单、地址里带着微信电脑版的登录凭据。
@Suite struct WechatPendingTests {
    typealias W = FakeWechat
    /// 手机上分享出来的短链接，和文章页给的那个（W.shortLink）不是同一串：只能按打开的那个地址对
    static let phoneLink = "https://mp.weixin.qq.com/s/PhoneShortLink9"
    /// 同一个公众号的第二篇，长链接
    static let secondLink = "https://mp.weixin.qq.com/s?__biz=\(W.biz)&mid=2247480002&idx=1&sn=fedcba9876543210"

    static func list(_ agent: TestAgent) async throws -> [JSONValue] {
        try await agent.get(PhoneAPI.waiting, origin: nil).body["links"].array ?? []
    }

    static func urls(_ agent: TestAgent) async throws -> [String] {
        try await list(agent).compactMap { $0["url"].string }
    }

    @Test("认哪些公众号链接：短链接、长链接（只留认文章的四项，登录凭据和 # 后面的去掉，http 换成 https），文章编号和插件交来的一样；别的不认")
    func links() throws {
        let long = try #require(WechatLink("http://mp.weixin.qq.com/s?__biz=\(W.biz)&mid=2247480001&idx=1&sn=0123456789abcdef"
                                           + "&chksm=abc&scene=27&key=SECRET&pass_ticket=TICKET&uin=UIN#rd"))
        #expect(long.url == "https://mp.weixin.qq.com/s?__biz=MzkxMjM0NTY3OA%3D%3D&mid=2247480001&idx=1&sn=0123456789abcdef")
        #expect(long.article == W.id(), "和插件交来的文章编号一样")
        let short = try #require(WechatLink(" https://mp.weixin.qq.com/s/FakeShortLink01?scene=1#rd"))
        #expect(short.url == W.shortLink && short.article == nil, "短链接要打开才知道是哪篇")
        #expect(WechatLink("https://mp.weixin.qq.com/s?__biz=Mz+/9A%3D%3D&mid=1&idx=2")?.url
                == "https://mp.weixin.qq.com/s?__biz=Mz%2B%2F9A%3D%3D&mid=1&idx=2", "公众号编号里的 + / = 转义：不然 + 会被当成空格")
        for other in ["https://mp.weixin.qq.com.example.com/s/FakeShortLink01", "https://mp.weixin.qq.com/s/abc",
                      "https://mp.weixin.qq.com/mp/profile_ext?action=home&__biz=\(W.biz)", "https://mp.weixin.qq.com/s?mid=1&idx=1",
                      "https://me@mp.weixin.qq.com/s/FakeShortLink01", "ftp://mp.weixin.qq.com/s/FakeShortLink01", "https://x.com/alice/status/1"] {
            #expect(WechatLink(other) == nil, "\(other)")
        }
        let found = LinkText.find(in: "看看：\(W.shortLink)。\n\(W.longLink)&scene=1 和 \(W.longLink) https://x.com/alice/status/100")
        #expect(found.wechat == [short, long] && found.x == ["https://x.com/alice/status/100"], "同一篇只算一次")
    }

    @Test("收件箱：公众号链接记进名单、当场从列表里删掉，后台不去取；插件存下那一篇（按打开的地址或文章编号）就划掉；同一篇又发来不记两回，存过的不再进")
    func inbox() async throws {
        let remote = try FakeXServer.start()
        remote.reply("/2/conversation/100", FakeXServer.conversation([FakeXServer.tweet("100")]))
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); remote.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)

        phone.put(Self.phoneLink + "?scene=1")
        phone.put(Self.secondLink + "&chksm=abc#rd")
        try await PhoneInboxTests.waitUntil { try await Self.list(agent).count == 2 }
        let listed = try await Self.list(agent)
        #expect(Set(listed.compactMap { $0["url"].string }) == [Self.phoneLink, try #require(WechatLink(Self.secondLink)).url])
        #expect(listed.allSatisfy { $0["via"].string == "inbox" && $0["received_at"].string != nil })
        #expect(listed.allSatisfy { $0["source"].string == "wechat" })
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try agent.items().isEmpty, "后台不去取这些链接")

        phone.put(Self.phoneLink)
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.list(agent).count == 2, "名单里已经有了：不记两回")

        // 在 Chrome 里打开手机发来的短链接、插件存下：这一页的地址对得上
        #expect(try await agent.post("/v1/collect", W.collect(page: Self.phoneLink)).status == 200)
        #expect(try await Self.urls(agent) == [try #require(WechatLink(Self.secondLink)).url])
        // 长链接打开的：文章编号对得上
        #expect(try await agent.post("/v1/collect", W.collect(page: Self.secondLink, raw: W.article(mid: "2247480002"))).status == 200)
        #expect(try await Self.list(agent).isEmpty)

        phone.put(Self.phoneLink)
        phone.put(W.longLink)
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.list(agent).isEmpty, "存过的不再进名单：短链接照划掉时记下的认，长链接照文章编号认")

        // 用过的名字又来一个文件、里面是别的：照常读（防：没读就删掉了）
        phone.put("https://x.com/alice/status/100 和 \(Self.phoneLink.replacingOccurrences(of: "Link9", with: "Link8"))")
        try await PhoneInboxTests.waitUntil { try await Self.list(agent).count == 1 }
        #expect(try agent.items().count == 3, "X 的收下了")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }  // X 和公众号写在一个文件里：各收各的，文件删掉
    }

    /// 插件打开文章页时问「存过没有」（带着这一页的地址）
    static func check(_ agent: TestAgent, _ ids: [String], page: String?, source: String = "wechat") async throws -> [String] {
        var body: [String: JSONValue] = ["version": .int(2), "source": .string(source), "ids": .array(ids.map(JSONValue.string))]
        if let page { body["page_url"] = .string(page) }
        return try await agent.post("/v1/collected", .object(body)).body["collected_ids"].array?.compactMap(\.string) ?? []
    }

    @Test("插件只问「存过没有」（早就存过、自动保存关着只打勾）：带着这一页的地址问，这一篇存过就划掉；没存过的、几篇一起问的、别的来源不划")
    func seenOnCheck() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let pending = WaitingLinks(library: agent.agent.library)
        _ = try await agent.post("/v1/collect", W.collect())  // 早就存过（不是从名单存的），存的时候是文章页给的短链接
        let other = "https://mp.weixin.qq.com/s/PhoneShortLink8"
        let both: [WaitingRecords.Link] = [.wechat(try #require(WechatLink(Self.phoneLink))), .wechat(try #require(WechatLink(other)))]
        #expect(try await pending.record(both, via: .telegram) == [.added, .added],
                "手机发来的短链接和存下时的不是同一串，记的时候认不出存过")

        #expect(try await Self.check(agent, [W.id(mid: "2247480002")], page: Self.phoneLink).isEmpty)
        #expect(try await Self.urls(agent).count == 2, "问的那篇没存过：名单不动（防：打开就划掉，其实没存）")
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100")]))
        #expect(try await Self.check(agent, ["100"], page: Self.phoneLink, source: "x") == ["100"])
        #expect(try await Self.urls(agent).count == 2, "推特那边问到存过的、带着这个地址：不算（防：把推文的编号记成这篇公众号文章）")
        _ = try await agent.post("/v1/collect", W.collect(page: W.longLink, raw: W.article(mid: "2247480002")))
        #expect(try await Self.check(agent, [W.id(), W.id(mid: "2247480002")], page: Self.phoneLink).count == 2)
        #expect(try await Self.urls(agent).count == 2, "几篇一起问：说不清这一页是哪篇，短链接不划")

        #expect(try await Self.check(agent, [W.id()], page: Self.phoneLink + "?scene=1&key=SECRET#rd") == [W.id()])
        #expect(try await Self.urls(agent) == [other], "这一篇存过、地址对得上：划掉（地址里的登录凭据、# 后面的不算）；另一条不动")
        #expect(try await pending.record([.wechat(try #require(WechatLink(Self.phoneLink)))], via: .telegram) == [.saved], "划掉时记下了是哪篇，再发来认得出")
    }

    @Test("存过的那篇后来放进废纸篓：再发来照新的记进名单（短链接照划掉时记下的文章编号认出是它）")
    func trashed() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let pending = WaitingLinks(library: agent.agent.library)
        #expect(try await pending.record([.wechat(try #require(WechatLink(Self.phoneLink)))], via: .telegram) == [.added])
        _ = try await agent.post("/v1/collect", W.collect(page: Self.phoneLink))
        #expect(try await pending.record([.wechat(try #require(WechatLink(Self.phoneLink)))], via: .telegram) == [.saved])
        _ = try await agent.post(TrashAPI.trash, .object(["ids": .array([.int(1)]), "trashed": .bool(true)]), origin: nil)
        #expect(try await pending.record([.wechat(try #require(WechatLink(Self.phoneLink)))], via: .telegram) == [.added])
        #expect(try await Self.urls(agent) == [Self.phoneLink])
    }

    @Test("Telegram：公众号链接记进名单、回一句回电脑打开就能存；和 X 链接一起发的各回各的；存过的回已经存过了")
    func telegram() async throws {
        let fake = try FakeTelegram.start()
        let remote = try FakeXServer.start()
        remote.reply("/2/conversation/100", FakeXServer.conversation([FakeXServer.tweet("100")]))
        let agent = try await TelegramBotTests.start(fake, remote: remote)
        defer { agent.stop(); fake.stop(); remote.stop() }
        _ = try await TelegramBotTests.connect(agent, FakeTelegram.token)
        fake.send(from: 42, username: "me", text: "/start")
        try await PhoneInboxTests.waitUntil { fake.said.count == 1 }

        fake.send(from: 42, text: "这篇不错 \(Self.phoneLink)")
        try await PhoneInboxTests.waitUntil { fake.said.count == 2 }
        #expect(fake.said[1].text == TelegramText.wechatListed)
        let listed = try await Self.list(agent)
        #expect(listed.map { [$0["url"].string, $0["via"].string] } == [[Self.phoneLink, "telegram"]])
        #expect(try agent.items().isEmpty, "后台不去取这些链接")

        fake.send(from: 42, text: "https://x.com/alice/status/100", entities: [.object(["type": .string("text_link"), "offset": .int(0),
                                                                                         "length": .int(3), "url": .string(Self.secondLink)])])
        try await PhoneInboxTests.waitUntil { fake.said.count == 3 }
        #expect(fake.said[2].text == "已存入 himind\n" + TelegramText.wechatListed, "藏在字后面的公众号链接也认")
        #expect(try await Self.list(agent).count == 2)

        _ = try await agent.post("/v1/collect", W.collect(page: Self.phoneLink))
        #expect(try await Self.urls(agent) == [try #require(WechatLink(Self.secondLink)).url])
        fake.send(from: 42, text: Self.phoneLink)
        try await PhoneInboxTests.waitUntil { fake.said.count == 4 }
        #expect(fake.said[3].text == TelegramText.wechatSaved(1))
        #expect(try await Self.list(agent).count == 1)
    }

    @Test("移出收件箱：名单里没有了，撤销放回原来的位置；移出以后又发来照新的进；移出的那篇存下了，撤销也不回来") func removes() async throws {
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)
        func ask(_ path: String, _ url: String) async throws -> TestAgent.Reply {
            try await agent.send("POST", path, body: JSONEncoder().encode(["url": url]), origin: nil)
        }
        let second = try #require(WechatLink(Self.secondLink)).url
        phone.put("\(Self.phoneLink) \(Self.secondLink)")
        try await PhoneInboxTests.waitUntil { try await Self.list(agent).count == 2 }
        let before = try await Self.urls(agent)

        let removed = try await ask(PhoneAPI.removeWaiting, Self.phoneLink)
        #expect(removed.status == 200 && removed.body["links"].array?.compactMap { $0["url"].string } == [second])
        #expect(try await ask(PhoneAPI.restoreWaiting, Self.phoneLink).body["links"].array?.compactMap { $0["url"].string } == before)

        _ = try await ask(PhoneAPI.removeWaiting, Self.phoneLink)
        phone.put(Self.phoneLink)
        try await PhoneInboxTests.waitUntil { try await Self.list(agent).count == 2 }

        _ = try await ask(PhoneAPI.removeWaiting, Self.phoneLink)
        #expect(try await agent.post("/v1/collect", W.collect(page: Self.phoneLink)).status == 200)
        #expect(try await ask(PhoneAPI.restoreWaiting, Self.phoneLink).body["links"].array?.compactMap { $0["url"].string } == [second])
        #expect(try await agent.send("POST", PhoneAPI.removeWaiting, body: Data("{}".utf8), origin: nil).status == 400)
    }

    @Test("名单只给窗口：带 Origin 的不收，要名单只收 GET") func onlyWindow() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.get(PhoneAPI.waiting, origin: "chrome-extension://abc").status == 403)
        #expect(try await agent.send("POST", PhoneAPI.removeWaiting, body: Data(#"{"url":"a"}"#.utf8)).status == 403)
        #expect(try await agent.send("POST", PhoneAPI.waiting, body: Data("{}".utf8), origin: nil).status == 405)
        #expect(try await Self.list(agent).isEmpty)
    }
}
