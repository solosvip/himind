import Foundation
import Shared
import Testing
@testable import Agent

/// 手机发来的 Instagram 帖子，himind 自己去收（Instagram这条线第 08 张）：取的是本机的假网站（FakeInsPages），不连真的。
/// 一次取一个、停到几点、断网怎么等，和收 GitHub 项目的是同一份规矩（CollectQueue），细的在 GitHubInboxTests。
@Suite struct InsInboxTests {
    typealias P = PhoneInboxTests
    typealias F = FakeIns
    static let post = "https://www.instagram.com/p/\(F.code)/"

    static func start(_ site: FakeInsPages, _ phone: FakePhoneList, library: URL? = nil, short: FakeShortLinks? = nil, telegram: URL? = nil,
                      pace: CollectQueue.Pace = .init(gap: 0, tooFast: [1], offline: [0.2])) async throws -> TestAgent {
        let agent = try await TestAgent.start(library: library, shortLinks: short?.endpoints ?? .live, phoneList: phone.list,
                                              phoneEvery: .milliseconds(100), telegramBase: telegram ?? URL(string: "http://127.0.0.1:9")!,
                                              insPages: site.endpoints, insPace: pace)
        _ = try await P.turn(agent, true)
        return agent
    }

    static func waiting(_ agent: TestAgent) async throws -> [PhoneAPI.WaitingLink] { try await GitHubInboxTests.waiting(agent) }
    static func saved(_ agent: TestAgent) throws -> [String] { try GitHubInboxTests.saved(agent) }

    @Test("认链接：帖子、短视频的几种写法算同一条，谁分享的不留；App 的分享链接先记着；主页、快拍、精选、配乐页、别的网站不算")
    func links() {
        func one(_ url: String) -> String { InsLink(url).map { "\($0.code ?? "没问到") \($0.url)" } ?? "不认" }
        for url in [Self.post + "?igsh=made-up-share", "http://instagram.com/p/\(F.code)", "https://www.instagram.com/\(F.handle)/p/\(F.code)/?img_index=2",
                    "https://instagr.am/p/\(F.code)/", "https://m.instagram.com/p/\(F.code)/真好看"] {
            #expect(one(url) == "\(F.code) \(Self.post)")
        }
        for url in ["https://www.instagram.com/reel/\(F.code)/?igsh=x", "https://www.instagram.com/reels/\(F.code)/", "https://www.instagram.com/tv/\(F.code)/",
                    "https://www.instagram.com/\(F.handle)/reel/\(F.code)/"] {
            #expect(one(url) == "\(F.code) https://www.instagram.com/reel/\(F.code)/")
        }
        #expect(one("https://www.instagram.com/share/reel/Made00Share?x=1") == "没问到 https://www.instagram.com/share/reel/Made00Share/")
        #expect(one("https://www.instagram.com/share/Made00Share") == "没问到 https://www.instagram.com/share/Made00Share/")
        for url in ["https://www.instagram.com/\(F.handle)/", "https://www.instagram.com/stories/\(F.handle)/7000000000000000080/",
                    "https://www.instagram.com/", "https://www.instagram.com/stories/highlights/18000000000000001/",
                    "https://www.instagram.com/reels/audio/18000000000000001/", "https://www.instagram.com/p/",
                    "https://www.instagram.com.example.com/p/\(F.code)/", "https://www.instagram.com/share/reel/"] {
            #expect(InsLink(url) == nil, "\(url)")
        }
        let found = LinkText.find(in: "看这个 \(Self.post)?igsh=x 再看 https://www.instagram.com/reel/\(F.code)/ 和 https://www.instagram.com/\(F.handle)/")
        #expect(found.ins.map(\.code) == [F.code] && found.web.isEmpty && found.other == ["https://www.instagram.com/\(F.handle)/"])
    }

