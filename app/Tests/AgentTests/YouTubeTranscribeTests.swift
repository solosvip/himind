import Foundation
import Shared
import Testing
@testable import Agent

// 没有字幕的 YouTube 视频转文字（YouTube这条线第 08 张）：先下 YouTube 工具（用户答应了才下），用 yt-dlp 临时下这条的声音，转完删掉。
// 假的 GitHub、假 yt-dlp（FakeYouTubeTools）、假的语音识别服务（FakeAIServer），不连真的 GitHub、YouTube，不碰真的 Chrome。
// 防：没答应就下工具；一上来就借 Chrome 的登录、要登录了也不借；有字幕的被拿去另转；YouTube 改了以后一直下不了（不看新版）；
// 换新版下到一半、校验码不对时把能用的旧版弄坏；几条一起转写时替用户下工具。
@Suite struct YouTubeTranscribeTests {
    typealias F = FakeYouTube
    static let api = "/repos/yt-dlp/yt-dlp/releases/latest"

    /// 存一个没有字幕的视频、设好网上的转写服务
    static func start(_ tools: FakeYouTubeTools, _ ai: FakeAIServer, clock: TestClock? = nil) async throws -> TestAgent {
        let agent = try await TestAgent.start(clock: clock, downloadMedia: false, transcribeChunk: 1, youtubeTools: tools)
        _ = try await agent.post("/v1/collect", F.collect(raw: F.raw(captions: nil)))
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        return agent
    }

    static func status(_ agent: TestAgent) async throws -> YouTubeToolsAPI.Status {
        try WindowAPI.decoder.decode(YouTubeToolsAPI.Status.self, from: try await agent.get(YouTubeToolsAPI.status, origin: nil).data)
    }

    /// 等下载、换新版那一回做完（设置里点了以后马上回，进度再问）
    static func settled(_ agent: TestAgent) async throws -> YouTubeToolsAPI.Status {
        for _ in Patience() {
            let now = try await status(agent)
            if now.state != .downloading { return now }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut) YouTube 工具下完")
        return try await status(agent)
    }

    static func act(_ agent: TestAgent, _ action: String, origin: String? = nil) async throws -> TestAgent.Reply {
        try await agent.send("POST", YouTubeToolsAPI.status, body: try JSONValue.object(["action": .string(action)]).encoded(), origin: origin)
    }

    static func transcript(_ agent: TestAgent) async throws -> ItemDetail.Transcript? {
        try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=1").data).transcript
    }

    @Test("点「转写」：工具没下好先说要下（412），不下也不排；答应了排上，下好工具、临时下声音转文字，谁转的照记，内容.md 有视频文字；先不借 Chrome 的登录")
    func firstTime() async throws {
        let (ai, tools) = (try FakeAIServer.start(), try await FakeYouTubeTools.start())
        defer { ai.stop(); tools.stop() }
        let agent = try await Self.start(tools, ai)
        defer { agent.stop() }
        #expect(try await Self.status(agent).state == .missing)

        let asked = try await agent.startTranscribe(file: F.videoId)
        #expect(asked.status == YouTubeToolsAPI.needStatus && asked.body["error"].string == YouTubeToolsAPI.need, "\(asked.body)")
        #expect(try agent.rows("SELECT COUNT(*) FROM transcriptions") == [[.integer(0)]] && tools.requests(Self.api) == 0, "防：没答应就排上、就下工具")

        #expect(try await agent.startTranscribe(file: F.videoId, tools: true).status == 200)
        await agent.agent.transcriber.idle()
        let saved = YouTubeCaptionsTests.transcripts(agent)
        #expect(saved[F.url] == TranscribeTests.segments && saved.models[F.url]?.transcribed == FakeAIServer.model)
        #expect(ai.heard.map(\.file) == ["1.m4a", "2.m4a", "3.m4a"], "3 秒的声音切成三段交出去（声音盒子重装过，时长照实际的）")
        #expect(try agent.contents(YouTubeCaptionsTests.folder).contains("## 视频文字\n\n[00:00] 第 1 段"))
        let ran = tools.ran()
        #expect(ran.count == 1 && ran[0].contains("-f 140/bestaudio[ext=m4a]") && ran[0].hasSuffix("-- \(F.url)") && !ran[0].contains("--cookies-from-browser"))
        let runtime = agent.library.appending(path: "运行环境/YouTube 工具")
        #expect(ran[0].contains("--js-runtimes deno:\(runtime.appending(path: "deno").path)"))
        let status = try await Self.status(agent)
        #expect(status.state == .ready && status.ytdlp == "2026.12.12" && status.deno == "2.9.9" && status.checkedAt != nil && status.error == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: runtime.path).sorted() == ["deno", "yt-dlp", "版本.json"], "下到一半的、压缩包都不留")

        // 下好了：再点不用答应，有字幕的照旧不另转
        #expect(try await agent.startTranscribe(file: F.videoId).status == 200)
        await agent.agent.transcriber.idle()
        _ = try await agent.post("/v1/collect", F.collect("refresh"))
        let captioned = try await agent.startTranscribe(file: F.videoId, tools: true)
        #expect(captioned.status == 409 && (captioned.body["error"].string ?? "").contains("平台字幕"), "\(captioned.body)")
    }

