import Foundation
import Shared
import Testing
@testable import Agent

// 什么时候转、几条一起转（视频转文字第 04 张，规格 .scratch/视频转文字/spec.md 用户故事 6、8）：设置里选「下载完视频马上转」，
// 视频下好（新存的、补下载的、另下一档的）就排上、转好；选「我自己点了才转」不排。列表多选「更多 → 转写」把几条里的视频一起排上，
// 转过的跳过、说跳过了几个。用本机的假语音识别服务和假图片服务（视频见 TranscribeTests），不调真接口。
@Suite struct TranscribeWhenTests {
    @Test("设置：开始时机默认「手动」；存的时候写了才改，填服务的窗口不写就不动；上一版存的照旧读得出")
    func setting() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.transcribeSettings().when == .manual)
        _ = try await agent.saveTranscribe(url: "http://127.0.0.1:9/v1", key: nil, when: .downloaded)
        #expect(try await agent.transcribeSettings().when == .downloaded)
        _ = try await agent.saveTranscribe(url: "http://127.0.0.1:9/v2", key: nil)
        let kept = try await agent.transcribeSettings()
        #expect(kept.when == .downloaded && kept.url == "http://127.0.0.1:9/v2", "防：在窗口里改了地址，「马上转」被改回自己点")
        let bad = try await agent.send("POST", TranscribeAPI.settings, body: Data(#"{"engine":"online","url":"","model":"","when":"later"}"#.utf8), origin: nil)
        #expect(bad.status == 400, "\(bad.body)")

        // v0.4.124 存的设置里没有这一项：照旧读得出服务，当自己点（防：升级以后设好的服务没了）
        try agent.sql(#"UPDATE settings SET value = '{"engine":"online","model":"whisper-1","url":"https:\/\/api.openai.com\/v1"}' WHERE key = 'transcribe'"#)
        let old = try await agent.transcribeSettings()
        #expect(old.engine == .online && old.model == "whisper-1" && old.ready && old.when == .manual, "\(old)")
    }

    @Test("选「手动」：新收进来的视频下好了也不排")
    func manualWaits() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, when: .manual)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript() == nil && ai.heard.isEmpty)
    }

    @Test("选「下载后自动开始」：新收进来的视频下好就转，评论里的不自动转；另下一档、再抓一遍不再转；服务没设好不排")
    func downloadedStarts() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, when: .downloaded)
        let talking = FakeTweets.tweet("101", handle: "bob", text: "@tester 会说话的评论", replyTo: "100")
            .setting(["legacy", "extended_entities", "media"], .array([TranscribeTests.video(images, id: "101", clip: "b", poster: "640x360")]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images), talking]))
        await agent.downloaded()
        try await agent.transcribed()
        #expect(try await agent.videos().map(\.transcript) == [TranscribeTests.done(), nil],
                "防：评论里别人发的视频也自动往按次收费的服务送")
        #expect(TranscribeTests.sizes.map { images.requests("/talk/\($0)/a.mp4") } == [0, 0, 1], "转的是下好的那份，没再去原网站拿")
        #expect(images.requests("/talk/1280x720/b.mp4") == 1, "检查自己的准备：评论里的视频也下好了")

        // 另下一档（换掉原来那份）、再抓一遍：转过了，不再问服务
        let picked = try await agent.send("POST", VideoAPI.download, body: Data(#"{"id": 1, "file": "2.mp4", "lines": 360}"#.utf8), origin: nil)
        #expect(picked.status == 200, "\(picked.body)")
        await agent.downloaded()
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images), talking]))
        await agent.downloaded()
        try await agent.transcribed()
        #expect(images.requests("/talk/640x360/a.mp4") == 1, "检查自己的准备：另下的那档下了")
        #expect(ai.heard.count == 3, "防：换一档、再抓一遍又从头转一遍，多花一回钱")

        // 服务没设好（地址空着）：选着马上转也不排（不然一直「排着」）
        _ = try await agent.saveTranscribe(url: "", key: nil)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "200", [TranscribeTests.tweet(images, id: "200")]))
        await agent.downloaded()
        #expect(try agent.rows("SELECT COUNT(*) FROM transcriptions") == [[.integer(0)]])
    }

    @Test("选「下载后自动开始」：没下的视频另下一档，下好了也排上")
    func pickStarts() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false, transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, when: .downloaded)
        let picked = try await agent.send("POST", VideoAPI.download, body: Data(#"{"id": 1, "file": "2.mp4", "lines": 360}"#.utf8), origin: nil)
        #expect(picked.status == 200, "\(picked.body)")
        await agent.downloaded()
        try await agent.transcribed()
        #expect(try await agent.transcript() == TranscribeTests.done())
        #expect(images.requests("/talk/640x360/a.mp4") == 1 && images.requests("/talk/320x180/a.mp4") == 0, "转的是另下好的那份，没临时去拿最小的")
    }

    @Test("选「下载后自动开始」：补下载下好的视频也排上")
    func backfillStarts() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false, transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, when: .downloaded)
        #expect(try agent.rows("SELECT COUNT(*) FROM transcriptions") == [[.integer(0)]], "关着下载：视频没下，不排")

        try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.x.id]))
        let started = try await agent.send("POST", BackfillAPI.start, body: Data(#"{"images": ["x"], "videos": ["x"]}"#.utf8), origin: nil)
        #expect(started.status == 200, "\(started.body)")
        await agent.backfilled()
        try await agent.transcribed()
        #expect(try await agent.transcript() == TranscribeTests.done())
        #expect(images.requests("/talk/1280x720/a.mp4") == 1 && images.requests("/talk/320x180/a.mp4") == 0, "转的是补下好的那份")
    }

    @Test("几条一起转：几条里的视频都排上，转过的跳过、说跳过几个；没有视频的、不在了的不算；没设好回 428；写错的拒收、只给窗口")
    func many() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        let talking = FakeTweets.tweet("101", handle: "bob", text: "@tester 会说话的评论", replyTo: "100")
            .setting(["legacy", "extended_entities", "media"], .array([TranscribeTests.video(images, id: "101", clip: "b", poster: "640x360")]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images), talking]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "200", [TranscribeTests.tweet(images, id: "200")]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "300", [FakeTweets.tweet("300", text: "没有视频")]))
        await agent.downloaded()

        #expect(try await many(agent, [1, 2]).status == TranscribeAPI.noEngineStatus)
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await agent.startTranscribe(id: 2).status == 200)
        await agent.agent.transcriber.idle()

        let reply = try await many(agent, [1, 2, 3, 99])
        #expect(reply.status == 200, "\(reply.body)")
        // 第 1 条两个视频（第一条一个、评论一个）排上，第 2 条转过了跳过，第 3 条没有视频、第 99 条不在了都不算
        #expect(try WindowAPI.decoder.decode(TranscribeAPI.Queued.self, from: reply.data) == TranscribeAPI.Queued(queued: 2, skipped: 1))
        await agent.agent.transcriber.idle()
        #expect(try await agent.videos(id: 1).map { $0.transcript?.state } == [.done, .done], "防：评论里的视频漏了")
        #expect(ai.heard.count == 9, "第 2 条三段、第 1 条两个视频各三段，转过的没再问")

        // 再点一回：都转过了
        #expect(try WindowAPI.decoder.decode(TranscribeAPI.Queued.self, from: try await many(agent, [1, 2]).data) == TranscribeAPI.Queued(queued: 0, skipped: 3))
        for (body, status) in [(#"{"ids":[]}"#, 400), (#"{"ids":[0]}"#, 400), (#"{"ids":"1"}"#, 400), (#"{"ids":[1],"x":1}"#, 400), ("[1]", 400)] {
            let bad = try await agent.send("POST", TranscribeAPI.startMany, body: Data(body.utf8), origin: nil)
            #expect(bad.status == status, "\(body)：\(bad.body)")
        }
        #expect(try await agent.send("POST", TranscribeAPI.startMany, body: Data(#"{"ids":[1]}"#.utf8), origin: "chrome-extension://abc").status == 403)
        #expect(try await agent.get(TranscribeAPI.startMany).status == 405)
    }

    func many(_ agent: TestAgent, _ ids: [Int64]) async throws -> TestAgent.Reply {
        try await agent.send("POST", TranscribeAPI.startMany, body: try JSONEncoder().encode(TranscribeAPI.Many(ids: ids)), origin: nil)
    }
}
