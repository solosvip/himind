import Foundation
import Shared
import Testing
@testable import Agent

/// 手机发来的 GitHub 项目，himind 自己去收（GitHub这条线第 05 张）：取的是本机的假 GitHub（FakeGitHubSite），不连真的。
@Suite struct GitHubInboxTests {
    typealias G = FakeGitHub
    static let lamp = "https://github.com/made-up-author/tiny-lamp"

    /// 开一个收着手机链接的后台
    static func start(_ site: FakeGitHubSite, _ phone: FakePhoneList, library: URL? = nil, telegram: URL? = nil,
                      pace: CollectQueue.Pace = .init(gap: 0, tooFast: [1], offline: [0.2])) async throws -> TestAgent {
        let agent = try await TestAgent.start(library: library, gitHub: site.endpoints, gitHubPace: pace, phoneList: phone.list, phoneEvery: .milliseconds(100),
                                              telegramBase: telegram ?? URL(string: "http://127.0.0.1:9")!)
        _ = try await PhoneInboxTests.turn(agent, true)
        return agent
    }

    static func waiting(_ agent: TestAgent) async throws -> [PhoneAPI.WaitingLink] {
        try WindowAPI.decoder.decode(PhoneAPI.Waiting.self, from: try await agent.get(PhoneAPI.waiting).data).links
    }

    static func saved(_ agent: TestAgent) throws -> [String] { try agent.items().compactMap { $0["source_id"]?.text }.sorted() }

    @Test("认项目主页：带尾巴的、大小写不一样的算同一个；议题、代码文件、别人的主页照旧是网页")
    func links() {
        let found = LinkText.find(in: """
            看这个 \(Self.lamp)?tab=readme-ov-file，再看 https://github.com/Made-Up-Author/Tiny-Lamp 和 http://www.github.com/other/thing.git
            https://github.com/made-up-author/tiny-lamp/issues/3 https://github.com/made-up-author https://github.com/topics/lamp
            """)
        #expect(found.github.map(\.fullName) == ["made-up-author/tiny-lamp", "other/thing"])
        #expect(found.web.count == 3, "\(found.web)")
        #expect(found.x.isEmpty && found.other.isEmpty)
    }

    @Test("网页里的一段理成 XHTML：图、换行、来源标签都闭合，脚本和写不进 XML 的属性、控制字符去掉")
    func tidies() throws {
        let messy = "<article class=box onclick=\"go()\" @click=\"x\"><p>一<br>二\u{8}&nbsp;三<img src=\"a.png?x=1&y=2\"><p>四"
            + "<picture><source media=\"dark\" srcset=\"b.png\"><img src=\"c.png\"></picture></article><p>外面"
        let tidy = HTMLTidy.xhtml(messy)
        let root = try XHTML.root(tidy)
        #expect(root.localName == "article" && root.attributes?.compactMap(\.name) == ["class"], "\(tidy)")
        #expect(tidy.contains("a.png?x=1&amp;y=2") && tidy.contains("一<br/>二\u{A0}三"), "\(tidy)")
        #expect(tidy.contains("<source media=\"dark\" srcset=\"b.png\"/><img src=\"c.png\"/>"), "图不能被当成 source 里面的：\(tidy)")
        #expect(!tidy.contains("外面"))
        #expect(HTMLTidy.xhtml("").isEmpty)
        #expect(HTMLTidy.xhtml("只有字") == "<p>只有字</p>", "没有标签的一段字不丢")
    }

    @Test("手机发来一个项目：himind 自己收好，存下的和点小圆钮存的一模一样；收件箱里不留，登录凭证不存")
    func sameAsPlugin() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList()
        // GitHub 给的是普通 HTML：图、勾选框不闭合
        let html = G.fullReadme.replacingOccurrences(of: " xmlns=\"http://www.w3.org/1999/xhtml\"", with: "")
            .replacingOccurrences(of: "\"/></svg>", with: "\"></path></svg>").replacingOccurrences(of: "\"/>", with: "\">")
        site.put(G.owner, G.name, id: 900_100_200, readme: html)
        let agent = try await Self.start(site, phone), other = try await TestAgent.start()
        defer { agent.stop(); other.stop(); site.stop() }

