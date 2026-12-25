import Foundation
import Shared
import Testing
@testable import Agent

// 手机发来的普通网页链接（网页这条线第 05 张）：iPhone 收件箱、Telegram 发来的记进收件箱，后台不去取网页内容，只问会不会跳到别处；
// 跳到支持的网站照那个来源记；插件不放小圆钮的地方、本机和局域网地址照旧只悄悄记着；插件存下那一页就划掉。
// 防：普通网页只算「别的网站」、短链接存了划不掉、跳到登录页就认成登录页（两篇变一篇）、问到局域网里去、存过的又进名单。
@Suite struct WebInboxTests {
    typealias P = PhoneInboxTests

    private struct Listed: Equatable {
        let source: String?
        let url: String?
        var site: String? = nil
    }

    private static func listed(_ agent: TestAgent) async throws -> [Listed] {
        try await XhsInboxTests.list(agent).map { Listed(source: $0["source"].string, url: $0["url"].string, site: $0["site"].string) }
    }

    private static func collect(_ agent: TestAgent, url: String) async throws {
        let key = try #require(WebLink(url)).key
        let reply = try await agent.post("/v1/collect", FakeWeb.collect(id: key, raw: FakeWeb.page(url: url)))
        #expect(reply.status == 200)
    }

    @Test("认哪些网页链接：普通网址归进「网页」，尾巴去掉；插件不放小圆钮的网站、本机和局域网地址还算「别的」；支持的网站照旧")
    func links() throws {
        let found = LinkText.find(in: "看看 https://blog.example.com/posts/small-notes?utm_source=share&from=1#top。 "
            + "http://blog.example.com/posts/small-notes?from=1&spm=a2 https://mp.weixin.qq.com/s/AbCdEf_GhIjKlMnOpQrStU")
        #expect(found.web == [.init(url: "https://blog.example.com/posts/small-notes?from=1", key: "blog.example.com/posts/small-notes?from=1")],
                "同一页换个尾巴、换 http 只算一次")
        #expect(found.wechat.count == 1 && found.other.isEmpty)
        for other in ["https://x.com/alice", "https://twitter.com/home", "https://www.youtube.com/@madeup", "https://youtube.com/@madeup",
                      "https://m.youtube.com/@madeup", "https://www.reddit.com/r/all/", "https://mp.weixin.qq.com/cgi-bin/home",
                      "https://www.xiaohongshu.com/user/profile/abc", "https://www.douyin.com/user/abc", "http://localhost:8080/a",
                      "http://127.0.0.1/a", "http://192.168.1.2/admin", "http://10.0.0.5/x", "http://172.20.1.1/", "http://169.254.3.4/",
                      "http://100.64.0.3/x", "http://[::1]/", "http://[fd00::1]/", "http://[fe80::1]/", "http://nas.local/", "http://router/",
                      "http://box.lan:3000/"] {
            let one = LinkText.find(in: other)
            #expect(one.web.isEmpty && one.other == [other], "\(other) 没处点保存，不该进收件箱")
        }
        for web in ["https://172.32.0.1/a", "https://100.128.0.1/a", "https://8.8.8.8/a", "https://old.reddit.com.example.com/a",
                    "https://notx.com/a", "https://blog.x.com/a"] {
            #expect(LinkText.find(in: web).web.count == 1, "\(web)")
        }
    }

    @Test("后台这份「不放小圆钮的网站」和插件 manifest.json 里排除的一样（防：改了一边忘了另一边，收件箱里挂着划不掉的行）")
    func manifest() throws {
        struct Manifest: Decodable {
            struct Script: Decodable {
                let matches: [String]
                let exclude_matches: [String]?
            }

            let content_scripts: [Script]
        }
        let file = URL(filePath: #filePath).appending(path: "../../../../浏览器插件/manifest.json").standardizedFileURL
        let scripts = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: file)).content_scripts
        let button = try #require(scripts.first { $0.matches.contains("https://*/*") }, "普通网页那一段")
        // 「https://www.bilibili.com/video/*」对「www.bilibili.com/video/」
        let pages = Set((button.exclude_matches ?? []).map { String($0.drop { $0 != "/" }.dropFirst(2).dropLast()) })
        #expect(pages == PageButton.excluded)
    }

    @Test("同一个网站有的页放小圆钮、有的不放，照插件的来；手机版网址打开会跳到电脑版，算同一个（防：哔哩哔哩的视频记进收件箱，永远划不掉）",
          arguments: [("https://www.bilibili.com/video/BV1xx411c7mD?p=2", false), ("https://m.bilibili.com/video/BV1xx411c7mD", false),
                      ("https://live.bilibili.com/22", false), ("https://www.bilibili.com/read/cv1", false), ("https://m.bilibili.com/opus/1", false),
                      ("https://www.bilibili.com/read/home", true), ("https://www.bilibili.com", true),
                      ("https://m.youtube.com/watch?v=a", false), ("https://x.com", false), ("https://example.com/video/1", true)])
    func pagesOfOneSite(url: String, shows: Bool) {
        #expect(PageButton.shows(on: url) == shows)
    }

    @Test("收件箱：记发来的那个地址，问它跳到哪，写跳到的网站；同一页换个尾巴再发不记两回；插件存下那一页就划掉；存过的再发不进")
    func inbox() async throws {
        let short = try FakeShortLinks.start()
        short.jump("/t/abc", to: FakeWeb.url + "?utm_medium=share")
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await P.turn(agent, true)

        phone.put("看看这篇 https://s.example.com/t/abc 挺有意思")
        try await P.waitUntil { try await Self.listed(agent).count == 1 }
        #expect(try await Self.listed(agent) == [.init(source: "web", url: "https://s.example.com/t/abc", site: "blog.example.com")])
        try await P.waitUntil { phone.texts.isEmpty }
        #expect(short.asked == ["/t/abc", "/posts/small-notes"], "问跳到哪，跟到不跳为止")
        #expect(try agent.items().isEmpty, "后台不去取网页")

        phone.put(FakeWeb.url + "?spm=a1")
        try await P.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.listed(agent).count == 1, "同一页换个尾巴：按认出的那一页知道名单里有了")

        try await Self.collect(agent, url: FakeWeb.url)
        #expect(try await Self.listed(agent).isEmpty)

        phone.put("https://s.example.com/t/abc")
        try await P.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.listed(agent).isEmpty, "存过的再发来不进名单")
    }

    @Test("跳到登录页、局域网的不认那个去处；跳到支持的网站照那个来源记；跳到没处点保存的地方只悄悄记着")
    func jumps() async throws {
        let short = try FakeShortLinks.start()
        short.jump("/q/1", to: "https://q.example.com/signin?next=%2Fq%2F1")
        short.jump("/q/2", to: "https://q.example.com/passport/login")
        short.jump("/lan", to: "http://192.168.1.1/admin")
        short.jump("/gone", to: "/")
        short.jump("/wx", to: "https://mp.weixin.qq.com/s/AbCdEf_GhIjKlMnOpQrStU")
        short.jump("/me", to: "https://x.com/alice")
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await P.turn(agent, true)

        let sent = ["https://q.example.com/q/1", "https://q.example.com/q/2", "https://s.example.com/lan", "https://s.example.com/gone",
                    "https://s.example.com/wx", "https://s.example.com/me"]
        phone.put(sent.joined(separator: "\n"))
        try await P.waitUntil { phone.texts.isEmpty }
        let rows = try await Self.listed(agent)
        #expect(Set(rows.compactMap(\.url)) == ["https://q.example.com/q/1", "https://q.example.com/q/2", "https://s.example.com/lan",
                                                  "https://s.example.com/gone", "https://mp.weixin.qq.com/s/AbCdEf_GhIjKlMnOpQrStU"],
                "登录页认不出是哪篇：照原网址记，两篇各记各的")
        #expect(rows.first { $0.source == "wechat" }?.url == "https://mp.weixin.qq.com/s/AbCdEf_GhIjKlMnOpQrStU", "按公众号记")
        #expect(rows.first { $0.url == "https://s.example.com/gone" }?.site == "s.example.com", "跳回首页多半是这一页没了，不认")
        #expect(!short.asked.contains("/admin"), "局域网的地址不去问")
        #expect(try await agent.agent.library.keptLinks() == ["https://s.example.com/me"])
    }

    @Test("一直跳个不停：问 5 回就停，照最后问到的记（防：收一条卡住收件）")
    func loops() async throws {
        let short = try FakeShortLinks.start()
        for n in 0..<10 { short.jump("/h\(n)", to: "https://s.example.com/h\(n + 1)") }
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await P.turn(agent, true)

        phone.put("https://s.example.com/h0")
        try await P.waitUntil { phone.texts.isEmpty }
        #expect(short.asked == ["/h0", "/h1", "/h2", "/h3", "/h4"])
        try await Self.collect(agent, url: "https://s.example.com/h5")
        #expect(try await Self.listed(agent).isEmpty)
    }

    @Test("划掉也按原地址对：Chrome 里打开没跟着跳（登着录），存下的是发来的那个地址；插件只问「存过没有」时也划")
    func crossOffByAddress() async throws {
        let short = try FakeShortLinks.start()
        short.jump("/question/2", to: "https://m.example.com/answer/2")
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await P.turn(agent, true)

        phone.put("https://q.example.com/question/1?utm_source=a https://q.example.com/question/2")
        try await P.waitUntil { try await Self.listed(agent).count == 2 }
        try await P.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.listed(agent).compactMap(\.url).sorted()
                == ["https://q.example.com/question/1", "https://q.example.com/question/2"], "问不到跳到哪的照原网址记，尾巴去掉")

        try await Self.collect(agent, url: "https://q.example.com/question/2")
        #expect(try await Self.listed(agent).map(\.url) == ["https://q.example.com/question/1"])

        phone.put("https://q.example.com/question/2")
        try await P.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.listed(agent).count == 1, "按原地址划掉的，再发来也认得出存过了")

        let waiting = WaitingLinks(library: agent.agent.library)
        await waiting.seen(.reddit, articles: ["q.example.com/question/1"], pageURL: nil)
        #expect(try await Self.listed(agent).count == 1)
        await waiting.seen(.web, articles: ["q.example.com/question/1"], pageURL: nil)
        #expect(try await Self.listed(agent).isEmpty)
    }

    @Test("Telegram：网页记进收件箱、回「回电脑在 himind 里打开就能存」，存下以后回「已经存过了」；两样一起发只回一句；说明里写了网页怎么发")
    func telegram() async throws {
        let fake = try FakeTelegram.start()
        let short = try FakeShortLinks.start()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, telegramBase: fake.base)
        defer { agent.stop(); fake.stop(); short.stop() }
        _ = try await TelegramBotTests.connect(agent, FakeTelegram.token)
        fake.send(from: 42, username: "me", text: "/start")
        try await P.waitUntil { fake.said.count == 1 }
        #expect(TelegramText.howTo.contains("网页") && TelegramText.unsupported.contains("网页"))

        fake.send(from: 42, text: FakeWeb.url)
        try await P.waitUntil { fake.said.count == 2 }
        #expect(fake.said[1].text == TelegramText.wechatListed)
        #expect(try await Self.listed(agent) == [.init(source: "web", url: FakeWeb.url, site: "blog.example.com")])

        fake.send(from: 42, text: "https://mp.weixin.qq.com/s/AbCdEf_GhIjKlMnOpQrStU https://blog.example.com/posts/two")
        try await P.waitUntil { fake.said.count == 3 }
        #expect(fake.said[2].text == TelegramText.wechatListed, "防：同一句回两遍")

        try await Self.collect(agent, url: FakeWeb.url)
        fake.send(from: 42, text: FakeWeb.url)
        try await P.waitUntil { fake.said.count == 4 }
        #expect(fake.said[3].text == "这个网页已经存过了")

        fake.send(from: 42, text: "http://192.168.1.2/admin")
        try await P.waitUntil { fake.said.count == 5 }
        #expect(fake.said[4].text == TelegramText.unsupported)
    }
}
