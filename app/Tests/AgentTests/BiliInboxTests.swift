import Foundation
import Shared
import Testing
@testable import Agent

/// 手机发来的哔哩哔哩视频、动态、专栏，himind 自己去收（哔哩哔哩这条线第 10 张）：取的是本机的假网站（FakeBiliPages），不连真的。
/// 一次取一个、停到几点、断网怎么等，和收 GitHub 项目的是同一份规矩（CollectQueue），细的在 GitHubInboxTests。
@Suite struct BiliInboxTests {
    typealias P = PhoneInboxTests
    static let video = "https://www.bilibili.com/video/BV1Fake00001"
    static let dynamic = "900000000000000002", column = "900000000000000003"

    /// 开一个收着手机链接的后台
    static func start(_ site: FakeBiliPages, _ phone: FakePhoneList, library: URL? = nil, short: FakeShortLinks? = nil, telegram: URL? = nil,
                      pace: CollectQueue.Pace = .init(gap: 0, tooFast: [1], offline: [0.2])) async throws -> TestAgent {
        let agent = try await TestAgent.start(library: library, shortLinks: short?.endpoints ?? .live, phoneList: phone.list,
                                              phoneEvery: .milliseconds(100), telegramBase: telegram ?? URL(string: "http://127.0.0.1:9")!,
                                              biliPages: site.endpoints, biliPace: pace)
        _ = try await P.turn(agent, true)
        return agent
    }

    static func waiting(_ agent: TestAgent) async throws -> [PhoneAPI.WaitingLink] { try await GitHubInboxTests.waiting(agent) }
    static func saved(_ agent: TestAgent) throws -> [String] { try GitHubInboxTests.saved(agent) }

