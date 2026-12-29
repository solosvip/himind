import Foundation
import Shared
import Testing
@testable import Agent

/// X 只给了封面、没给视频在哪的推文（提示词第 17 张）：himind 自己另去问一回，补上地址；用它做的提示词跟着换上视频。内容全是编的。
@Suite struct LostVideoTests {
    typealias G = PromptGatherTests
    typealias L = ListFixtures
    typealias Model = PromptModel

    static let words = "0-3s: 纸船出港\n3-6s: 遇见纸鲸"

    /// X 那几天的新网页给的样子：只剩封面和大小
    static func lost(_ video: JSONValue) -> JSONValue { video.setting(["video_info"], nil).setting(["expanded_url"], nil) }

    /// 免费接口里带视频的一条
    static func whole(_ id: String, poster: String, film: String) -> JSONValue {
        FakeXServer.conversation([FakeXServer.tweet(id, text: "别的写法").setting(["media", "all"], .array([.object([
            "type": .string("video"), "url": .string(film), "thumbnail_url": .string(poster), "width": .int(640), "height": .int(360), "duration": .double(6),
            "formats": .array([.object(["container": .string("mp4"), "url": .string(film), "bitrate": .int(900_000)])]),
        ])]))])
    }

    static func roles(_ agent: TestAgent) async throws -> [PromptAPI.Medium.Role] { try await G.list(agent).first?.media.map(\.role) ?? [] }

    @Test("缺地址的认得出是哪条推文，引用的那条也算；照封面补上，别的一个字不动；对不上的不补") func fills() throws {
        let film = L.video(poster: "https://pbs.twimg.com/a.jpg", variants: [("https://video.twimg.com/640x360/a.mp4", 900_000)])
        let quoted = L.video(poster: "https://pbs.twimg.com/b.jpg", variants: [("https://video.twimg.com/640x360/b.mp4", 900_000)])
        let picture = L.photo("https://pbs.twimg.com/c.jpg", width: 10, height: 10)
        func raw(_ one: JSONValue, _ other: JSONValue) -> JSONValue {
            .object(["id": .string("1"), "tweets": .array([
                L.tweet("1", media: [picture, one]).setting(["quoted_status_result", "result"], L.tweet("2", media: [other])), L.tweet("3", media: [film]),
            ])])
        }
        let bare = raw(Self.lost(film), Self.lost(quoted))
        #expect(XLostVideos.tweets(in: bare) == ["1", "2"] && XLostVideos.tweets(in: raw(film, quoted)).isEmpty)
        #expect(XLostVideos.filled(bare, from: [L.tweet("9", media: [film, quoted])]) == raw(film, quoted))
        #expect(XLostVideos.filled(bare, from: [L.tweet("9", media: [quoted])]) == raw(Self.lost(film), quoted))
        #expect(XLostVideos.filled(bare, from: [L.tweet("9", media: [picture, Self.lost(film)])]) == nil && XLostVideos.filled(bare, from: []) == nil)
    }

