import Foundation
import Shared
import Testing
@testable import Agent

// Instagram 的视频文字（Instagram这条线第 07 张）：短视频那一段、几张里夹着的每一段，照各来源共用的那一套转。
// 库里记的是不变的地址（InsMedia），没下的临时拿时换成带签名的。假的语音识别服务、会说话的 3 秒假视频，不连 Instagram。
// 防：拿不变的地址当视频去要；重新抓取地址全换了，转好的对不上；没有声音的也排进去、转一回败一回；过期了只说「转写失败」不说怎么办。
@Suite struct InsTranscribeTests {
    typealias F = FakeIns
    static let clip = "/talk/720x1280/a.mp4", other = "/talk/720x1280/b.mp4"

    private func start(_ ai: FakeAIServer, off: Bool = false, when: TranscribeAPI.When? = nil) async throws -> TestAgent {
        let agent = try await TestAgent.start(downloadMedia: false, transcribeChunk: 1, sources: F.sources)
        if off { try await agent.agent.library.setMediaDownload(.init(enabled: false, sources: [])) }
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, when: when)
        return agent
    }

    private func save(_ agent: TestAgent, _ raw: JSONValue, action: String = "save") async throws -> Int64 {
        #expect(try await agent.post("/v1/collect", F.collect(action, raw: raw)).status == 200)
        await agent.downloaded()
        return try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    private func reel(_ images: FakeImageServer, round: Int = 1, days: Double = 4) -> JSONValue {
        let taken = F.Taken(host: images.url(""), round: round, days: days)
        return taken.post([taken.video("7000000000000000021", cover: "/photo/720x1280.jpg", Self.clip)], type: "clips")
    }

    private func note(_ agent: TestAgent, _ id: Int64) async throws -> NoteAPI.Reply {
        try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
    }

    private func folder(_ agent: TestAgent) throws -> String { try #require(try agent.items().first?["folder"]?.text) }

    @Test("短视频：开着「下载后自动开始」的下好就转，用本机那份；内容.md 写在视频下面、评论上面，搜得到；重新抓取地址全换了，转好的还在")
    func reelTranscribed() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await start(ai, when: .downloaded)
        defer { agent.stop() }
        let id = try await save(agent, reel(images))
        try await agent.transcribed()
        #expect(ai.heard.map(\.file) == ["1.m4a", "2.m4a", "3.m4a"])
        #expect(images.requests(Self.clip) == 1, "转的时候用本机那份，不再去取")
        let expected = "![视频](视频/2.mp4)\n\n" + TranscribeSourcesTests.section + "\n## 评论\n"
        let text = try agent.contents(folder(agent))
        #expect(text.contains(expected), "\(text)")
        #expect(try await TranscribeTests().search(agent, "第 2 段") == [id])
        let video = try #require(try await note(agent, id).video)
        #expect(video.transcript?.state == .done && video.transcript?.segments == TranscribeTests.segments && video.silent == nil)

        _ = try await save(agent, reel(images, round: 2), action: "refresh")
        await agent.agent.transcriber.idle()
        #expect(try agent.contents(folder(agent)).contains(expected), "防：签名变了就当成另一个视频")
        #expect(try await note(agent, id).video?.transcript?.state == .done)
        #expect(ai.heard.count == 3, "转过的不再转")
    }

    @Test("没下的：换成带签名的临时拿一份，转完不留在收藏里；过期了的不去要，写明重新抓取，抓过再点就转好")
    func borrowed() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await start(ai, off: true)
        defer { agent.stop() }
        let id = try await save(agent, reel(images, days: -1))
        #expect(try await agent.startTranscribe(id: id, file: "2.mp4").status == 200)
        await agent.agent.transcriber.idle()
        let failed = try #require(try await note(agent, id).video?.transcript)
        #expect(failed.state == .failed && failed.error == InsMedia.expired, "\(failed)")
        #expect(images.requests(Self.clip) == 0 && ai.heard.isEmpty)

        _ = try await save(agent, reel(images, round: 2), action: "refresh")
        #expect(try await agent.startTranscribe(id: id, file: "2.mp4").status == 200)
        await agent.agent.transcriber.idle()
        let video = try #require(try await note(agent, id).video)
        #expect(video.transcript?.segments == TranscribeTests.segments && video.state == .remote, "\(video)")
        #expect(images.requests(Self.clip) == 1)
        let kept = agent.library.appending(path: try folder(agent)).appending(path: "视频")
        #expect(!FileManager.default.fileExists(atPath: kept.path), "临时拿的转完就删")
    }

    @Test("几张里夹着三段、中间那段没有声音：另外两段各转各的，标第几个照三段一起数；没有声音的带着记号，一起转写时不排、单点也不收")
    func severalClips() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await start(ai)
        defer { agent.stop() }
        let taken = F.Taken(host: images.url(""))
        let id = try await save(agent, taken.post([
            taken.photo("7000000000000000011", "/photo/1080x1350.jpg"),
            taken.video("7000000000000000012", cover: "/photo/720x1280.jpg", Self.clip),
            taken.video("7000000000000000013", cover: "/photo/720x1281.jpg", "/mute/720x1280/a.mp4", sound: false),
            taken.video("7000000000000000014", cover: "/photo/720x1282.jpg", Self.other),
        ]))
        let before = try await note(agent, id).images.map(\.video)
        #expect(before.map { $0?.file } == [nil, "5.mp4", "6.mp4", "7.mp4"])
        #expect(before.map { $0?.silent } == [nil, nil, true, nil] && before.allSatisfy { $0?.transcript == nil })
        #expect(try await agent.startTranscribe(id: id, file: "7.mp4").status == 200)
        await agent.agent.transcriber.idle()
        #expect(try await note(agent, id).images.map { $0.video?.transcript?.state } == [nil, nil, nil, .done])
        let text = try agent.contents(folder(agent))
        #expect(text.contains("## 视频文字\n\n### 第 3 个视频\n\n[00:00] 第 1 段"), "\(text)")

        let queued = try await agent.agent.library.enqueueTranscriptions([id], youtube: false)
        #expect(queued.queued == 1 && queued.skipped == 1, "防：没有声音的也排进去，转一回败一回：\(queued)")
        #expect(try await agent.startTranscribe(id: id, file: "6.mp4").status == 404)
    }

    @Test("校对时告诉模型：视频在 Instagram 上的一条帖子里，谁发的、正文写了什么；没有声音的一段都不列")
    func about() throws {
        let taken = F.Taken()
        let adapter = InsAdapter()
        let spoken = adapter.speechVideos(in: .object(["raw": taken.mixed()]))
        #expect(spoken.map(\.url) == [F.address("7000000000000000012", video: true)] && spoken.first?.own == true)
        let post = try #require(spoken.first?.post)
        #expect(post.place == .ins && post.author == "虚构的港口（@\(F.handle)）" && post.text == F.text && post.title == nil, "\(post)")
        #expect(adapter.speechVideos(in: .object(["raw": taken.reel(sound: false)])).isEmpty)
    }
}
