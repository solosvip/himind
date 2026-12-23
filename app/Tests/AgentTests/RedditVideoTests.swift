import AVFoundation
import Foundation
import Shared
import Testing
@testable import Agent

// Reddit 的视频帖（Reddit这条线第 04 张）：记视频编号；在线放不过期的 HLS；照设置「下载媒体」下的时候照 DASH 清单挑最清楚的画面和声音，
// 各下一份、原样合成一个 mp4（没有声音的只下画面）；转写照视频转文字那一套，没下的临时拿最小那档。
// 视频从本机的假视频服务取（FakeRedditVideo：一份画面、一份声音），不连 Reddit。
// 防：下回来只有画面没声音、挑了 Mac 放不了的 VP9、没勾也去下；详情、内容.md 给播放器放不了的 DASH 清单；转写说此来源不支持。
@Suite struct RedditVideoTests {
    typealias F = FakeReddit
    static let folder = RedditCollectTests.folder

    private static func start(_ server: FakeImageServer, chunk: Double = 600) async throws -> TestAgent {
        try await TestAgent.start(downloadMedia: false, transcribeChunk: chunk,
                                  sources: F.sources(imageHost: server.url("/"), videoHost: server.url("/vreddit/")))
    }

    private static func save(_ agent: TestAgent, _ id: String = "fakevid01") async throws -> Int64 {
        #expect(try await agent.post("/v1/collect", F.collect(raw: F.raw(post: F.videoPost(id)))).status == 200)
        await agent.downloaded()
        return try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    @Test("挑档：画面要最清楚的 H.264（VP9 跳过）、声音要码率最高的；转文字临时拿的要最小的；没有声音那组的只给画面；读不懂、没有能用的画面不给")
    func picks() throws {
        let base = try #require(URL(string: "https://v.redd.it/abc/DASHPlaylist.mpd"))
        let best = try #require(DashVideo.pick(Data(FakeRedditVideo.manifest(sound: true).utf8), base: base, smallest: false))
        #expect(best == .init(video: URL(string: "https://v.redd.it/abc/CMAF_720.mp4")!, audio: URL(string: "https://v.redd.it/abc/CMAF_AUDIO_128.mp4")))
        let least = try #require(DashVideo.pick(Data(FakeRedditVideo.manifest(sound: true).utf8), base: base, smallest: true))
        #expect(least.video.lastPathComponent == "CMAF_220.mp4" && least.audio?.lastPathComponent == "CMAF_AUDIO_64.mp4")
        #expect(DashVideo.pick(Data(FakeRedditVideo.manifest(sound: false).utf8), base: base, smallest: false)?.audio == nil)
        let vp9Only = FakeRedditVideo.manifest(sound: true).replacingOccurrences(of: "avc1", with: "vp09")
        #expect(DashVideo.pick(Data(vp9Only.utf8), base: base, smallest: false) == nil)
        #expect(DashVideo.pick(Data("<html>请先登录</html>".utf8), base: base, smallest: false) == nil)

        let smallest = try #require(DashVideo.Manifest("https://v.redd.it/abc/DASHPlaylist.mpd#smallest"))
        #expect(smallest.url == base && smallest.smallest)
        #expect(DashVideo.Manifest("https://v.redd.it/abc/DASHPlaylist.mpd")?.smallest == false)
        #expect(DashVideo.Manifest("https://v.redd.it/abc/HLSPlaylist.m3u8") == nil && DashVideo.Manifest("file:///x/DASHPlaylist.mpd") == nil)
    }

    @Test("勾着 Reddit 的视频：存的时候下最清楚那档的画面和声音，合成一个 3 秒、两条轨道的 视频/2.mp4；内容.md、详情、列表都指本机那一份")
    func downloads() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await Self.start(server)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.reddit.id]))
        let id = try await Self.save(agent)
        #expect(try files(agent, id) == ["1.webp done", "2.mp4 done"])
        let asked = ["DASHPlaylist.mpd", "CMAF_720.mp4", "CMAF_AUDIO_128.mp4", "CMAF_220.mp4", "CMAF_1080.mp4", "CMAF_AUDIO_64.mp4"]
        #expect(asked.map { server.requests("/vreddit/fakevid01/" + $0) } == [1, 1, 1, 0, 0, 0])
        #expect(try await tracks(agent) == [.video: 1, .audio: 1], "防：下回来只有画面没声音")

        let text = try agent.contents(Self.folder)
        #expect(text.contains("# A made-up post about small models\n\n![视频封面](图片/1.webp)\n![视频](视频/2.mp4)\n\nSmall models are"), "\(text)")
        let medium = try #require(try await detail(agent, id).root.media.last)
        #expect(medium.kind == .video && medium.width == 1280 && medium.file == "1.webp" && medium.state == .done)
        #expect(medium.video?.src?.hasPrefix("himind://files/item/\(id)/2.mp4") == true && medium.video?.state == .done && medium.video?.lines == 720)

        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=reddit&limit=10").data)
        let row = try #require(page.items.first)
        #expect(row.duration == "0:03" && row.media.map(\.kind) == [.video] && row.media.map(\.width) == [1280])
    }

    @Test("没勾：封面照样下（地址带签名），视频只记、不去取；详情在线放 HLS，内容.md 写 HLS；单独下这个视频以后在本机，两条轨道")
    func onDemand() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await Self.start(server)
        defer { agent.stop() }
        let id = try await Self.save(agent)
        let hls = server.url("/vreddit/fakevid01/HLSPlaylist.m3u8")
        #expect(try files(agent, id) == ["1.webp done", "2.mp4 remote"])
        #expect(server.requests("/vreddit/fakevid01/DASHPlaylist.mpd") == 0, "没勾不去取")
        #expect(try agent.contents(Self.folder).contains("![视频](\(hls))"), "防：内容.md 写播放器放不了的 DASH 清单")
        var medium = try #require(try await detail(agent, id).root.media.last)
        #expect(medium.video?.src == hls && medium.video?.state == .remote)

        let body = Data("{\"ids\": [\(id)], \"file\": \"2.mp4\"}".utf8)
        #expect(try await agent.send("POST", MediaAPI.download, body: body, origin: nil).status == 200)
        await agent.downloaded()
        #expect(try files(agent, id) == ["1.webp done", "2.mp4 done"])
        #expect(try await tracks(agent) == [.video: 1, .audio: 1])
        medium = try #require(try await detail(agent, id).root.media.last)
        #expect(medium.video?.src?.hasPrefix("himind://") == true)
    }

    @Test("没有声音的视频：清单里没有声音那组，只下画面、不去要声音，原样存")
    func mute() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await Self.start(server)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.reddit.id]))
        let id = try await Self.save(agent, "mutevid01")
        #expect(try files(agent, id) == ["1.webp done", "2.mp4 done"])
        #expect(try await tracks(agent) == [.video: 1])
        #expect(server.requests("/vreddit/mutevid01/CMAF_AUDIO_128.mp4") == 0)
    }

    @Test("转写：没下的点「转写」临时拿最小那档（画面 220、声音 64）合成来转，转完就删；视频文字在原帖下面、评论上面，搜得到；整理时说是 Reddit 的帖子")
    func transcribes() async throws {
        let (ai, server) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); server.stop() }
        let agent = try await Self.start(server, chunk: 1)
        defer { agent.stop() }
        let id = try await Self.save(agent)
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        let queued = try await agent.startTranscribe(id: id, file: "2.mp4")
        #expect(queued.status == 200, "防：Reddit 点了说「此来源暂不支持转写」：\(queued.body)")
        await agent.agent.transcriber.idle()
        #expect(ai.heard.map(\.file) == ["1.m4a", "2.m4a", "3.m4a"])
        #expect(["CMAF_220.mp4", "CMAF_AUDIO_64.mp4", "CMAF_720.mp4"].map { server.requests("/vreddit/fakevid01/" + $0) } == [1, 1, 0])
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: Self.folder).appending(path: "视频").path), "临时拿的转完就删")

        let text = try agent.contents(Self.folder)
        #expect(text.contains("\n\n" + TranscribeSourcesTests.section + "\n## 评论\n"), "\(text)")
        #expect(try await TranscribeTests().search(agent, "第 2 段") == [id])
        #expect(try await detail(agent, id).root.media.last?.video?.transcript != nil)
        let post = try #require(RedditAdapter().speechVideos(in: .object(["raw": F.raw(post: F.videoPost())])).first?.post)
        #expect(post.place == .reddit && post.title == "A made-up post about small models")
    }

    // MARK: - 小工具

    /// 「1.webp done」：文件名、状态
    private func files(_ agent: TestAgent, _ item: Int64) throws -> [String] {
        try agent.rows("SELECT name || ' ' || state FROM files WHERE item_id = \(item) ORDER BY CAST(name AS INTEGER)").compactMap { $0[0].text }
    }

    private func detail(_ agent: TestAgent, _ id: Int64) async throws -> ItemDetail.Detail {
        try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=\(id)").data)
    }

    /// 存下的 视频/2.mp4 里各种轨道几条
    private func tracks(_ agent: TestAgent) async throws -> [AVMediaType: Int] {
        let asset = AVURLAsset(url: agent.library.appending(path: Self.folder).appending(path: "视频/2.mp4"))
        let all = try await asset.load(.tracks)
        let length = try await asset.load(.duration).seconds
        #expect(abs(length - Double(FakeRedditVideo.seconds)) < 0.2, "时长照画面：\(length)")
        return Dictionary(all.map { ($0.mediaType, 1) }, uniquingKeysWith: +)
    }
}
