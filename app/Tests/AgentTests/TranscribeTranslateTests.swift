import Foundation
import Shared
import Testing
@testable import Agent

// 翻译视频的文字稿（待定第 29 张，Shared 的 TranslateAPI.transcript）：详情里文字稿卡片右上角点「翻译」，用分给「外文翻译」的模型，
// 时间线、整理稿两页都翻；译文存进 .视频文字译文.json，谁翻的记在 .视频文字模型.json，内容.md 多一段「译文」，搜得到。
// 中文的不出「翻译」（foreign）；翻过的不再问模型；重新整理以后只补翻整理稿；重转以后译文作废。
// 用本机的假语音识别服务、假 AI 服务（视频见 TranscribeTests），不调真接口。
@Suite struct TranscribeTranslateTests {
    /// 假语音识别第 n 回听出的英文
    static let english: @Sendable (Int) -> String = { "Line \($0) about notes" }
    /// 假 AI 服务：交过来的是 JSON（翻译）就每段前面加「中文译文」；不是（整理）就照整理的检查那样包一层
    static let reply: @Sendable (String) -> String = { asked in
        guard let items = (try? JSONValue.parse(Data(asked.utf8)))?.array else { return TranscribeTidyTests.tidied(asked) }
        let out = JSONValue.array(items.map { .object(["id": $0["id"], "text": .string("中文译文" + ($0["text"].string ?? ""))]) })
        return String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? ""
    }

