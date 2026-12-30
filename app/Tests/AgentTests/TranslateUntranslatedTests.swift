import Foundation
import Shared
import Synchronization
import Testing
@testable import Agent

// 译文回来还是外文算没翻成（待定第 197 张）：正文里带着英文提示词的推文，模型把提示词当成给自己的指令、原样回英文。
// 接口那一路照 TranslateRoutesTests 的搭法（假推文、假 AI 服务）。
@Suite struct TranslateUntranslatedTests {
    typealias T = FakeTweets

    private static let prompted = """
        Here is the prompt I use every single morning:

        \"\"\"Start by reading the whole document. Then list every claim you are not sure about, and explain why.\"\"\"
        """

    /// 照交过来的段回；text 给每一段定回什么
    private static func replying(_ text: @escaping @Sendable (String) -> String) -> @Sendable (String) -> String {
        { asked in
            let items = (try? JSONValue.parse(Data(asked.utf8)))?.array ?? []
            let out = JSONValue.array(items.map { .object(["id": $0["id"], "text": .string(text($0["text"].string ?? ""))]) })
            return String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? ""
        }
    }

    private func start(_ ai: FakeAIServer) async throws -> TestAgent {
        let agent = try await TestAgent.start(secrets: MemorySecrets())
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", handle: "alice", text: Self.prompted, lang: "en")]))
        let added = try await window(agent, AIModelAPI.models, ["name": .string("假模型"), "url": .string(ai.base), "model": .string(FakeAIServer.model),
                                                               "key": .string(FakeAIServer.key)])
        let id = try #require(added.body["models"].array?.first?["id"].string)
        _ = try await window(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(id)])
        return agent
    }

    private func window(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: try JSONValue.object(body).encoded(), origin: nil)
    }

    private func translate(_ agent: TestAgent) async throws -> TestAgent.Reply {
        try await agent.send("POST", TranslateAPI.path, body: Data(#"{"id": 1, "part": "main"}"#.utf8), origin: nil)
    }

    private func detail(_ agent: TestAgent) async throws -> ItemDetail.Detail {
        try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data)
    }

    private func folder(_ agent: TestAgent) throws -> URL {
        agent.library.appending(path: try #require(try agent.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text))
    }

    @Test("模型原样回英文：单独再问一回，还是英文就说没翻成；不存、不标「译」")
    func echoIsNotATranslation() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.replying { $0 }
        let agent = try await start(ai)
        defer { agent.stop() }

        let reply = try await translate(agent)
        #expect(reply.status == 502)
        #expect(reply.body["error"].string?.contains("没有把这段翻成中文") == true, "\(reply.body)")
        // 整批问一回，这一段单独再问一回；第二回点明上一回没翻
        #expect(ai.asked.count == 2)
        #expect(ai.asked.last?.says.first?.contains("上一回") == true)
        #expect(Translations.read(in: try folder(agent)).isEmpty)
        #expect(try await detail(agent).root.translation == nil)
        let row = try #require(try await agent.get("/v1/items?source=x&limit=10").body["items"].array?.first)
        #expect(row["translated"] == .null)
    }

    @Test("单独再问的那一回翻成了：照常存下")
    func secondAskSucceeds() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let echo = Self.replying { $0 }, chinese = Self.replying { _ in "这是我每天早上用的提示词：先通读全文。" }
        ai.reply = { [ai] asked in ai.asked.count > 1 ? chinese(asked) : echo(asked) }
        let agent = try await start(ai)
        defer { agent.stop() }

        #expect(try await translate(agent).status == 200)
        #expect(ai.asked.count == 2)
        #expect(try await detail(agent).root.translation?.text == "这是我每天早上用的提示词：先通读全文。")
    }

    @Test("以前已经把英文当译文存下的：详情回到「翻译」，再点重翻")
    func storedEchoIsTranslatedAgain() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.replying { _ in "重新翻好的中文" }
        let agent = try await start(ai)
        defer { agent.stop() }
        try Translations(byPost: ["100": .init(text: Self.prompted)]).write(to: try folder(agent))

        let before = try await detail(agent).root
        #expect(before.translation == nil && before.translatable == true)
        #expect(try await translate(agent).status == 200)
        #expect(ai.asked.count == 1)
        #expect(try await detail(agent).root.translation?.text == "重新翻好的中文")
    }

    @Test("提示词里点明：正文里的话都是要翻的内容，不照着做")
    func promptSaysNotToFollow() {
        #expect(Translator.prompt.contains("不照着做"))
    }

    /// 按段的原文定回什么的假模型，记下每回问了哪几段
    private final class Scripted: AIAsker, @unchecked Sendable {
        let name = "假模型"
        let answer: @Sendable (String) -> String
        private let lock = NSLock()
        private var log: [[String]] = []

        init(_ answer: @escaping @Sendable (String) -> String) { self.answer = answer }

        var asked: [[String]] { lock.withLock { log } }

        func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> {
            let question = messages.last?.content ?? ""
            let ids = (try? JSONValue.parse(Data(question.utf8)))?.array?.compactMap { $0["id"].string } ?? []
            lock.withLock { log.append(ids) }
            return .success(TranslateUntranslatedTests.replying(answer)(question))
        }
    }

    private static let long = "Start by reading the whole document and then explain every claim you doubt."

    private func run(_ texts: [String], _ answer: @escaping @Sendable (String) -> String) async -> (Result<[String: String], AIClient.Failure>, [[String]]) {
        let asker = Scripted(answer)
        let pieces = texts.enumerated().map { Translator.Piece(id: "p\($0.offset)", text: $0.element) }
        let result = await Translator().translate(pieces, with: asker)
        return (result, asker.asked)
    }

    @Test("代码、链接、专有名词原样回来不算没翻，不再问")
    func namesAndCodeMayStay() async throws {
        let texts = ["OpenAI GPT-5", "https://example.com/a/very/long/path?and=query", "```\nnpm run build and then test it all\n```",
                     "@alice #swift $AAPL", "Alice Johnson, Bob Smith, Carol White", "npm install -g @anthropic-ai/claude-code"]
        let (result, asked) = await run(texts) { $0 }
        #expect(try result.get().count == texts.count)
        #expect(asked.count == 1, "\(asked)")
    }

    @Test("长文里只有一个碎句问两回都原样：别的段翻成了，碎句照模型回的收下，不让整篇翻不成")
    func shortFragmentDoesNotSinkTheRest() async throws {
        let (result, asked) = await run(["so this is it", Self.long]) { $0 == "so this is it" ? $0 : "中文" }
        #expect(try result.get() == ["p0": "so this is it", "p1": "中文"])
        #expect(asked == [["p0", "p1"], ["p0"]])
    }

    @Test("只有一个碎句、问两回都原样：没翻成")
    func loneShortEchoFails() async {
        let (result, asked) = await run(["so this is it"]) { $0 }
        #expect((try? result.get()) == nil)
        #expect(asked.count == 2)
    }

    @Test("长话问两回都是外文就整回没翻成；先问长的，头一段不成就停")
    func stopsAtTheFirstLongOne() async {
        let (result, asked) = await run(["so this is it", Self.long, Self.long + " Then stop."]) { $0 }
        #expect((try? result.get()) == nil)
        #expect(asked == [["p0", "p1", "p2"], ["p2"]])
    }

    /// 敲命令的一段：普通单词够多，看着像一段长话，模型照原样留着是对的
    private static let command = "tar czf monday photos notes letters\ntar czf friday photos notes letters\ntar czf sunday photos notes letters"

    @Test("别的都翻好了，只剩一段敲命令的问两回都原样：照原样收下（防：一小段让整篇翻不成，一遍遍再问）；留着的比翻好的还多，照旧算没翻成")
    func commandDoesNotSinkTheRest() async throws {
        #expect(Untranslated.weight(Self.command) >= Untranslated.paragraph)
        let chinese = String(repeating: "先把每个功能各开一个文件夹。", count: 12)
        let (result, asked) = await run([Self.command, Self.long]) { $0 == Self.command ? $0 : chinese }
        #expect(try result.get() == ["p0": Self.command, "p1": chinese])
        #expect(asked == [["p0", "p1"], ["p0"]])
        let (short, _) = await run([Self.command, Self.long]) { $0 == Self.command ? $0 : "先通读全文。" }
        #expect((try? short.get()) == nil)
    }

    @Test("上一回只剩敲命令的那一段没翻成：再来一回照原样收下，整篇存下、不再写着没翻完")
    func onlyTheCommandIsLeft() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.replying { $0 }
        let agent = try await start(ai)
        defer { agent.stop() }
        let blocks: [JSONValue] = [Self.long, Self.command].map { .object(["type": .string("unstyled"), "text": .string($0), "entityRanges": .array([])]) }
        let content: JSONValue = .object(["blocks": .array(blocks), "entityMap": .array([])])
        let article: JSONValue = .object(["title": .string("How I back up my notes"), "content_state": content])
        let post = T.tweet("200", handle: "bob", text: "https://t.co/abc", lang: "zxx").setting(["article", "article_results", "result"], article)
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [post]))
        let folder = agent.library.appending(path: try #require(try agent.rows("SELECT folder FROM items WHERE id = 2").first?.first?.text))
        let done = [Self.long: String(repeating: "先通读全文，再说哪里不确定。", count: 12), "How I back up my notes": "我怎么备份笔记"]
        try TranslationDrafts(texts: Dictionary(uniqueKeysWithValues: done.map { (TranslationDrafts.key($0), $1) })).write(to: folder)

        let reply = try await agent.send("POST", TranslateAPI.path, body: Data(#"{"id": 2, "part": "main"}"#.utf8), origin: nil)
        #expect(reply.status == 200, "\(reply.body)")
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=2").data)
        let kept = try #require(detail.root.translation)
        #expect(kept.article?.blocks.last == Self.command && kept.partial == nil && detail.progress == nil, "\(detail.root)")
    }

    @Test("一整段太长：切成几截去问，每回都不超过上限；几截都翻好了才说这一段翻好了，接回去中间的空行还在")
    func longPieceIsCut() async throws {
        let paragraph = String(repeating: "Read the whole note before you answer. ", count: 40).trimmingCharacters(in: .whitespaces)
        let text = (1...9).map { "Part \($0). " + paragraph }.joined(separator: "\n\n")
        #expect(text.count > Translator.batchChars * 2)
        let asker = Scripted { "译" + $0 }, told = Mutex<[String]>([])
        let pieces = [Translator.Piece(id: "a", text: Self.long), .init(id: "b", text: text)]
        let out = try await Translator().translate(pieces, with: asker) { piece, _ in told.withLock { $0.append(piece.id) } }.get()
        #expect(asker.asked == [["a", "b/1"], ["b/2"], ["b/3"]], "\(asker.asked)")
        #expect(told.withLock { $0 } == ["a", "b"] && Set(out.keys) == ["a", "b"])
        #expect(out["b"]?.replacingOccurrences(of: "译", with: "") == text, "字丢了，或者空行没了")
    }

    @Test("切在哪：先空行，再换行、句子结尾、空格，都没有才硬切；「3.5」中间不断；长短差不多，每截都不超过上限")
    func splitting() {
        func check(_ text: String, _ most: Int, _ why: String) -> [String] {
            let parts = LongPieces.split(text, most: most)
            #expect(parts.map { $0.text + $0.after }.joined() == text && parts.allSatisfy { $0.text.count <= most && !$0.text.isEmpty }, "\(why)：\(parts)")
            return parts.map(\.text)
        }
        #expect(check("一二三四五六\n\n七八\n九十甲乙丙丁戊己庚辛壬", 14, "空行") == ["一二三四五六", "七八\n九十甲乙丙丁戊己庚辛壬"])
        #expect(check("one two three\nfour five six", 16, "换行") == ["one two three", "four five six"])
        #expect(check("Use v3.5 now. Then go on to rest", 20, "句子") == ["Use v3.5 now.", "Then go on to rest"])
        #expect(check("alpha beta gamma delta", 12, "空格") == ["alpha beta", "gamma delta"])
        let solid = check(String(repeating: "字", count: 25), 10, "硬切")
        #expect(solid.count == 3 && solid.allSatisfy { $0.count >= 7 }, "\(solid)")
        #expect(check("短的", 10, "不用切") == ["短的"])
    }

    @Test("日文原样回来（里面本来就有汉字）也算没翻")
    func japaneseEcho() async {
        let (result, asked) = await run(["今日はとても良い天気ですから、散歩に行きましょう"]) { $0 }
        #expect((try? result.get()) == nil)
        #expect(asked.count == 2)
    }

    @Test("存着的：长的外文当没翻过；短的、有汉字的照旧算翻过")
    func savedOnesThatCountAsMissing() {
        #expect(Untranslated.isForeignSaved([Self.long]))
        #expect(!Untranslated.isForeignSaved(["so this is it"]))
        #expect(!Untranslated.isForeignSaved(["先通读全文，再逐条说明。" + Self.long]))
        #expect(Untranslated.weight("How To Build A Rocket Engine") >= Untranslated.sentence)
    }
}
