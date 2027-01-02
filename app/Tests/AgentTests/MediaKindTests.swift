import Foundation
import Shared
import Testing
@testable import Agent

// 下载媒体：图片、视频分开勾（待定第 59 张）。存一条带视频的推文（有视频封面、一张图、一个视频），看各下了哪几样；
// 以前只记着「勾了哪几个来源」的，两样都算勾着；只关视频时排着的、已经下好的、补下载都只动视频。
@Suite struct MediaKindTests {
    struct Combo: Sendable, CustomTestStringConvertible {
        let images: Bool
        let videos: Bool
        var testDescription: String { "图片\(images ? "勾着" : "没勾")、视频\(videos ? "勾着" : "没勾")" }
    }

    @Test("图片、视频各勾没勾：勾着的才下，没勾的只记原地址；视频封面跟着图片（防：只想留视频，图片照样占地方）", arguments: [
        Combo(images: true, videos: true), Combo(images: true, videos: false), Combo(images: false, videos: true), Combo(images: false, videos: false),
    ]) func combinations(_ combo: Combo) async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        #expect(try await put(agent, images: combo.images, videos: combo.videos).status == 200)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await agent.downloaded()

        #expect(try Self.states(agent) == ["1.webp": combo.images ? "done" : "remote", "2.mp4": combo.videos ? "done" : "remote", "3.webp": combo.images ? "done" : "remote"])
        #expect(images.requests("/photo/800x600.jpg") == (combo.images ? 1 : 0) && images.requests("/vid/1280x720/a.mp4") == (combo.videos ? 1 : 0))
        let text = try agent.contents(try #require(try agent.items().first?["folder"]?.text))
        #expect(text.contains(combo.videos ? "![视频](视频/2.mp4)" : "![视频](\(images.url("/vid/1280x720/a.mp4")))"))
        #expect(text.contains(combo.images ? "](图片/3.webp)" : "](\(images.url("/photo/800x600.jpg")))"))
        // 设置里「还有几张没下」只数勾着的那一样
        let state = try WindowAPI.decoder.decode(BackfillAPI.State.self, from: try await agent.get(BackfillAPI.state).data)
        #expect(state.missing.images == 0 && state.missing.videos == 0)
    }

    @Test("以前只记着勾了哪几个来源的资料库：图片、视频都算勾着，不用重设；改过以后存的那一行旧版本也读得懂") func oldSetting() async throws {
        let first = try await TestAgent.start(downloadMedia: false)
        // 先看一眼：后台刚起来会自己记一份默认的，等它记完再换成旧的样子，不然两边抢着写
        _ = try await first.get(SettingsAPI.settings)
        try first.sql("INSERT OR REPLACE INTO settings (key, value) VALUES ('media_download', '{\"enabled\":true,\"sources\":[\"x\"]}')")
        first.stop(keepLibrary: true)
        let agent = try await TestAgent.start(library: first.library)
        defer { agent.stop() }
        func ticked() async throws -> JSONValue { try await agent.get(SettingsAPI.settings).body["media_download"] }
        // Instagram、GitHub 的图片是后来加的、默认就勾着（Instagram这条线第 04 张、GitHub这条线第 18 张）
        let both = JSONValue.array([.string("x"), .string("ins")])
        #expect(try await ticked() == .object(["enabled": .bool(true), "images": .array(["x", "ins", "github"].map(JSONValue.string)), "videos": both]))
        #expect(try await put(agent, images: true, videos: false).status == 200)
        #expect(try await ticked() == .object(["enabled": .bool(true), "images": .array([.string("x")]), "videos": .array([])]))
        let saved = try #require(try agent.rows("SELECT value FROM settings WHERE key = 'media_download'").first?[0].text)
        #expect(try JSONDecoder().decode(JSONValue.self, from: Data(saved.utf8))["sources"] == .array([.string("x")]), "回退到以前的版本照这一项读")
    }