    @Test("手机发来：himind 自己收好，存下的和插件交来的一个样，和看的人有关的、谁分享的一样不留；收件箱里不留")
    func sameAsPlugin() async throws {
        let site = try FakeInsPages.start(), phone = FakePhoneList(), raw = F.Taken().mixed()
        site.put(raw)
        let agent = try await Self.start(site, phone), other = try await TestAgent.start()
        defer { agent.stop(); other.stop(); site.stop() }
        phone.put("这个不错 \(Self.post)?igsh=made-up-share")
        try await P.waitUntil { try Self.saved(agent) == [F.code] }
        try await P.waitUntil { try await Self.waiting(agent).isEmpty }
        try await P.waitUntil { phone.texts.isEmpty }
        #expect(site.asked == ["/p/\(F.code)"], "只要这一页，不另去要别的")

        #expect(try await other.post("/v1/collect", F.collect(raw: raw)).status == 200)
        let mine = try #require(try agent.items().first?["folder"]?.text), theirs = try #require(try other.items().first?["folder"]?.text)
        #expect(mine == theirs)
        #expect(try agent.contents(mine) == other.contents(theirs))
        #expect(try agent.rawData(mine)["raw"] == other.rawData(theirs)["raw"])
        let kept = String(decoding: try Data(contentsOf: agent.library.appending(path: "\(mine)/.原始数据.json")), as: UTF8.self)
        for word in ["has_liked", "friendship_status", "tracking", "igsh"] { #expect(!kept.contains(word), "\(word)") }
    }

    @Test("App 的分享链接先问到是哪一条再收；问不到的留在收件箱，请在 Chrome 里打开（防：对着它一直转）")
    func shareLinks() async throws {
        let site = try FakeInsPages.start(), phone = FakePhoneList(), short = try FakeShortLinks.start()
        site.put(F.Taken().reel())
        short.jump("/share/reel/Made00Share", to: "https://www.instagram.com/reel/\(F.code)/?igsh=made-up-share")
        let agent = try await Self.start(site, phone, short: short)
        defer { agent.stop(); site.stop(); short.stop() }
        phone.put("https://www.instagram.com/share/reel/Made00Share https://www.instagram.com/share/p/Made0Unknown")
        try await P.waitUntil { try Self.saved(agent) == [F.code] }
        let chrome = PhoneAPI.Fetch(state: .failed, why: "需在 Chrome 中打开后保存")
        try await P.waitUntil { try await Self.waiting(agent).map(\.fetch) == [chrome] }
        #expect(site.asked == ["/p/\(F.code)"])
    }

    @Test("收不了的写明原因留在收件箱里，不耽误后面的：看不到的、配乐拿不到的不给「重试」；在 Chrome 里打开、插件存下就划掉")
    func problems() async throws {
        let site = try FakeInsPages.start(), phone = FakePhoneList(), taken = F.Taken()
        site.put(taken.reel(sound: false), code: "Dmadeup0002")
        site.empty("Dmadeup0003")
        site.put(taken.mixed(), code: "Dmadeup0009")
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        phone.put("\(Self.post) https://www.instagram.com/reel/Dmadeup0002/ https://www.instagram.com/p/Dmadeup0003/ https://www.instagram.com/p/Dmadeup0009/")
        try await P.waitUntil {
            let rows = try await Self.waiting(agent)
            return rows.count == 3 && rows.allSatisfy { $0.fetch?.state == .failed }
        }
        try await P.waitUntil { try Self.saved(agent) == ["Dmadeup0009"] }
        let left = Dictionary(uniqueKeysWithValues: try await Self.waiting(agent).map { ($0.url.split(separator: "/").last.map(String.init) ?? "", $0.fetch) })
        #expect(left == [F.code: .init(state: .failed, why: "已删除或需要登录，可在 Chrome 中打开后保存"),
                         "Dmadeup0002": .init(state: .failed, why: "不登录取不到配乐，需在 Chrome 中打开后保存"),
                         "Dmadeup0003": .init(state: .failed, why: "未能读取内容，可在 Chrome 中打开后保存", canRetry: true)], "\(left)")
        #expect(site.asked.count == 4, "再试也没用的只问一回")