    @Test("认链接：视频、动态、专栏的几种写法算同一条，谁分享的、哪台设备一样都不留；番剧、课程、直播、别人的主页、首页不算")
    func links() {
        func one(_ url: String) -> String { BiliLink(url).map { "\($0.key) \($0.url)" } ?? "不认" }
        let opus = Self.dynamic + " https://www.bilibili.com/opus/" + Self.dynamic
        #expect(one("https://www.bilibili.com/video/BV1Fake00001/?share_source=copy_web&vd_source=abc&p=1&mid=7788") == "BV1Fake00001 \(Self.video)")
        #expect(one("https://m.bilibili.com/video/BV1Fake00001?p=3&buvid=XY&unique_k=q") == "BV1Fake00001 \(Self.video)?p=3")
        #expect(one("http://bilibili.com/video/av170001") == "av170001 https://www.bilibili.com/video/av170001")
        for url in ["https://www.bilibili.com/opus/\(Self.dynamic)?spm_id_from=333", "https://m.bilibili.com/opus/\(Self.dynamic)",
                    "https://m.bilibili.com/dynamic/\(Self.dynamic)?share=1", "https://t.bilibili.com/\(Self.dynamic)?tab=2"] { #expect(one(url) == opus) }
        for url in ["https://www.bilibili.com/read/cv30000003/?from=x", "https://www.bilibili.com/read/mobile/30000003",
                    "https://www.bilibili.com/read/mobile?id=30000003"] {
            #expect(one(url) == "cv30000003 https://www.bilibili.com/read/cv30000003")
        }
        for url in ["https://www.bilibili.com/bangumi/play/ep1", "https://www.bilibili.com/cheese/play/ss1", "https://live.bilibili.com/22",
                    "https://space.bilibili.com/100000001", "https://www.bilibili.com/", "https://www.bilibili.com/read/home", "https://t.bilibili.com/",
                    "https://b23.tv/abc", "https://www.bilibili.com.example.com/video/BV1Fake00001", "https://www.bilibili.com/video/BV1Fake"] {
            #expect(BiliLink(url) == nil, "\(url)")
        }
        let found = LinkText.find(in: "【编的视频-哔哩哔哩】 \(Self.video)?p=1 再看 https://m.bilibili.com/video/BV1Fake00001 和 https://live.bilibili.com/22")
        #expect(found.bili.map(\.key) == ["BV1Fake00001"] && found.web.isEmpty && found.other == ["https://live.bilibili.com/22"])
    }

    @Test("手机发来视频、动态、专栏：himind 自己收好，存下的和插件交来的一个样，网站多给的一样不留；收件箱里不留", arguments: ["single", "dynamic", "column"])
    func sameAsPlugin(name: String) async throws {
        let site = try FakeBiliPages.start(), phone = FakePhoneList()
        site.put(video: "single")
        site.put(opus: "dynamic")
        site.put(opus: "column")
        let agent = try await Self.start(site, phone), other = try await TestAgent.start()
        defer { agent.stop(); other.stop(); site.stop() }
        let sample = BiliCollectTests.samples[name], id = try #require(sample["root"]["id"].string)
        phone.put("这个不错 \(try #require(sample["root"]["url"].string))?share_source=copy_link&mid=7788990011")
        try await P.waitUntil { try Self.saved(agent) == [id] }
        try await P.waitUntil { try await Self.waiting(agent).isEmpty }
        try await P.waitUntil { phone.texts.isEmpty }

        // 插件交来的多着在看第几集、字幕：himind 没打开过视频页，没有这几样
        guard case .object(var raw) = sample["raw"] else { return #expect(Bool(false), "样例里没有 \(name)") }
        for key in ["page", "captions", "comments"] { raw[key] = nil }
        #expect(try await BiliCollectTests.collect(other, name).status == 200)
        let mine = try #require(try agent.items().first?["folder"]?.text), theirs = try #require(try other.items().first?["folder"]?.text)
        #expect(mine == theirs)
        #expect(try agent.contents(mine) == other.contents(theirs))
        #expect(try agent.rawData(mine)["raw"] == .object(raw))
        let kept = try Data(contentsOf: agent.library.appending(path: "\(mine)/.原始数据.json"))
        #expect(!String(decoding: kept, as: UTF8.self).contains(FakeBiliPages.junk))
        #expect(!String(decoding: kept, as: UTF8.self).contains("7788990011"), "谁分享的不留")
    }

    @Test("App 分享出来的 b23.tv：跳到视频的当视频收，跳到动态的当动态收；跳到番剧的只悄悄记着，不进收件箱")
    func shortLinks() async throws {
        let site = try FakeBiliPages.start(), phone = FakePhoneList(), short = try FakeShortLinks.start()
        site.put(video: "single")
        site.put(opus: "dynamic")
        short.jump("/aaaaaaa", to: Self.video + "?p=1&share_medium=iphone&mid=7788990011&buvid=XY11")
        short.jump("/bbbbbbb", to: "https://m.bilibili.com/dynamic/\(Self.dynamic)?share_session_id=1")
        short.jump("/ccccccc", to: "https://www.bilibili.com/bangumi/play/ep1?share=1")
        let agent = try await Self.start(site, phone, short: short)
        defer { agent.stop(); site.stop(); short.stop() }
        phone.put("【编的】 https://b23.tv/aaaaaaa\nhttps://b23.tv/bbbbbbb\nhttps://b23.tv/ccccccc")
        try await P.waitUntil { try Self.saved(agent) == [Self.dynamic, "BV1Fake00001"].sorted() }
        try await P.waitUntil { phone.texts.isEmpty }
        try await P.waitUntil { try await Self.waiting(agent).isEmpty }
        #expect(try await agent.agent.library.keptLinks() == ["https://b23.tv/ccccccc"])
        #expect(short.asked == ["/aaaaaaa", "/bbbbbbb", "/ccccccc"], "认得出去处就不再往下问")
    }

    @Test("老的 av 号收成现在的 BV 号；写着第几集的记住那一集；没写的不当成看过第一集；标签没要到照样存")
    func parts() async throws {
        let site = try FakeBiliPages.start(), phone = FakePhoneList()
        site.put(video: "single", aid: 170_001)
        site.put(video: "parts")
        site.say(-404, about: "tags?bvid=BV1Fake00002")
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        phone.put("https://www.bilibili.com/video/av170001 https://www.bilibili.com/video/BV1Fake00002?p=2")
        try await P.waitUntil { try Self.saved(agent) == ["BV1Fake00001", "BV1Fake00002"] }
        try await P.waitUntil { try await Self.waiting(agent).isEmpty }
        let text = try agent.contents("收藏/哔哩哔哩/@虚构的木匠/2026-11-08 虚构的木工入门课")
        #expect(text.contains("08:20（存的时候在看）") && !text.contains("标签:"), "\(text)")
        let id = try #require(try agent.rows("SELECT id FROM items WHERE source_id = 'BV1Fake00001'").first?[0].integer)
        let detail = try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=\(id)").data)
        #expect(detail.uncaptioned == .unopened, "说清没打开过视频页、怎么补上字幕")

        phone.put("https://www.bilibili.com/video/av170001")
        try await P.waitUntil { phone.texts.isEmpty }
        // av 号要再问一回网站才知道是哪一条：刚收走时还在收件箱里，问完才划掉
        try await P.waitUntil { try await Self.waiting(agent).isEmpty }
        #expect(try Self.saved(agent) == ["BV1Fake00001", "BV1Fake00002"], "收过的 av 号再发来，认得出存过了，不另存一条")
    }

    @Test("收不了的写明原因留在收件箱里，不耽误后面的；不登录拿不到的不给「重试」，只问一回")
    func problems() async throws {
        let site = try FakeBiliPages.start(), phone = FakePhoneList()
        site.move(opus: "900000000000000004")
        site.say(62004, about: "BV1Fake00008")
        site.put(video: "single")
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        phone.put("""
            https://www.bilibili.com/video/BV1Fake00009 https://www.bilibili.com/video/BV1Fake00008 https://www.bilibili.com/opus/900000000000000009
            https://t.bilibili.com/900000000000000004 https://www.bilibili.com/read/cv30000003 \(Self.video)
            """)
        // 同一刻发来的照网址先后收，好的那一条不是最后一个：等每一条都有了结果再看
        try await P.waitUntil {
            let rows = try await Self.waiting(agent)
            return rows.count == 5 && rows.allSatisfy { $0.fetch?.state == .failed }
        }
        #expect(try Self.saved(agent) == ["BV1Fake00001"], "收不了的不耽误别的")
        let left = Dictionary(uniqueKeysWithValues: try await Self.waiting(agent).map { ($0.url.split(separator: "/").last.map(String.init) ?? "", $0.fetch) })
        let chrome = PhoneAPI.Fetch(state: .failed, why: "需在 Chrome 中打开后保存")
        #expect(left == ["BV1Fake00009": .init(state: .failed, why: "视频已不可访问", canRetry: true),
                         "BV1Fake00008": .init(state: .failed, why: "视频正在审核，暂时无法保存", canRetry: true),
                         "900000000000000009": .init(state: .failed, why: "内容已不可访问", canRetry: true),
                         "900000000000000004": chrome, "cv30000003": chrome], "\(left)")
        #expect(site.asked.filter { $0.contains("900000000000000004") }.count == 1 && !site.asked.contains { $0.contains("/read/") })
    }