        phone.put("这个不错 \(Self.lamp)?utm_source=share")
        try await PhoneInboxTests.waitUntil { try Self.saved(agent) == [G.id] }
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).isEmpty }
        #expect(phone.texts.isEmpty)
        #expect(site.asked == ["/made-up-author/tiny-lamp", "/made-up-author/tiny-lamp/_sidebar"])

        let cover: [String: JSONValue] = ["cover": .string("https://repository-images.example.com/900100200/cover?a=1&b=2")]
        #expect(try await other.post("/v1/collect", G.collect(raw: G.project(extra: cover))).status == 200)
        let mine = try #require(try agent.items().first?["folder"]?.text), theirs = try #require(try other.items().first?["folder"]?.text)
        #expect(mine == theirs)
        #expect(try agent.contents(mine) == other.contents(theirs))
        func raw(_ one: TestAgent) throws -> [String: JSONValue] {
            let text = try Data(contentsOf: one.library.appending(path: "\(mine)/.原始数据.json"))
            #expect(!String(decoding: text, as: UTF8.self).contains("secret-token"))
            guard case .object(var fields) = try JSONValue.parse(text)["raw"] else { return [:] }
            fields["readme"] = nil  // 两边写法有出入（多一个 xmlns），排出来的 内容.md 上面比过了
            return fields
        }
        #expect(try raw(agent) == raw(other))
    }

    @Test("一次发来二十个：一个个收完，不漏、不重复；同一个又发一回不再去取")
    func twenty() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList()
        for n in 1...20 { site.put("made-up-author", "lamp-\(n)", id: 5000 + n) }
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        phone.put((1...20).map { "https://github.com/made-up-author/lamp-\($0)" }.joined(separator: "\n"))
        try await PhoneInboxTests.waitUntil { try Self.saved(agent).count == 20 }
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).isEmpty }
        #expect(Set(site.asked).count == 40 && site.asked.count == 40, "每个主页取一回、语言要一回：\(site.asked.count)")

        phone.put("https://github.com/Made-Up-Author/Lamp-3")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await Self.waiting(agent).isEmpty)
        #expect(site.asked.count == 40)
        #expect(try Self.saved(agent).count == 20)
    }

    @Test("GitHub 说太快了：停到它说的时间，到时间自己接着收；没说等多久的、用 403 说的也停")
    func tooFast() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList()
        site.put(G.owner, G.name, id: 900_100_200)
        site.reply(429, headers: [("Retry-After", "1")])
        site.reply(429)
        site.reply(403, headers: [("Retry-After", "0.2")])
        let agent = try await Self.start(site, phone, pace: .init(gap: 0, tooFast: [60, 0.3], offline: [60]))
        defer { agent.stop(); site.stop() }
        let from = ContinuousClock.now
        phone.put(Self.lamp)
        try await PhoneInboxTests.waitUntil { try Self.saved(agent) == [G.id] }
        #expect(ContinuousClock.now - from >= .seconds(1.5))
        #expect(site.asked == Array(repeating: "/made-up-author/tiny-lamp", count: 4) + ["/made-up-author/tiny-lamp/_sidebar"], "停着的时候一回都不去问")
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).isEmpty }
    }

    @Test("停着的时候后来发的一起排着，收件箱里看得出在等到几点；点「重试」、后台重开，都照原来说的时间等")
    func holds() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList()
        site.reply(429, headers: [("Retry-After", "3600")])
        let first = try await Self.start(site, phone)
        defer { site.stop() }
        phone.put(Self.lamp)
        try await PhoneInboxTests.waitUntil { try await Self.waiting(first).first?.fetch?.state == .paused }
        phone.put("https://github.com/made-up-author/second-lamp")
        try await PhoneInboxTests.waitUntil { try await Self.waiting(first).count == 2 }
        let paused = PhoneAPI.Fetch(state: .paused, why: "GitHub 限制了访问频率", until: TestAgent.now.addingTimeInterval(3600))
        #expect(try await Self.waiting(first).map(\.fetch) == [paused, paused])
        _ = try await first.post(PhoneAPI.retryWaiting, .object(["url": .string(Self.lamp)]), origin: nil)
        first.stop(keepLibrary: true)

        let agent = try await Self.start(site, phone, library: first.library)
        defer { agent.stop() }
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).map(\.fetch) == [paused, paused] }
        #expect(site.asked.count == 1, "停着的时候一回都不去问")
    }

    @Test("断网时发来的：写着连不上，联上网自己接着收")
    func offline() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList()
        site.put(G.owner, G.name, id: 900_100_200)
        site.offline = true
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        phone.put(Self.lamp)
        // 0.2 秒后自己会再试，试的那一下不写原因、也点不了重试：两样要在同一回里看
        try await PhoneInboxTests.waitUntil {
            let fetch = try await Self.waiting(agent).first?.fetch
            return fetch?.why == "无法连接 GitHub" && fetch?.canRetry == true
        }
        site.offline = false
        try await PhoneInboxTests.waitUntil { try Self.saved(agent) == [G.id] }
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).isEmpty }
    }

    @Test("没收完的时候后台重开：接着收完；移出收件箱的不收，撤销以后又去收")
    func carriesOn() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList()
        site.put(G.owner, G.name, id: 900_100_200)
        site.put(G.owner, "second-lamp", id: 900_100_201)
        site.offline = true
        let first = try await Self.start(site, phone)
        defer { site.stop() }
        phone.put("\(Self.lamp) https://github.com/made-up-author/second-lamp")
        try await PhoneInboxTests.waitUntil { try await Self.waiting(first).filter { $0.fetch?.state == .paused }.count == 2 }
        _ = try await first.post(PhoneAPI.removeWaiting, .object(["url": .string(Self.lamp)]), origin: nil)
        first.stop(keepLibrary: true)

        site.offline = false
        let agent = try await Self.start(site, phone, library: first.library)
        defer { agent.stop() }
        try await PhoneInboxTests.waitUntil { try Self.saved(agent) == ["900100201"] }
        #expect(!site.asked.contains("/made-up-author/tiny-lamp"), "移出去的不收")
        _ = try await agent.post(PhoneAPI.restoreWaiting, .object(["url": .string(Self.lamp)]), origin: nil)
        try await PhoneInboxTests.waitUntil { try Self.saved(agent) == ["900100200", "900100201"] }
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).isEmpty }
    }

    @Test("项目不在了：写明原因留在收件箱里，不耽误后面的；点「重试」又去收，这回收到就移走")
    func gone() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList()
        site.put(G.owner, "second-lamp", id: 900_100_201)
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        phone.put("\(Self.lamp) https://github.com/made-up-author/second-lamp")
        try await PhoneInboxTests.waitUntil { try Self.saved(agent) == ["900100201"] }
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).first?.fetch?.state == .failed }
        let left = try await Self.waiting(agent)
        #expect(left.map(\.url) == [Self.lamp] && left.first?.source == "github")
        #expect(left.first?.fetch == .init(state: .failed, why: "项目不存在，或已设为私密", canRetry: true))

        site.put(G.owner, G.name, id: 900_100_200)
        let reply = try await agent.post(PhoneAPI.retryWaiting, .object(["url": .string(Self.lamp)]), origin: nil)
        #expect(reply.status == 200 && reply.body["links"].array?.first?["fetch"]["state"].string != "failed")
        try await PhoneInboxTests.waitUntil { try Self.saved(agent) == ["900100200", "900100201"] }
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).isEmpty }
    }

    @Test("在窗口里贴网址：和手机发来的走同一条队，写着是窗口里贴的；已经收过的不再收、不进名单；没收成的再贴一回又去收；不是项目主页的说清楚")
    func pasted() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList()
        site.put(G.owner, G.name, id: 900_100_200)
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        func paste(_ url: String, origin: String? = nil) async throws -> Int {
            try await agent.post(PhoneAPI.addWaiting, .object(["url": .string(url)]), origin: origin).status
        }
        #expect(try await paste(Self.lamp + "?tab=readme-ov-file") == 200)
        try await PhoneInboxTests.waitUntil { try Self.saved(agent) == [G.id] }
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).isEmpty }
        let asked = site.asked.count
        #expect(try await paste("https://github.com/Made-Up-Author/Tiny-Lamp") == 200)
        #expect(try await Self.waiting(agent).isEmpty)
        #expect(site.asked.count == asked, "收过的不再去取")

        let second = "https://github.com/made-up-author/second-lamp"
        #expect(try await paste(second) == 200)
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).first?.fetch?.state == .failed }
        #expect(try await Self.waiting(agent).map(\.via) == [.window])
        site.put(G.owner, "second-lamp", id: 900_100_201)
        #expect(try await paste("https://github.com/Made-Up-Author/Second-Lamp") == 200)
        try await PhoneInboxTests.waitUntil { try Self.saved(agent) == [G.id, "900100201"] }
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).isEmpty }

        for bad in ["https://github.com/made-up-author", "https://github.com/topics/lamp", "https://example.com/a/b", ""] {
            #expect(try await paste(bad) == 400, "\(bad)")
        }
        #expect(try await paste(Self.lamp, origin: "https://github.com") == 403)
    }

    @Test("改名、转让跳到新地址的跟过去，照新名字存；跳到别的网站的不跟；GitHub 一直出错的不再自己试；语言没要到照样存")
    func moves() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList()
        site.put("new-author", "bright-lamp", id: 900_100_200)
        site.move("/made-up-author/tiny-lamp", to: "https://github.com/new-author/bright-lamp")
        site.move("/made-up-author/leaves", to: "https://other.example.com/made-up-author/leaves")
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        phone.put("\(Self.lamp) https://github.com/made-up-author/leaves")
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).map(\.fetch?.why) == ["链接跳转到了其他网站"] }
        #expect(try agent.items().compactMap { $0["url"]?.text } == ["https://github.com/new-author/bright-lamp"])
        #expect(!site.asked.contains { $0.contains("other.example.com") })

        site.reply(500, times: 3)
        phone.put("https://github.com/made-up-author/broken")
        try await PhoneInboxTests.waitUntil { try await Self.waiting(agent).contains { $0.fetch?.why == "GitHub 暂时无法打开这个项目" } }

        site.put(G.owner, "quiet-lamp", id: 900_100_202, language: nil, extra: ["sections": ["languages": true]])
        phone.put("https://github.com/made-up-author/quiet-lamp")
        try await PhoneInboxTests.waitUntil { try Self.saved(agent).contains("900100202") }
    }

    @Test("Telegram 发来的：收好了、早就存过、没收到、还排着各回一句")
    func telegram() async throws {
        let site = try FakeGitHubSite.start(), phone = FakePhoneList(), fake = try FakeTelegram.start()
        site.put(G.owner, G.name, id: 900_100_200)
        let agent = try await Self.start(site, phone, telegram: fake.base)
        defer { agent.stop(); site.stop(); fake.stop() }
        _ = try await TelegramBotTests.connect(agent, FakeTelegram.token)
        fake.send(from: 42, text: "/start")
        try await PhoneInboxTests.waitUntil { fake.said.count == 1 }
        func answer(_ text: String) async throws -> String? {
            let before = fake.said.count
            fake.send(from: 42, text: text)
            try await PhoneInboxTests.waitUntil { fake.said.count == before + 1 }
            return fake.said.last?.text
        }
        #expect(try await answer("看看 \(Self.lamp)") == "GitHub 项目已存入 himind")
        #expect(try await answer(Self.lamp) == "这个 GitHub 项目已经存过了")
        #expect(try await answer("https://github.com/made-up-author/nothing") == "这个 GitHub 项目未能收取：项目不存在，或已设为私密。已放进收件箱")
        // 上回没收到的换个大小写再发一回：重新去收，还认得是名单里那一条
        site.put(G.owner, "nothing", id: 900_100_209)
        #expect(try await answer("https://github.com/Made-Up-Author/Nothing") == "GitHub 项目已存入 himind")
        #expect(try await Self.waiting(agent).isEmpty)
        site.reply(429, headers: [("Retry-After", "3600")])
        #expect(try await answer("https://github.com/made-up-author/later") == "这个 GitHub 项目正在排队，himind 会自动收取，进度在收件箱里")
        #expect(try Self.saved(agent) == [G.id, "900100209"])
    }

    @Test("机器人回的话：几种结果各说几个（防：二十个里混着几样，只回一句「已存入」）")
    func words() {
        let mixed: [CollectQueue.Outcome] = [.saved(.accepted), .saved(.restored), .saved(.alreadyCollected), .saved(.alreadyCollected), .waiting, .waiting,
                                                .failed("甲"), .failed("乙")]
        #expect(TelegramText.collected(mixed, .gitHub) == ["2 个 GitHub 项目已存入 himind", "2 个 GitHub 项目已经存过了",
                                               "2 个 GitHub 项目正在排队，himind 会自动收取，进度在收件箱里", "2 个 GitHub 项目未能收取，已放进收件箱，原因写在里面"])
        #expect(TelegramText.collected([], .gitHub).isEmpty)
    }
}