        #expect(try await agent.post("/v1/collect", F.collect(raw: taken.mixed())).status == 200)
        #expect(try await Self.waiting(agent).count == 2, "插件存下的那一条划掉")
    }

    @Test("自己本来就没声音的短视频（没用别人的歌）照样收（防：没声音的一律不收）")
    func quietReel() async throws {
        let site = try FakeInsPages.start(), phone = FakePhoneList(), taken = F.Taken()
        site.put(taken.post([taken.video("7000000000000000021", cover: "/photo/720x1280.jpg", "/vid/720x1280/a.mp4", sound: false)], type: "clips"))
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        phone.put(Self.post)
        try await P.waitUntil { try Self.saved(agent) == [F.code] }
    }

    @Test("被叫去登录就是太快了：停一会儿自己再来；对着同一条接连三回，留下它写明原因、后面的照收")
    func tooFast() async throws {
        let site = try FakeInsPages.start(), phone = FakePhoneList()
        site.put(F.Taken().mixed())
        site.reply(FakeInsPages.login, times: 3)
        let agent = try await Self.start(site, phone, pace: .init(gap: 0, tooFast: [0.4, 0.2], offline: [60]))
        defer { agent.stop(); site.stop() }
        let from = ContinuousClock.now
        // 同一刻发来的照网址先后收：被拦的这一条排在前面
        phone.put("https://www.instagram.com/p/Dmadeup0000/ \(Self.post)")
        try await P.waitUntil { try Self.saved(agent) == [F.code] }
        let refused = PhoneAPI.Fetch(state: .failed, why: "Instagram 限制了访问，可在 Chrome 中打开后保存", canRetry: true)
        try await P.waitUntil { try await Self.waiting(agent).map(\.fetch) == [refused] }
        #expect(ContinuousClock.now - from >= .seconds(0.8), "三回都停过一会儿")
    }

    @Test("断网时发来的写着连不上，点「重试」就去收；停着的时候后台重开，照原来说的时间等")
    func carriesOn() async throws {
        let site = try FakeInsPages.start(), phone = FakePhoneList()
        site.put(F.Taken().mixed())
        site.offline = true
        let first = try await Self.start(site, phone, pace: .init(gap: 0, tooFast: [3600], offline: [600]))
        defer { site.stop() }
        phone.put(Self.post)
        try await P.waitUntil { try await Self.waiting(first).first?.fetch?.why == "无法连接 Instagram" }
        site.offline = false
        _ = try await first.post(PhoneAPI.retryWaiting, .object(["url": .string(Self.post)]), origin: nil)
        try await P.waitUntil { try Self.saved(first) == [F.code] }

        site.reply(Response(status: 429))
        phone.put("https://www.instagram.com/p/Dmadeup0002/")
        try await P.waitUntil { try await Self.waiting(first).first?.fetch?.state == .paused }
        first.stop(keepLibrary: true)
        let before = site.asked.count
        let agent = try await Self.start(site, phone, library: first.library)
        defer { agent.stop() }
        let paused = PhoneAPI.Fetch(state: .paused, why: "Instagram 限制了访问频率", until: TestAgent.now.addingTimeInterval(3600))
        try await P.waitUntil { try await Self.waiting(agent).map(\.fetch) == [paused] }
        #expect(site.asked.count == before, "停着的时候一回都不去问")
    }

    @Test("Telegram 发来的：收好了、早就存过、没收到各回一句，短视频和帖子分得出；说明里写了 Instagram 怎么发")
    func telegram() async throws {
        let site = try FakeInsPages.start(), phone = FakePhoneList(), fake = try FakeTelegram.start()
        site.put(F.Taken().reel())
        let agent = try await Self.start(site, phone, telegram: fake.base)
        defer { agent.stop(); site.stop(); fake.stop() }
        _ = try await TelegramBotTests.connect(agent, FakeTelegram.token)
        fake.send(from: 42, text: "/start")
        try await P.waitUntil { fake.said.count == 1 }
        func answer(_ text: String) async throws -> String? {
            let before = fake.said.count
            fake.send(from: 42, text: text)
            try await P.waitUntil { fake.said.count == before + 1 }
            return fake.said.last?.text
        }
        #expect(try await answer("看看 https://www.instagram.com/reel/\(F.code)/?igsh=x") == "Instagram 短视频已存入 himind")
        #expect(try await answer(Self.post) == "这条 Instagram 帖子已经存过了")
        #expect(try await answer("https://www.instagram.com/p/Dmadeup0002/")
            == "这条 Instagram 帖子未能收取：已删除或需要登录，可在 Chrome 中打开后保存。已放进收件箱")
        for text in [TelegramText.howTo, TelegramText.unsupported] { #expect(text.contains("Instagram 帖子"), "\(text)") }
    }
}
