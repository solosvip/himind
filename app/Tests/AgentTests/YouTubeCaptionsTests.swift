import Foundation
import Shared
import Testing
@testable import Agent

// YouTube 的字幕当视频文字（YouTube这条线第 03 张）：存的时候写进 .视频文字.json（谁转的写「YouTube 人工字幕」「自动字幕」），
// 重新抓取字幕没变的不动整理稿、变了的换掉；开着「自动校对」的存完排上整理；不另转写。
// 防：字幕存不进视频文字（内容.md、搜索、整理、翻译都看不到）、重新抓取把整理稿冲掉、YouTube 的视频被拿去转写（没有可下的视频）。
@Suite struct YouTubeCaptionsTests {
    typealias F = FakeYouTube
    typealias S = ItemDetail.TranscriptSegment
    static let folder = YouTubeCollectTests.folder

    static func transcripts(_ agent: TestAgent) -> Transcripts {
        Transcripts.read(in: agent.library.appending(path: folder))
    }

    @Test("人工字幕：照句末标点并成一句句，只有换行的那行不要；写进视频文字，谁转的写「YouTube 人工字幕（en）」；搜得到字幕里的话")
    func manual() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let saved = Self.transcripts(agent)
        #expect(saved[F.url] == [S(start: 0, end: 3, text: "Small models are fine for notes."), S(start: 3.2, end: 5.2, text: "They run on a laptop.")])
        #expect(saved.models[F.url] == .init(transcribed: "YouTube 人工字幕（en）"))
        let found = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?q=laptop&limit=10").data)
        #expect(found.items.map(\.url) == [F.url])
    }

    @Test("自动字幕写「YouTube 自动字幕（en）」；没拿到字幕的照样收，没有视频文字这一节")
    func autoAndNone() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: F.raw(captions: F.captions(kind: "auto"))))
        #expect(Self.transcripts(agent).models[F.url] == .init(transcribed: "YouTube 自动字幕（en）"))

        let other = try await TestAgent.start(downloadMedia: false)
        defer { other.stop() }
        let reply = try await other.post("/v1/collect", F.collect(raw: F.raw(captions: nil)))
        #expect(reply.body["status"].string == "accepted")
        let text = try other.contents(Self.folder)
        #expect(Self.transcripts(other).isEmpty && !text.contains("## 视频文字"))
    }

    @Test("重新抓取：字幕没变的整理稿照留；字幕变了的换掉，整理稿作废；这回没拿到字幕的留着上回的")
    func refresh() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let dir = agent.library.appending(path: Self.folder)
        try Self.transcripts(agent).settingTidied(F.url, "整理好的两句话。", by: "假模型").write(to: dir)

        _ = try await agent.post("/v1/collect", F.collect("refresh"))
        #expect(Self.transcripts(agent).tidied[F.url] == "整理好的两句话。", "防：字幕一样也重写，把整理稿冲掉")
        _ = try await agent.post("/v1/collect", F.collect("refresh", raw: F.raw(captions: nil)))
        #expect(Self.transcripts(agent).tidied[F.url] == "整理好的两句话。")

        _ = try await agent.post("/v1/collect", F.collect("refresh", raw: F.raw(captions: F.captions(events: [F.event(0, 2_000, ["New words."])]))))
        let changed = Self.transcripts(agent)
        #expect(changed[F.url] == [S(start: 0, end: 2, text: "New words.")] && changed.tidied[F.url] == nil)
        #expect(try agent.contents(Self.folder).contains("## 视频文字\n\n[00:00] New words.\n"))
    }

    @Test("开着「自动校对」：存完把字幕交给「校对」的模型，交过去的带着视频在 YouTube、标题和简介；整理稿写进内容.md")
    func tidies() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = { TranscribeTidyTests.tidied($0) }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, tidy: true)
        try await agent.useTidyModel(ai)
        _ = try await agent.post("/v1/collect", F.collect())
        await agent.agent.transcriber.idle()

        let post = TranscriptTidier.Post(author: "Made Up Channel", text: "How I take notes with *tiny* models.\n\n# Links\nhttps://example.com/notes",
                                         title: "Small models for notes", place: .youtube)
        let said = "Small models are fine for notes. They run on a laptop."
        #expect(ai.asked.map(\.says) == [[TranscriptTidier.instructions(post), said]])
        #expect(TranscriptTidier.instructions(post).contains("这段视频在YouTube 上的一个视频里"))
        let tidied = TranscribeTidyTests.tidied(said)
        #expect(Self.transcripts(agent).tidied[F.url] == tidied)
        #expect(try agent.contents(Self.folder).contains("## 视频文字\n\n" + tidied + "\n\n### 原文\n\n[00:00] Small models"))
    }

    @Test("不另转写：点「转写」说视频文字来自字幕；几条一起转写跳过它；关着整理不排任何活。点「校对」照视频编号认得出是哪个视频")
    func neverTranscribes() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let tidy = try await agent.startTidy(file: F.videoId)
        #expect(tidy.body["error"].string?.contains("没有此视频") != true, "\(tidy.body)")
        _ = try await agent.saveTranscribe(url: "http://127.0.0.1:9/v1", key: nil)
        let reply = try await agent.startTranscribe(file: F.videoId)
        #expect(reply.status == 409 && (reply.body["error"].string ?? "").contains("平台字幕"), "\(reply.body)")
        #expect(try await agent.agent.library.enqueueTranscriptions([1], youtube: true).queued == 0, "YouTube 工具下好了也跳过：视频文字是字幕")
        #expect(try agent.rows("SELECT COUNT(*) FROM transcriptions").first?.first?.integer == 0)
    }
}

// 字幕的一行行怎么并成一句句
@Suite struct YouTubeCaptionLinesTests {
    typealias S = ItemDetail.TranscriptSegment

    @Test("句末标点断开；停顿超过两秒断开；并得太长先断开；一句的结束不超过下一句的开始")
    func merges() {
        let lines = [S(start: 0, end: 4, text: "so the first"), S(start: 2, end: 6, text: "thing is"), S(start: 9, end: 10, text: "after a pause"),
                     S(start: 10, end: 11, text: String(repeating: "x", count: 79)), S(start: 11, end: 12, text: "end.")]
        #expect(YouTubeCaptions.merge(lines) == [
            S(start: 0, end: 6, text: "so the first thing is"),
            S(start: 9, end: 10, text: "after a pause"),
            S(start: 10, end: 11, text: String(repeating: "x", count: 79)),
            S(start: 11, end: 12, text: "end."),
        ])
    }

    @Test("中文接起来不加空格，英文加一个；一行里的换行、连着的空白并成一个空格；没有字的行不要")
    func joinsText() {
        let events: [JSONValue] = [
            FakeYouTube.event(0, 1_000, ["小模型"]), FakeYouTube.event(1_000, 1_000, ["记笔记\n够用了。"]),
            FakeYouTube.event(2_000, 500, ["  "]), FakeYouTube.event(2_500, 1_000, ["Next  line"]), FakeYouTube.event(3_500, 1_000, ["goes on"]),
        ]
        #expect(YouTubeCaptions.segments(events).map(\.text) == ["小模型记笔记 够用了。", "Next line goes on"])
    }
}