    @Test("要登录：先不带登录下，YouTube 说要登录再借 Chrome 的登录下；借了还要登录的写清「请在 Chrome 里登录」，能重试；视频没了写原视频已不可访问")
    func login() async throws {
        let (ai, tools) = (try FakeAIServer.start(), try await FakeYouTubeTools.start())
        defer { ai.stop(); tools.stop() }
        let agent = try await Self.start(tools, ai)
        defer { agent.stop() }
        tools.mode("login")
        #expect(try await agent.startTranscribe(file: F.videoId, tools: true).status == 200)
        await agent.agent.transcriber.idle()
        #expect(YouTubeCaptionsTests.transcripts(agent)[F.url] == TranscribeTests.segments)
        let ran = tools.ran()
        #expect(ran.count == 2 && !ran[0].contains("--cookies-from-browser") && ran[1].contains("--cookies-from-browser chrome"), "\(ran)")

        tools.mode("always")
        #expect(try await agent.startTranscribe(file: F.videoId).status == 200)
        await agent.agent.transcriber.idle()
        let failed = try await Self.transcript(agent)
        #expect(failed?.state == .failed && (failed?.error ?? "").contains("请在 Chrome 里登录 YouTube"), "\(String(describing: failed))")

        tools.mode("gone")
        #expect(try await agent.startTranscribe(file: F.videoId).status == 200, "没转成的能重试")
        await agent.agent.transcriber.idle()
        #expect(try await Self.transcript(agent)?.error == Library.videoGone)
    }

    @Test("YouTube 改了、旧的 yt-dlp 下不了：上回看新版一小时以前的，先换上新版再试一回，只换 yt-dlp（Deno 不重下）")
    func newerYtdlp() async throws {
        let (ai, tools, clock) = (try FakeAIServer.start(), try await FakeYouTubeTools.start(), TestClock())
        defer { ai.stop(); tools.stop() }
        let agent = try await Self.start(tools, ai, clock: clock)
        defer { agent.stop() }
        #expect(try await Self.act(agent, "download").status == 200)
        #expect(try await Self.settled(agent).state == .ready)

        tools.mode("broken 2026.12.12")
        tools.release(ytdlp: "2026.12.20")
        clock.advance(hours: 2)
        #expect(try await agent.startTranscribe(file: F.videoId).status == 200)
        await agent.agent.transcriber.idle()
        let after = try await Self.transcript(agent)
        #expect(YouTubeCaptionsTests.transcripts(agent)[F.url] == TranscribeTests.segments, "\(String(describing: after))")
        let status = try await Self.status(agent)
        #expect(status.ytdlp == "2026.12.20" && status.deno == "2.9.9")
        #expect(tools.requests("/dl/deno/2.9.9") == 1 && tools.requests("/dl/yt-dlp/2026.12.20") == 1)
        #expect(tools.ran().count == 2)
    }

