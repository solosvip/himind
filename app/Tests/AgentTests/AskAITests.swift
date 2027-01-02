import Foundation
import Shared
import Testing
@testable import Agent

// 统一的问 AI 入口（本机 AI 工具第 02 张）：功能分给网上模型以外的一种问法（假的，FakeAsker，代表以后的本机 AI 工具），
// 设置里的分配、测试，点「翻译」、转好后整理视频文字，都照样经入口问到它，调用的地方一行没改。
// 防：以后接本机 AI 工具还得去改翻译、整理那几处；分给本机工具的功能被当成没分配、列表里不见了。
@Suite struct AskAITests {
    typealias T = FakeTweets

    /// 记下每回问了什么，照 reply 回
    final class FakeAsker: AIAsker, @unchecked Sendable {
        let name = "假的本机工具"
        private let lock = NSLock()
        private var questions: [[AIClient.Message]] = []
        private let reply: @Sendable ([AIClient.Message]) -> Result<String, AIClient.Failure>

        init(reply: @escaping @Sendable ([AIClient.Message]) -> Result<String, AIClient.Failure>) { self.reply = reply }

        func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> {
            lock.withLock { questions.append(messages) }
            return reply(messages)
        }

        var asked: [[AIClient.Message]] { lock.withLock { questions } }
    }

    /// 翻译照 JSON 回：每一段前面加「译：」；别的回「好」
    static func answering() -> FakeAsker {
        FakeAsker { messages in
            guard messages.first?.content == Translator.prompt, let asked = messages.last?.content,
                  let items = (try? JSONValue.parse(Data(asked.utf8)))?.array else { return .success("好") }
            let out = JSONValue.array(items.map { .object(["id": $0["id"], "text": .string("译：" + ($0["text"].string ?? ""))]) })
            return .success(String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? "")
        }
    }

    private func window(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: try JSONValue.object(body).encoded(), origin: nil)
    }

    @Test("功能分给网上模型以外的问法：分配照收、列表里留着；点「翻译」经它问、译文存下；设置里的「测试」也问它；不认得的编号照旧拒收")
    func otherWay() async throws {
        let asker = Self.answering()
        let agent = try await TestAgent.start(localAskers: { id, _ in id == "fake" ? asker : nil })
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", handle: "alice", text: "Hello world", lang: "en")]))

        let used = try await window(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string("fake")])
        #expect(used.status == 200 && used.body["uses"] == .object(["translate": .string("fake"), "readPictures": .string("mac")]), "防：分给本机工具的功能被拒收")
        #expect(used.body["local"] == .array([]), "防：不找本机工具的（检查、检查版）把分给了的说成找不到了")
        #expect(try await agent.agent.ai.list().uses == ["translate": "fake", "readPictures": "mac"], "防：重读名单时分配不见了")
        #expect(try await window(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string("nope")]).status == 404)

        let translated = try await agent.send("POST", TranslateAPI.path, body: Data(#"{"id": 1, "part": "main"}"#.utf8), origin: nil)
        #expect(translated.status == 200)
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data)
        #expect(shown.root.translation?.text == "译：Hello world", "防：翻译没经入口问到分配的那一个")
        #expect(asker.asked.count == 1 && asker.asked.first?.first?.role == "system")

        let tested = try await window(agent, AIModelAPI.test, ["url": .string(""), "model": .string(""), "id": .string("fake")])
        #expect(tested.status == 200 && tested.body["ok"] == .bool(true), "防：本机工具那一行点「测试」被当成没填地址")
        #expect(asker.asked.last?.last?.content == AIModelBook.testQuestion)
    }

    @Test("整理视频文字也经入口：「校对」分给网上模型以外的问法，转好后交给它整理，整理稿存下、记的是它的名字，网上模型一句没问")
    func tidyThroughEntry() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let asker = FakeAsker { messages in .success("整理过的：" + (messages.last?.content ?? "")) }
        let agent = try await TestAgent.start(transcribeChunk: 1, localAskers: { id, _ in id == "fake" ? asker : nil })
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, tidy: true)
        #expect(try await window(agent, AIModelAPI.use, ["feature": .string("tidyTranscript"), "model": .string("fake")]).status == 200)
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        let tidied = "整理过的：" + TranscribeTidyTests.raw
        #expect(try await agent.transcript() == ItemDetail.Transcript(state: .done, progress: 1, segments: TranscribeTests.segments, tidied: tidied,
                                                                       models: .init(transcribed: FakeAIServer.model, tidied: asker.name)),
                "防：整理没经入口问到分配的那一个，或者记成了别的名字")
        #expect(asker.asked.count == 1 && ai.asked.isEmpty, "防：分给本机工具了还去问网上模型")
    }

    @Test("整理视频文字也只经入口给的那一个问：回的照用，它说的不通原样带回")
    func tidyThroughAsker() async throws {
        let segments = [ItemDetail.TranscriptSegment(start: 0, end: 1, text: "嗯 今天 说 一下 入口")]
        let post = TranscriptTidier.Post(author: "甲（@a）", text: "", title: nil)
        let good = FakeAsker { _ in .success("今天说一下入口。") }
        #expect(try await TranscriptTidier().tidy(segments, post: post, with: good).get() == "今天说一下入口。")
        #expect(good.asked.first?.first?.content == TranscriptTidier.instructions(post), "防：整理的要求没交给它")
        let down = FakeAsker { _ in .failure(.init(message: "还没登录")) }
        #expect(await TranscriptTidier().tidy(segments, post: post, with: down) == .failure(.init(message: "还没登录")))
    }
}