    @Test("要在 Chrome 里打开的几条，插件存下就划掉：视频动态存成那条视频，老专栏存成现在的专栏，转发的动态连原动态一起存")
    func crossOff() async throws {
        let site = try FakeBiliPages.start(), phone = FakePhoneList()
        let shared = "900000000000000004", forward = "900000000000000005"
        for id in [shared, forward] { site.move(opus: id) }
        let agent = try await Self.start(site, phone)
        defer { agent.stop(); site.stop() }
        phone.put("https://t.bilibili.com/\(shared) https://www.bilibili.com/read/cv30000003 https://t.bilibili.com/\(forward)")
        func left() async throws -> Set<String> { Set(try await Self.waiting(agent).map { $0.url.split(separator: "/").last.map(String.init) ?? "" }) }
        try await P.waitUntil { try await Self.waiting(agent).filter { $0.fetch?.state == .failed }.count == 3 }

        // 视频动态那一页存的是那条视频，交来的是这一页的地址
        let there = BiliCollectTests.request("single", ["page_url": .string("https://t.bilibili.com/\(shared)")])
        #expect(try await agent.post("/v1/collect", there).status == 200)
        #expect(try await left() == ["cv30000003", forward])
        #expect(try await BiliCollectTests.collect(agent, "column").status == 200)
        #expect(try await left() == [forward])
        #expect(try await BiliCollectTests.collect(agent, "forward").status == 200)
        #expect(try await left().isEmpty)

        phone.put("https://www.bilibili.com/read/cv30000003")
        try await P.waitUntil { phone.texts.isEmpty }
        #expect(try await left().isEmpty, "存过的老专栏再发来，认得出存过了")
    }

