import Foundation
import Shared
import Testing
@testable import Agent

// 手机发来的 YouTube 链接（YouTube这条线第 07 张）：iPhone 收件箱、Telegram 发来的记进收件箱，后台不去取视频；
// 视频页、youtu.be、Shorts、直播、嵌入这几种链接里都写着视频编号，不用上网问，一律记成视频页；插件存下那一个（按视频编号）就划掉。
// 防：YouTube 链接还只算「别的网站」、夹在一段话里认不出、同一个视频换个地址记两回、存过的又进名单、编号大小写被改了对不上。
@Suite struct YouTubeInboxTests {
    typealias F = FakeYouTube
    /// App 里「分享 → 复制链接」给的那一段（youtu.be 带 si= 分享尾巴，后面跟着字）
    static let shareText = "看看这个 https://youtu.be/\(F.videoId)?si=FakeShare0001 挺有意思"

    @Test("认哪些 YouTube 链接：视频页（各种开头、带时间和播放列表的）、youtu.be、Shorts、直播、嵌入都记成视频页；编号大小写照原样；别的不认")
    func links() throws {
        let video = try #require(YouTubeLink(F.url))
        #expect(video.url == F.url && video.video == F.videoId, "视频编号和插件交来的一样")
        for same in ["https://youtube.com/watch?v=\(F.videoId)&t=30s", "https://m.youtube.com/watch?list=PLx&v=\(F.videoId)",
                     "https://music.youtube.com/watch?v=\(F.videoId)", "http://www.youtube.com/watch?v=\(F.videoId)&feature=share",
                     "https://youtu.be/\(F.videoId)?si=FakeShare0001&t=12", "https://www.youtube.com/shorts/\(F.videoId)?feature=share",
                     "https://youtube.com/Shorts/\(F.videoId)", "https://www.youtube.com/live/\(F.videoId)?si=x",
                     "https://www.youtube.com/embed/\(F.videoId)"] {
            #expect(YouTubeLink(same) == video, "\(same)")
        }
        #expect(YouTubeLink("https://youtu.be/FAKEVID0001")?.video == "FAKEVID0001", "YouTube 的编号分大小写，不能改成小写")
        for other in ["https://www.youtube.com/", "https://www.youtube.com/@made_up_channel", "https://www.youtube.com/watch?v=short",
                      "https://www.youtube.com/watch?list=PLx", "https://www.youtube.com/playlist?list=PLx", "https://www.youtube.com/shorts/",
                      "https://www.youtube.com/channel/\(F.channelId)", "https://www.youtube.com/watch/\(F.videoId)",
                      "https://youtu.be/", "https://youtu.be/\(F.videoId)/x", "https://www.youtube.com.example.com/watch?v=\(F.videoId)",
                      "https://me@www.youtube.com/watch?v=\(F.videoId)", "ftp://www.youtube.com/watch?v=\(F.videoId)",
                      "https://www.youtube.com/watch?v=\(F.videoId)x", "https://redd.it/abc123"] {
            #expect(YouTubeLink(other) == nil, "\(other)")
        }
        let found = LinkText.find(in: Self.shareText + "\n" + F.url + " https://x.com/alice/status/100")
        #expect(found.youtube == [video] && found.x == ["https://x.com/alice/status/100"] && found.other.isEmpty,
                "防：YouTube 链接算成别的网站；同一个视频两种地址只算一次")
    }

    @Test("收件箱：youtu.be 发来记成视频页，当场从列表里删掉、不取视频；Shorts 又发来不记两回；插件存下就划掉；存过的不再进")
    func inbox() async throws {
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)

        phone.put(Self.shareText)
        try await PhoneInboxTests.waitUntil { try await XhsInboxTests.list(agent).count == 1 }
        let listed = try #require(try await XhsInboxTests.list(agent).first)
        #expect(listed["url"].string == F.url && listed["source"].string == "youtube" && listed["via"].string == "inbox")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try agent.items().isEmpty, "后台不去取视频")

        phone.put("https://www.youtube.com/shorts/\(F.videoId)")
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await XhsInboxTests.list(agent).count == 1, "同一个视频换个地址：按视频编号认出名单里有了，不记两回")

        #expect(try await agent.post("/v1/collect", F.collect()).status == 200)
        #expect(try await XhsInboxTests.list(agent).isEmpty, "插件存下就划掉")

        phone.put(F.url)
        try await PhoneInboxTests.waitUntil { phone.texts.isEmpty }
        #expect(try await XhsInboxTests.list(agent).isEmpty, "存过的再发来不进名单")
    }

    @Test("插件只问「存过没有」时那个视频早就存下了：按视频编号划掉；别的来源同一个编号不划")
    func seen() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let waiting = WaitingLinks(library: agent.agent.library)
        _ = try await waiting.record(youtube: [try #require(YouTubeLink(F.url))], via: .telegram)
        #expect(try await XhsInboxTests.list(agent).count == 1)
        await waiting.seen(.reddit, articles: [F.videoId], pageURL: nil)
        #expect(try await XhsInboxTests.list(agent).count == 1)
        await waiting.seen(.youtube, articles: [F.videoId], pageURL: nil)
        #expect(try await XhsInboxTests.list(agent).isEmpty)
    }

    @Test("Telegram 发来 YouTube 的链接：记进收件箱，回「回电脑在 himind 里打开就能存」；存下以后再发来回「已经存过了」；说明里写了 YouTube 怎么发")
    func telegram() async throws {
        let fake = try FakeTelegram.start()
        let agent = try await TestAgent.start(telegramBase: fake.base)
        defer { agent.stop(); fake.stop() }
        _ = try await TelegramBotTests.connect(agent, FakeTelegram.token)
        fake.send(from: 42, username: "me", text: "/start")
        try await PhoneInboxTests.waitUntil { fake.said.count == 1 }
        #expect(TelegramText.howTo.contains("YouTube 视频") && TelegramText.unsupported.contains("YouTube 视频"))

        fake.send(from: 42, text: Self.shareText)
        try await PhoneInboxTests.waitUntil { fake.said.count == 2 }
        #expect(fake.said[1].text == TelegramText.wechatListed)
        #expect(try await XhsInboxTests.list(agent).first?["via"].string == "telegram")

        #expect(try await agent.post("/v1/collect", F.collect()).status == 200)
        fake.send(from: 42, text: Self.shareText)
        try await PhoneInboxTests.waitUntil { fake.said.count == 3 }
        #expect(fake.said[2].text == "这个 YouTube 视频已经存过了")
    }
}