    /// 起后台、存一条带视频的推文、设好网上的假服务，转好那个视频
    private func transcribed(_ ai: FakeAIServer, _ images: FakeImageServer, tidy: Bool = false) async throws -> TestAgent {
        let agent = try await TestAgent.start(transcribeChunk: 1)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, tidy: tidy)
        if tidy { try await agent.useTidyModel(ai) }
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        return agent
    }

    @Test("英文的：详情说是外文；没分模型回 428；分了模型翻好时间线，存进隐藏文件、记下谁翻的，内容.md 多「译文」、搜得到；再点不再问模型")
    func translates() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        ai.said = Self.english
        ai.reply = Self.reply
        let agent = try await transcribed(ai, images)
        defer { agent.stop() }
        let before = try #require(try await agent.transcript())
        #expect(before.foreign == true && before.translation == nil, "转出来是英文：网页照它出「翻译」：\(before)")

        let refused = try await agent.translateTranscript()
        #expect(refused.status == TranslateAPI.noModelStatus && refused.body["error"].string == TranslateAPI.noModel, "\(refused.body)")
        #expect(ai.asked.isEmpty)

        try await agent.useTranslateModel(ai)
        let done = try await agent.translateTranscript()
        #expect(done.status == 200, "\(done.body)")
        let lines = (1...3).map { "中文译文Line \($0) about notes" }
        let replied = try WindowAPI.decoder.decode(ItemDetail.Transcript.self, from: done.data)
        #expect(replied.translation == .init(segments: lines) && replied.models == .init(transcribed: FakeAIServer.model, translated: TestAgent.translateModel),
                "回的是翻好的样子、记着谁翻的：\(replied)")
        #expect(try await agent.transcript() == replied, "详情里一样")
        #expect(ai.asked.count == 1 && ai.asked[0].says.first == Translator.prompt, "用的是翻译的提示：\(ai.asked.map(\.says))")

        let folder = try #require(try agent.items().first?["folder"]?.text)
        let saved = try JSONDecoder().decode([String: ItemDetail.Transcript.Translation].self,
                                             from: Data(contentsOf: agent.library.appending(path: folder).appending(path: Transcripts.translationsFile)))
        #expect(saved.values.map { $0 } == [.init(segments: lines)], "译文另存一个文件，原文那份不动")
        let written = try agent.contents(folder)
        #expect(written.hasSuffix("\n### 译文\n\n[00:00] 中文译文Line 1 about notes\n[00:01] 中文译文Line 2 about notes\n[00:02] 中文译文Line 3 about notes\n"), "\(written)")
        #expect(try await TranscribeTests().search(agent, "中文译文") == [1], "防：译文搜不到")

        let again = try await agent.translateTranscript()
        #expect(again.status == 200 && ai.asked.count == 1, "翻过的不再问模型、不再花钱")
        #expect(try await agent.translateTranscript(origin: "https://x.com").status == 403)
    }

    @Test("开着整理：两页都翻；重新整理以后整理稿的译文作废，再点只补翻整理稿；中文的不说是外文")
    func tidiedToo() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        ai.said = Self.english
        ai.reply = Self.reply
        let agent = try await transcribed(ai, images, tidy: true)
        defer { agent.stop() }
        let tidied = TranscribeTidyTests.tidied("Line 1 about notes Line 2 about notes Line 3 about notes")
        #expect(try await agent.transcript()?.tidied == tidied, "检查自己的准备：整理好了")
        try await agent.useTranslateModel(ai)
        #expect(try await agent.translateTranscript().status == 200)
        let translated = try #require(try await agent.transcript()?.translation)
        #expect(translated.segments.count == 3 && translated.tidied == "中文译文整理过的：Line 1 about notes Line 2 about notes Line 3 about notes。\n\n中文译文第二段。",
                "整理稿一段一段翻，照空行拼回去：\(translated)")
        let asked = try JSONValue.parse(Data(try #require(ai.asked.last?.says.last).utf8)).array?.compactMap { $0["id"].string }
        #expect(asked == ["t0", "t1", "s0", "s1", "s2"], "整理稿、时间线一回交过去，先看到的整理稿在前面")

        #expect(try await agent.startTidy().status == 200)
        await agent.agent.transcriber.idle()
        let retidied = try #require(try await agent.transcript())
        #expect(retidied.translation == .init(segments: translated.segments), "重新整理：整理稿的译文作废，时间线的照旧")
        #expect(try await agent.translateTranscript().status == 200)
        let again = try JSONValue.parse(Data(try #require(ai.asked.last?.says.last).utf8)).array?.compactMap { $0["id"].string }
        let filled = try await agent.transcript()?.translation?.tidied
        #expect(again == ["t0", "t1"] && filled != nil, "只补翻整理稿：\(String(describing: again))")

        // 中文的
        let chinese = Transcripts.none.setting("v", TranscribeTests.segments, by: "m")
        #expect(chinese.filling(.init(state: .done, progress: 1), video: "v").foreign == nil, "转出来是中文：不出「翻译」")
    }

    @Test("交给模型的几段：没字的段不交、译文空着；翻过的不交；对不上算没翻成；重转以后译文和谁翻的作废；还没转好、没听出话 409")
    func pieces() async throws {
        let segments = [ItemDetail.TranscriptSegment(start: 0, end: 1, text: "Hi"), .init(start: 1, end: 2, text: " "), .init(start: 2, end: 3, text: "Bye")]
        let fresh = TranscriptTranslation.pieces(segments, tidied: "A\n\nB", done: nil)
        #expect(fresh == [.init(id: "t0", text: "A"), .init(id: "t1", text: "B"), .init(id: "s0", text: "Hi"), .init(id: "s2", text: "Bye")])
        let texts = ["s0": "嗨", "s2": "再见", "t0": "甲", "t1": "乙"]
        #expect(TranscriptTranslation.assemble(segments, tidied: "A\n\nB", done: nil, from: texts) == .init(segments: ["嗨", "", "再见"], tidied: "甲\n\n乙"))
        #expect(TranscriptTranslation.assemble(segments, tidied: "A\n\nB", done: nil, from: ["s0": "嗨"]) == nil, "防：少了几段也存了半份")
        let done = ItemDetail.Transcript.Translation(segments: ["嗨", "", "再见"], tidied: "甲\n\n乙")
        #expect(TranscriptTranslation.pieces(segments, tidied: "A\n\nB", done: done).isEmpty)

        let video = "https://video.twimg.com/a.mp4"
        let once = Transcripts.none.setting(video, segments, by: "whisper-1").settingTranslation(video, done, by: "翻译模型")
        #expect(once.models[video]?.translated == "翻译模型" && once.searchText(videos: [video]).contains("再见"))
        let twice = once.setting(video, segments, by: "whisper-1")
        #expect(twice.translations[video] == nil && twice.models[video]?.translated == nil, "防：重转以后还挂着翻上一回原文的译文")

        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        let early = try await agent.translateTranscript()
        #expect(early.status == 409, "\(early.body)")
        ai.silent = true
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        let silent = try await agent.translateTranscript()
        #expect(silent.status == 409 && silent.body["error"].string == "未识别出说话内容，无法翻译", "\(silent.body)")
    }
}
