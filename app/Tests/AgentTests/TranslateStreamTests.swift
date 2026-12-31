import Foundation
import Shared
import Testing
@testable import Agent

// 翻译一段段显示：模型边写边认（PieceReader、AIClient.stream），翻到一半详情看得到翻好的段和翻到几成，断了留着、再点只翻剩下的。
// 模型是本机的假 AI 服务，streams 打开时一行行回（和真接口的 stream 一样）；要停在半路看的，让第二回问压着（Gate）。
@Suite struct TranslateStreamTests {
    typealias T = FakeTweets

    /// 收下喊过的每一截、每一段
    private final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []
        var all: [String] { lock.withLock { lines } }
        func add(_ line: String) { lock.withLock { lines.append(line) } }
    }

    /// 压着一回问话，放行了才回
    private final class Gate: @unchecked Sendable {
        private let open = DispatchSemaphore(value: 0)
        func release() { open.signal() }
        func wait() { _ = open.wait(timeout: .now() + 30) }
    }

    // MARK: 边收边认

    @Test("几个字几个字来也认得出每一段；前面多说的话、``` 不碍事；字里有括号、引号、中文照原样；同一段只说一回；写到一半断了的不要")
    func reads() {
        let log = Log()
        let reader = PieceReader { log.add("\($0)=\($1)") }
        let said = "好的：\n```json\n[{\"id\": \"1\", \"text\": \"用 {a} 和 \\\"b\\\" 😀\"}, {\"text\": \"第二段\\n换行\", \"id\": \"2\"},"
            + " {\"id\": \"1\", \"text\": \"又来一回\"}, {\"id\": \"3\", \"text\": \"  \"}, {\"id\": \"4\", \"text\": \"没写完"
        var left = said[...]
        while !left.isEmpty {
            reader.hear(String(left.prefix(5)))
            left = left.dropFirst(5)
        }
        #expect(log.all == ["1=用 {a} 和 \"b\" 😀", "2=第二段\n换行"])
        #expect(reader.texts == ["1": "用 {a} 和 \"b\" 😀", "2": "第二段\n换行"])

        // 一个字一个字来，认出来的一样
        let slow = PieceReader { _, _ in }
        for character in said { slow.hear(String(character)) }
        #expect(slow.texts == reader.texts)
    }

    @Test("回话的一行：一截字、写完了、中途出错；空行、注释、只报用了多少的跳过")
    func chunks() {
        #expect(AIClient.chunk(#"data: {"choices":[{"delta":{"content":"你"}}]}"#) == .text("你"))
        #expect(AIClient.chunk(#"data:{"choices":[{"delta":{"content":"好"}}]}"#) == .text("好"))
        #expect(AIClient.chunk("data: [DONE]") == .end)
        for skipped in ["", ": keep-alive", #"data: {"choices":[{"delta":{"role":"assistant"}}]}"#, #"data: {"choices":[],"usage":{"total_tokens":9}}"#] {
            #expect(AIClient.chunk(skipped) == nil, "\(skipped)")
        }
        guard case .failed(let failure)? = AIClient.chunk(#"data: {"error":{"message":"overloaded"}}"#) else {
            Issue.record("中途出错没认出来")
            return
        }
        #expect(failure.message.contains("overloaded"))
    }

    @Test("等满了一个字没来：说不准是断网还是这一段的事；断网、断在半路的，换哪一段都一样") func silent() {
        func broken(_ code: URLError.Code) -> AIClient.Failure { AIClient.broken(URLError(code), host: "127.0.0.1", waited: "60 秒") }
        let full = broken(.timedOut), cut = broken(.networkConnectionLost)
        #expect(full.temporary == .offline && full.reach == .unsure && full.message.contains("60 秒内没有响应"), "\(full)")
        #expect(cut.temporary == .offline && cut.reach == .everything, "\(cut)")
    }

    @Test("一行行回的：来一截说一截，拼起来是整段；一次回完的、说不收 stream 的照样问得成；真出错照实说、不再问第二回")
    func streams() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = { _ in "你好，世界" }
        let client = AIClient(network: .ephemeral, pace: .once)
        func ask(_ model: String = FakeAIServer.model) async -> (Result<String, AIClient.Failure>, [String]) {
            let log = Log()
            let said = await client.stream(url: ai.base, model: model, key: FakeAIServer.key, messages: [.init(role: "user", content: "hi")]) { log.add($0) }
            return (said, log.all)
        }
        ai.streams = .lines
        var (said, heard) = await ask()
        #expect(said == .success("你好，世界") && heard == ["你", "好", "，", "世", "界"], "\(heard)")

        ai.streams = .ignored
        (said, heard) = await ask()
        #expect(said == .success("你好，世界") && heard == ["你好，世界"], "防：接口不理 stream 时翻不成")
        #expect(ai.asked.count == 2)

        ai.streams = .refused
        (said, heard) = await ask()
        #expect(said == .success("你好，世界") && heard == ["你好，世界"], "防：接口说不收 stream 时翻不成")
        #expect(ai.asked.count == 4, "先带 stream 问、被回绝了再照老样子问")

        ai.streams = .lines
        (said, heard) = await ask("no-such-model")
        guard case .failure(let failure) = said else {
            Issue.record("模型不存在也算问成了")
            return
        }
        #expect(!failure.message.isEmpty && heard.isEmpty && ai.asked.count == 5, "防：真出错的又白问一回")
    }

    // MARK: 翻到一半

    private static let conversation = [
        T.tweet("100", handle: "alice", name: "Alice", text: "Hello world, this is the first post", lang: "en"),
        T.tweet("101", handle: "alice", text: "@alice Second post in the thread", replyTo: "100", lang: "en"),
        T.tweet("102", handle: "alice", text: "@alice Third post in the thread", replyTo: "101", lang: "en"),
    ]

    /// 交过来的几段里头 count 段翻成中文
    private static func some(_ asked: String, _ count: Int = .max) -> String {
        let items = (try? JSONValue.parse(Data(asked.utf8)))?.array ?? []
        let out = JSONValue.array(items.prefix(count).map { .object(["id": $0["id"], "text": .string("中文译文" + ($0["text"].string ?? ""))]) })
        return String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? ""
    }

    /// 头一回只回 first 段，后面的压着；放行以后回认不出的话（当断在半路）
    private static func breaking(_ ai: FakeAIServer, first: Int, _ gate: Gate) {
        let turns = Log()
        ai.reply = { asked in
            turns.add("问")
            if turns.all.count == 1 { return some(asked, first) }
            gate.wait()
            return "接不下去了"
        }
    }

    private func ids(_ asked: FakeAIServer.Asked?) throws -> [String] {
        try JSONValue.parse(Data((asked?.says.last ?? "").utf8)).array?.compactMap { $0["id"].string } ?? []
    }

    private func window(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: try JSONValue.object(body).encoded(), origin: nil)
    }

    private func useFakeModel(_ agent: TestAgent, _ ai: FakeAIServer) async throws {
        let added = try await window(agent, AIModelAPI.models, ["name": .string("假模型"), "url": .string(ai.base), "model": .string(FakeAIServer.model),
                                                               "key": .string(FakeAIServer.key)])
        let id = try #require(added.body["models"].array?.first?["id"].string)
        _ = try await window(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(id)])
    }

    private func translate(_ agent: TestAgent) async throws -> TestAgent.Reply {
        try await window(agent, TranslateAPI.path, ["id": .int(1), "part": .string("main")])
    }

    private func detail(_ agent: TestAgent) async throws -> ItemDetail.Detail {
        try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data)
    }

    private func folder(_ agent: TestAgent) throws -> URL {
        agent.library.appending(path: try #require(try agent.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text))
    }

    /// 等到问了模型第 count 回（头几段这时已经认出来了）
    private func asked(_ ai: FakeAIServer, _ count: Int) async throws {
        for _ in 0..<600 where ai.asked.count < count { try await Task.sleep(for: .milliseconds(20)) }
        #expect(ai.asked.count == count, "检查自己的准备：问到第 \(count) 回")
    }

    @Test("翻到一半：翻好的那条详情里已经是中文、带着翻到几成，窗口听得到；断了翻好的留着，再点只翻剩下的、翻完不留草稿")
    func half() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.streams = .lines
        let gate = Gate()
        Self.breaking(ai, first: 1, gate)
        let agent = try await TestAgent.start(secrets: MemorySecrets())
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))
        try await useFakeModel(agent, ai)
        let before = try await agent.get("/v1/events").body

        async let going = translate(agent)
        try await asked(ai, 2)
        let shown = try await detail(agent)
        #expect(shown.root.translation?.text == "中文译文Hello world, this is the first post", "防：要等全部翻完才看得到")
        #expect(shown.thread.allSatisfy { $0.translation == nil })
        let lengths = try ["Hello world, this is the first post", "Second post in the thread", "Third post in the thread"].map(\.count)
        #expect(shown.progress == .init(done: lengths[0], total: lengths.reduce(0, +), pieces: 3, running: true), "\(String(describing: shown.progress))")
        let events = try await agent.get("/v1/events?after=\(before["seq"].int ?? 0)&instance=\(before["instance"].string ?? "")").body
        #expect(events["changed"].array?.compactMap(\.int) == [1], "防：窗口不知道又翻好了一段")
        gate.release()

        let broken = try await going
        #expect(broken.status == 502 && broken.body["error"].string?.hasPrefix("模型返回的格式不正确") == true, "\(broken.body)")
        let left = try await detail(agent)
        #expect(left.root.translation == .init(text: "中文译文Hello world, this is the first post"), "整条翻好的已经存下，不写 partial")
        #expect(left.progress == nil || left.progress?.running == false)

        ai.reply = { Self.some($0) }
        #expect(try await translate(agent).status == 200)
        #expect(try ids(ai.asked.last) == ["101", "102"], "防：断了再翻，翻过的又花一回钱")
        let done = try await detail(agent)
        #expect(done.thread.map(\.translation?.text) == ["中文译文Second post in the thread", "中文译文Third post in the thread"] && done.progress == nil)
        #expect(!FileManager.default.fileExists(atPath: try folder(agent).appending(path: TranslationDrafts.file).path), "防：翻完了草稿还留在文件夹里")
    }

    @Test("长文翻到一半：没翻到的段先是原文、写着没翻完，不写进 内容.md；himind 关掉再开还在，接着翻只交剩下的几段")
    func longPost() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let gate = Gate()
        gate.release()
        Self.breaking(ai, first: 2, gate)
        let secrets = MemorySecrets()
        let agent = try await TestAgent.start(secrets: secrets)
        let paragraphs = ["First, write the test.", "Then make it pass.", "Ship it when it is green."]
        let blocks: [JSONValue] = paragraphs.map { .object(["type": .string("unstyled"), "text": .string($0), "entityRanges": .array([])]) }
        let content: JSONValue = .object(["blocks": .array(blocks), "entityMap": .array([])])
        let article: JSONValue = .object(["title": .string("How I ship small tools"), "content_state": content])
        let long = T.tweet("100", text: "https://t.co/abc", lang: "zxx").setting(["article", "article_results", "result"], article)
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [long]))
        try await useFakeModel(agent, ai)
        #expect(try await translate(agent).status == 502)
        agent.stop(keepLibrary: true)

        let reopened = try await TestAgent.start(library: agent.library, secrets: secrets)
        defer { reopened.stop() }
        let shown = try await detail(reopened)
        let half = try #require(shown.root.translation)
        #expect(half.partial == true && half.article?.title == "中文译文How I ship small tools", "\(half)")
        #expect(half.article?.blocks.first == "中文译文First, write the test." && half.article?.blocks.last == paragraphs[2], "\(half)")
        #expect(shown.progress?.running == false && shown.progress?.pieces == 4 && (shown.progress?.done ?? 0) > 0, "防：关掉再开，翻到几成没了")
        let row = try #require(try reopened.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text)
        #expect(try !reopened.contents(row).contains("中文译文"), "防：半份译文写进了 内容.md、搜得到")

        ai.reply = { Self.some($0) }
        #expect(try await translate(reopened).status == 200)
        #expect(try ids(ai.asked.last).count == 2, "只交剩下的两段")
        let done = try await detail(reopened)
        #expect(done.root.translation?.partial == nil && done.root.translation?.article?.blocks.last == "中文译文Ship it when it is green." && done.progress == nil)
        #expect(try reopened.contents(row).contains("中文译文Then make it pass."))
    }

    @Test("视频的文字稿翻到一半：校对稿先换成中文、没翻到的段是原文，写着翻到几成；断了留着，再点只翻剩下的")
    func transcript() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        ai.said = TranscribeTranslateTests.english
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, tidy: false)
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        try await agent.useTranslateModel(ai)
        let gate = Gate()
        Self.breaking(ai, first: 1, gate)

        async let going = agent.translateTranscript()
        try await asked(ai, 2)
        let shown = try #require(try await agent.transcript())
        #expect(shown.draft?.segments == ["中文译文Line 1 about notes", "Line 2 about notes", "Line 3 about notes"], "\(shown)")
        #expect(shown.draftProgress == .init(done: 18, total: 54, pieces: 3, running: true) && shown.translation == nil)
        gate.release()
        #expect(try await going.status == 502)
        #expect(try await agent.transcript()?.draftProgress == .init(done: 18, total: 54, pieces: 3, running: false), "防：断了以后翻好的没了")

        ai.reply = { Self.some($0) }
        #expect(try await agent.translateTranscript().status == 200)
        #expect(try ids(ai.asked.last) == ["s1", "s2"])
        let done = try #require(try await agent.transcript())
        #expect(done.translation?.segments == (1...3).map { "中文译文Line \($0) about notes" } && done.draft == nil && done.draftProgress == nil)
    }

    @Test("少回了几段的只再问少的那几段；先认出来的不等整段回话写完就说")
    func missing() async {
        let log = Log(), asks = Log()
        let asker = LocalToolAsker(name: "假的", send: { _, _ in .failure(.init(message: "该走边写边听的那一条")) }, listen: { messages, heard in
            asks.add(messages.last?.content ?? "")
            let said = Self.some(messages.last?.content ?? "", 2)
            for character in said { heard(String(character)) }
            return .success(.init(text: said))
        })
        let pieces = ["a", "b", "c"].map { Translator.Piece(id: $0, text: "Say \($0) again") }
        let texts = await Translator().translate(pieces, with: asker) { piece, text in log.add("\(piece.id)=\(text)") }
        #expect(texts == .success(["a": "中文译文Say a again", "b": "中文译文Say b again", "c": "中文译文Say c again"]))
        #expect(log.all == ["a=中文译文Say a again", "b=中文译文Say b again", "c=中文译文Say c again"] && asks.all.count == 2, "\(log.all)")
    }
}
