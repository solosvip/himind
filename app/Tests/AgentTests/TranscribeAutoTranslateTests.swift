import Foundation
import Shared
import Testing
@testable import Agent

// 外文的转完翻成中文（待定第 29 张，设置「视频转写」里的开关）：开着时外文的整理好（关着整理的转好）以后，队伍里同一行接着翻，
// 用分给「外文翻译」的模型，和卡片里点「翻译」存的一样；中文的不翻、不问模型；没分模型、模型没成记下原因（卡片里照它写「重试翻译」），
// 卡片里再点「翻译」翻好了，那一行清掉；重新整理以后只补翻整理稿。用本机的假语音识别服务、假 AI 服务（视频见 TranscribeTests），不调真接口。
@Suite struct TranscribeAutoTranslateTests {
    /// 起后台、存一条带视频的推文、设好网上的假服务（开着翻译），转好那个视频、做完队伍里排着的
    private func transcribed(_ ai: FakeAIServer, _ images: FakeImageServer, tidy: Bool, translateModel: Bool = true) async throws -> TestAgent {
        let agent = try await TestAgent.start(transcribeChunk: 1)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, tidy: tidy, translate: true)
        if tidy { try await agent.useTidyModel(ai) }
        if translateModel { try await agent.useTranslateModel(ai) }
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        return agent
    }

    private func english(_ ai: FakeAIServer) {
        ai.said = TranscribeTranslateTests.english
        ai.reply = TranscribeTranslateTests.reply
    }

    @Test("设置：默认关着；写了才改，填服务的窗口不写就不动；写错的拒收；上一版存的当关着")
    func setting() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.transcribeSettings().translate == false, "防：网上的模型按次收费，没开就自己翻")
        _ = try await agent.saveTranscribe(url: "http://127.0.0.1:9/v1", key: nil, translate: true)
        #expect(try await agent.transcribeSettings().translate)
        _ = try await agent.saveTranscribe(url: "http://127.0.0.1:9/v2", key: nil, tidy: true)
        let kept = try await agent.transcribeSettings()
        #expect(kept.translate && kept.tidy, "防：开整理、改地址时把「翻成中文」关掉了：\(kept)")
        let bad = try await agent.send("POST", TranscribeAPI.settings, body: Data(#"{"engine":"online","url":"","model":"","translate":1}"#.utf8), origin: nil)
        #expect(bad.status == 400 && bad.body["error"].string == "translate 要写 true（外文的转完翻成中文）或 false，或者不写", "\(bad.body)")
        try agent.sql(#"UPDATE settings SET value = '{"engine":"online","model":"whisper-1","url":"https:\/\/api.openai.com\/v1","tidy":true}' WHERE key = 'transcribe'"#)
        let old = try await agent.transcribeSettings()
        #expect(old.tidy && !old.translate, "\(old)")
    }

    @Test("开着整理和翻译：英文的转好→整理好→接着翻，两页都翻好、记下谁翻的，不再排着")
    func afterTidy() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        english(ai)
        let agent = try await transcribed(ai, images, tidy: true)
        defer { agent.stop() }
        let done = try #require(try await agent.transcript())
        let lines = (1...3).map { "中文译文Line \($0) about notes" }
        #expect(done.translation == .init(segments: lines, tidied: "中文译文整理过的：Line 1 about notes Line 2 about notes Line 3 about notes。\n\n中文译文第二段。"),
                "\(String(describing: done.translation))")
        #expect(done.models == .init(transcribed: FakeAIServer.model, tidied: TestAgent.tidyModel, translated: TestAgent.translateModel))
        #expect(done.translating == nil && done.tidying == nil, "翻好了不再排着：\(done)")
        #expect(ai.asked.count == 2 && ai.asked[1].says.first == Translator.prompt, "先整理、再翻：\(ai.asked.map(\.says))")
        let ids = try JSONValue.parse(Data(try #require(ai.asked.last?.says.last).utf8)).array?.compactMap { $0["id"].string }
        #expect(ids == ["s0", "s1", "s2", "t0", "t1"], "整理好了才翻：一回把两页交过去：\(String(describing: ids))")
        let written = try agent.contents(try #require(try agent.items().first?["folder"]?.text))
        #expect(written.contains("#### 译文") || written.contains("### 译文"), "\(written)")

        // 重新整理：整理稿的译文作废，整理好以后只补翻整理稿
        #expect(try await agent.startTidy().status == 200)
        await agent.agent.transcriber.idle()
        let again = try #require(try await agent.transcript())
        #expect(again.translation?.tidied != nil && again.translating == nil, "\(again)")
        let retranslated = try JSONValue.parse(Data(try #require(ai.asked.last?.says.last).utf8)).array?.compactMap { $0["id"].string }
        #expect(ai.asked.count == 4 && retranslated == ["t0", "t1"], "防：时间线又交一回、多花钱：\(String(describing: retranslated))")
    }

    @Test("关着整理、开着翻译：英文的转好就翻时间线；中文的不翻、不问模型")
    func afterTranscribe() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        english(ai)
        let agent = try await transcribed(ai, images, tidy: false)
        defer { agent.stop() }
        let done = try #require(try await agent.transcript())
        #expect(done.translation == .init(segments: (1...3).map { "中文译文Line \($0) about notes" }) && done.translating == nil, "\(done)")
        #expect(ai.asked.count == 1, "\(ai.asked.map(\.says))")

        let (ai2, images2) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai2.stop(); images2.stop() }
        let chinese = try await transcribed(ai2, images2, tidy: false)
        defer { chinese.stop() }
        let plain = try #require(try await chinese.transcript())
        #expect(plain.state == .done && plain.translation == nil && plain.translating == nil && plain.foreign == nil, "\(plain)")
        #expect(ai2.asked.isEmpty, "防：中文的也交给模型翻、白花钱")
    }

    @Test("没给外文翻译分模型：记成没翻成、写原因，原文照留着；卡片里分了模型再点「翻译」翻好，那一行清掉")
    func noModel() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        english(ai)
        let agent = try await transcribed(ai, images, tidy: false, translateModel: false)
        defer { agent.stop() }
        let failed = try #require(try await agent.transcript())
        #expect(failed.state == .done && failed.segments.count == 3 && failed.translation == nil, "\(failed)")
        #expect(failed.translating == .init(state: .failed, error: TranslateAPI.noModel), "卡片照它写「重试翻译」：\(String(describing: failed.translating))")

        try await agent.useTranslateModel(ai)
        #expect(try await agent.translateTranscript().status == 200)
        let done = try #require(try await agent.transcript())
        #expect(done.translation != nil && done.translating == nil, "防：翻好了还挂着「没翻成」：\(done)")
    }
}