    @Test("存下时只有封面的：himind 自己去问，补上地址，正文不动；提示词跟着换上视频，自己下来；问不到的、插件重新抓取拿到了的，一样换上", arguments: [false, true])
    func brings(plugin: Bool) async throws {
        let images = try FakeImageServer.start(), remote = try FakeXServer.start()
        defer { images.stop(); remote.stop() }
        let model = Model(.init(Self.words, kind: "video", category: "剧情", more: ["videos": Model.numbers(1)]))
        let agent = try await G.start(model, links: remote.endpoints)
        defer { agent.stop() }
        let poster = images.url("/photo/640x360.jpg"), film = images.url("/scene/640x360/a.mp4"), path = "/2/conversation/100"
        let video = L.video(poster: poster, variants: [(film, 900_000)], milliseconds: 6000)
        func tweet(_ video: JSONValue) -> JSONValue { L.tweet("100", media: [video]).setting(["legacy", "full_text"], .string(Self.words)) }

        if !plugin { remote.reply(path, Self.whole("100", poster: poster, film: film)) }
        remote.hold(path)
        let item = try await G.save(agent, [tweet(Self.lost(video))])
        #expect(try await G.gather(agent, item).made == 1)
        #expect(try await Self.roles(agent) == [.cover])
        let folder = try #require(try agent.items().first?["folder"]?.text)
        remote.release(path)
        if plugin {
            await agent.agent.links.videos.idle()
            #expect(try await Self.roles(agent) == [.cover], "那边也没有的，封面照旧")
            #expect(try await G.save(agent, [tweet(video)], "refresh") == item)
        }
        for _ in Patience() { guard try await Self.roles(agent) != [.video, .cover] else { break }; try await Task.sleep(for: .milliseconds(20)) }
        await agent.downloaded()
        await agent.agent.promptGatherer.wake()
        await agent.agent.promptGatherer.idle()

        let one = try #require(try await G.list(agent).first)
        #expect(one.media.map(\.role) == [.video, .cover] && one.media[0].file == "视频 1.mp4", "\(one.media)")
        #expect(one.media[0].seconds.map { abs($0 - 6) < 0.1 } == true, "防：没量过，墙上不知道几秒")
        #expect(try agent.contents(folder).contains("遇见纸鲸") && !agent.contents(folder).contains("别的写法"), "防：正文也换成了另一边的写法")
        #expect(try await agent.agent.library.nextLostVideo() == nil)

        // 重新配图、重新整理都不会又拿掉
        #expect(try await G.gather(agent, item).made == 1)
        #expect(try await Self.roles(agent) == [.video, .cover])
    }

    @Test("以前存的也翻一遍，只翻一回；用户自己换过图的不动；那边也没有的，隔一天再问，问过三回不再问") func older() async throws {
        let images = try FakeImageServer.start(), remote = try FakeXServer.start(), clock = TestClock()
        defer { images.stop(); remote.stop() }
        let model = Model(.init(Self.words, kind: "video", category: "剧情", more: ["videos": Model.numbers(1)]))
        let agent = try await G.start(model, clock: clock, links: remote.endpoints)
        defer { agent.stop() }
        let video = L.video(poster: images.url("/photo/640x360.jpg"), variants: [(images.url("/scene/640x360/a.mp4"), 900_000)], milliseconds: 6000)
        let item = try await G.save(agent, [L.tweet("100", media: [Self.lost(video)]).setting(["legacy", "full_text"], .string(Self.words))])
        #expect(try await G.gather(agent, item).made == 1)
        let library = agent.agent.library
        for _ in Patience() { guard try await library.nextLostVideo() != nil else { break }; try await Task.sleep(for: .milliseconds(20)) }
        await agent.agent.links.videos.idle()
        let asked = remote.requests.count
        #expect(asked == 1)
        #expect(try await library.lostVideoWait().map { $0 > 86_000 } == true, "防：那边没有的，一直不停地问")

        for _ in 0..<2 {
            clock.advance(seconds: 86_401)
            #expect(try await library.nextLostVideo()?.tweets == ["100"])
            #expect(try await library.fillLostVideos(item, from: []) == false)
        }
        clock.advance(seconds: 86_401)
        #expect(try await library.nextLostVideo() == nil)

        // 装上这一版以前存的
        try agent.sql("DELETE FROM settings WHERE key LIKE 'x-lost-videos%'")
        try agent.sql("UPDATE prompts SET edited = '[\"picture\"]'")
        await library.findLostVideos()
        #expect(try await library.nextLostVideo()?.item == item)
        #expect(try await library.fillLostVideos(item, from: [L.tweet("100", media: [video])]))
        #expect(try await Self.roles(agent) == [.cover], "防：用户自己挑的图被换掉")
        await library.findLostVideos()
        #expect(try await library.nextLostVideo() == nil)
    }
}