    @Test("只关视频：还排着的视频不下了、图片照下；删掉已下载的只删视频；补的时候只补图片（防：想腾地方删视频，图片也没了）") func videosOnly() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await agent.downloaded()
        #expect(try Self.states(agent) == ["1.webp": "done", "2.mp4": "done", "3.webp": "done"])
        let folder = agent.library.appending(path: try #require(try agent.items().first?["folder"]?.text))
        let video = folder.appending(path: "视频/2.mp4"), photo = folder.appending(path: "图片/3.webp")

        // 量、删：只有视频那一个文件
        #expect(try await put(agent, images: true, videos: false).status == 200)
        let onlyVideos = #"{"images": [], "videos": ["x"]}"#, onlyImages = #"{"images": ["x"], "videos": []}"#
        let local = try WindowAPI.decoder.decode(BackfillAPI.Local.self, from: try await send(agent, BackfillAPI.local, onlyVideos).data)
        #expect(local.files == 1)
        let freed = try WindowAPI.decoder.decode(BackfillAPI.Local.self, from: try await send(agent, BackfillAPI.remove, onlyVideos).data)
        #expect(freed == local)
        #expect(!FileManager.default.fileExists(atPath: video.path) && FileManager.default.fileExists(atPath: photo.path))
        #expect(try Self.states(agent) == ["1.webp": "done", "2.mp4": "remote", "3.webp": "done"])

        // 补：只问图片时没有要补的，问视频是一个；点了补图片，视频也不去下
        func plan(_ body: String) async throws -> BackfillAPI.Plan {
            try WindowAPI.decoder.decode(BackfillAPI.Plan.self, from: try await send(agent, BackfillAPI.plan, body).data)
        }
        #expect(try await plan(onlyImages).isEmpty)
        let missing = try await plan(onlyVideos)
        #expect(missing.videos == 1 && missing.images == 0)
        _ = try await send(agent, BackfillAPI.start, onlyImages)
        await agent.backfilled()
        #expect(try Self.states(agent)["2.mp4"] == "remote" && images.requests("/vid/1280x720/a.mp4") == 1)
        _ = try await send(agent, BackfillAPI.start, onlyVideos)
        await agent.backfilled()
        #expect(try Self.states(agent)["2.mp4"] == "done")
    }

    @Test("关视频时还在排队的视频改成只记地址，排着的图片照旧等着下") func stopsQueuedVideos() async throws {
        let root = TestTemp.root.appending(path: "himind-media-kinds-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try Library(root: root)  // 没有下载工人：存下的都还在排队
        try await library.setMediaDownload(.init(enabled: true, sources: ["x"]))
        let tweet = ListFixtures.tweet("100", media: [ListFixtures.video(poster: "https://images.example/poster.jpg", variants: [("https://images.example/vid/1280x720/a.mp4", 2_176_000)])])
        _ = try await library.collect(FakeTweets.capture(FakeTweets.collect(root: "100", [tweet])))
        func queued() async throws -> [String] {
            try await library.pendingDownloads(limit: 10, skipping: []).map(\.url).filter { $0.hasPrefix("https://images.example/") }.sorted()
        }
        #expect(try await queued() == ["https://images.example/poster.jpg", "https://images.example/vid/1280x720/a.mp4"])
        try await library.setMediaDownload(.init(enabled: true, images: ["x"], videos: []))
        #expect(try await queued() == ["https://images.example/poster.jpg"])
        #expect(try await library.detail(1)?.root.media.first?.video?.state == .remote)
    }

    // MARK: - 小工具

    static func tweet(_ images: FakeImageServer) -> JSONValue {
        VideoDownloadTests.tweet(images, extra: [ListFixtures.photo(images.url("/photo/800x600.jpg"), width: 800, height: 600)])
    }

    static func states(_ agent: TestAgent) throws -> [String: String] {
        Dictionary(uniqueKeysWithValues: try agent.rows("SELECT name, state FROM files").map { ($0[0].text ?? "", $0[1].text ?? "") })
    }

    func put(_ agent: TestAgent, images: Bool, videos: Bool) async throws -> TestAgent.Reply {
        let ids = { (on: Bool) in JSONValue.array(on ? [.string("x")] : []) }
        let body = try JSONValue.object(["media_download": .object(["enabled": .bool(true), "images": ids(images), "videos": ids(videos)])]).encoded()
        return try await agent.send("PUT", SettingsAPI.settings, body: body, origin: nil)
    }

    func send(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }
}