    @Test("哔哩哔哩说太快了：停一会儿自己再来；对着同一条接连三回被拒，留下它写明原因、后面的照收（停到几点怎么写在下一条）", arguments: [412, 200])
    func tooFast(status: Int) async throws {
        let site = try FakeBiliPages.start(), phone = FakePhoneList()
        site.put(video: "single")
        // 同一刻发来的照网址先后收：被拒的这一条排在前面。有时是 412，有时照常回话、里面写着 -352
        if status == 412 { site.reply(412, times: 3) } else { site.say(-352, about: "BV1Fake00000") }
        let agent = try await Self.start(site, phone, pace: .init(gap: 0, tooFast: [0.4, 0.2], offline: [60]))
        defer { agent.stop(); site.stop() }
        let from = ContinuousClock.now
        phone.put("https://www.bilibili.com/video/BV1Fake00000 \(Self.video)")
        try await P.waitUntil { try Self.saved(agent) == ["BV1Fake00001"] }
        let refused = PhoneAPI.Fetch(state: .failed, why: "哔哩哔哩限制了访问，可在 Chrome 中打开后保存", canRetry: true)
        try await P.waitUntil { try await Self.waiting(agent).map(\.fetch) == [refused] }
        #expect(site.asked.filter { $0.contains("BV1Fake00000") }.count == 3)
        #expect(ContinuousClock.now - from >= .seconds(0.8), "三回被拒各停过一会儿")
    }

    @Test("断网时发来的写着连不上，点「重试」就去收；停着的时候后台重开，照原来说的时间等")
    func carriesOn() async throws {
        let site = try FakeBiliPages.start(), phone = FakePhoneList()
        site.put(video: "single")
        site.offline = true
        let first = try await Self.start(site, phone, pace: .init(gap: 0, tooFast: [3600], offline: [600]))
        defer { site.stop() }
        phone.put(Self.video)
        try await P.waitUntil { try await Self.waiting(first).first?.fetch?.why == "无法连接哔哩哔哩" }
        site.offline = false
        _ = try await first.post(PhoneAPI.retryWaiting, .object(["url": .string(Self.video)]), origin: nil)
        try await P.waitUntil { try Self.saved(first) == ["BV1Fake00001"] }

        site.reply(412)
        phone.put("https://www.bilibili.com/opus/\(Self.dynamic)")
        try await P.waitUntil { try await Self.waiting(first).first?.fetch?.state == .paused }
        first.stop(keepLibrary: true)
        let before = site.asked.count
        let agent = try await Self.start(site, phone, library: first.library)
        defer { agent.stop() }
        let paused = PhoneAPI.Fetch(state: .paused, why: "哔哩哔哩限制了访问频率", until: TestAgent.now.addingTimeInterval(3600))
        try await P.waitUntil { try await Self.waiting(agent).map(\.fetch) == [paused] }
        #expect(site.asked.count == before, "停着的时候一回都不去问")
    }

    @Test("Telegram 发来的：收好了、早就存过、没收到各回一句；视频论个，掺着动态的论条；说明里写了哔哩哔哩怎么发")
    func telegram() async throws {
        let site = try FakeBiliPages.start(), phone = FakePhoneList(), fake = try FakeTelegram.start()
        site.put(video: "single")
        site.put(opus: "dynamic")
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
        #expect(try await answer("看看 \(Self.video)?p=1") == "哔哩哔哩视频已存入 himind")
        #expect(try await answer(Self.video) == "这个哔哩哔哩视频已经存过了")
        #expect(try await answer("https://t.bilibili.com/\(Self.dynamic)") == "哔哩哔哩内容已存入 himind")
        #expect(try await answer("https://www.bilibili.com/read/cv1") == "这条哔哩哔哩内容未能收取：需在 Chrome 中打开后保存。已放进收件箱")
        for text in [TelegramText.howTo, TelegramText.unsupported] { #expect(text.contains("哔哩哔哩视频和动态"), "\(text)") }
        #expect(TelegramText.collected([.saved(.accepted), .saved(.accepted), .waiting], .biliVideo)
            == ["2 个哔哩哔哩视频已存入 himind", "这个哔哩哔哩视频正在排队，himind 会自动收取，进度在收件箱里"])
    }
}