    @Test("工具：一周内要用不问 GitHub，过了一周要用时后台看一回、这回先用手上的；Deno 校验码对不上不用、写清原因，旧的照用；点「检查更新」换上")
    func updates() async throws {
        let (ai, tools, clock) = (try FakeAIServer.start(), try await FakeYouTubeTools.start(), TestClock())
        defer { ai.stop(); tools.stop() }
        let agent = try await Self.start(tools, ai, clock: clock)
        defer { agent.stop() }
        #expect(try await Self.act(agent, "update").status == 200)
        #expect(try await Self.status(agent).state == .missing, "没下过的「检查更新」不替用户下")
        #expect(try await Self.act(agent, "download").status == 200)
        #expect(try await Self.settled(agent).state == .ready)
        #expect(try await Self.act(agent, "download", origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await Self.act(agent, "delete").status == 400)

        clock.advance(days: 6)
        #expect(try await agent.startTranscribe(file: F.videoId).status == 200)
        await agent.agent.transcriber.idle()
        #expect(tools.requests(Self.api) == 1, "一周内不问")

        tools.release(deno: "2.9.10")
        tools.brokenDeno(true)
        clock.advance(days: 2)
        #expect(try await agent.startTranscribe(file: F.videoId).status == 200)
        await agent.agent.transcriber.idle()
        let used = try await Self.transcript(agent)
        // 假服务第二回转出来的是第 4 到 6 段
        #expect(used?.state == .done && used?.segments == TranscribeTests.segments(from: 4), "这回先用手上的：\(String(describing: used))")
        let kept = try await Self.settled(agent)
        #expect(tools.requests(Self.api) == 2)
        #expect(kept.state == .ready && kept.deno == "2.9.9" && (kept.error ?? "").contains("校验"), "\(kept)")

        tools.brokenDeno(false)
        #expect(try await Self.act(agent, "update").status == 200)
        let updated = try await Self.settled(agent)
        #expect(updated.deno == "2.9.10" && updated.ytdlp == "2026.12.12" && updated.error == nil)
        #expect(tools.requests("/dl/yt-dlp/2026.12.12") == 1, "没新版的那样不重下")
    }

    @Test("头一回没下成：状态写没成和原因，转写那一行写清，点重试能下好；几条一起转写不替用户下，下好了才排上没字幕的")
    func firstFailure() async throws {
        let (ai, tools) = (try FakeAIServer.start(), try await FakeYouTubeTools.start())
        defer { ai.stop(); tools.stop() }
        let agent = try await Self.start(tools, ai)
        defer { agent.stop() }
        let many = try JSONValue.object(["ids": .array([.int(1)])]).encoded()
        let skipped = try await agent.send("POST", TranscribeAPI.startMany, body: many, origin: nil)
        #expect(skipped.body["queued"].int == 0 && tools.requests(Self.api) == 0, "\(skipped.body)")

        tools.brokenDeno(true)
        #expect(try await agent.startTranscribe(file: F.videoId, tools: true).status == 200)
        await agent.agent.transcriber.idle()
        let failed = try await Self.transcript(agent)
        #expect(failed?.state == .failed && (failed?.error ?? "").contains("YouTube 工具下载失败"), "\(String(describing: failed))")
        let status = try await Self.status(agent)
        #expect(status.state == .failed && status.error != nil)

        tools.brokenDeno(false)
        #expect(try await agent.startTranscribe(file: F.videoId, tools: true).status == 200)
        await agent.agent.transcriber.idle()
        #expect(YouTubeCaptionsTests.transcripts(agent)[F.url] == TranscribeTests.segments)
        #expect(try await Self.status(agent).state == .ready)
    }
}
