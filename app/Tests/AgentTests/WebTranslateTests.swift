import Foundation
import Shared
import Testing
@testable import Agent

// 网页的翻译（网页这条线第 06 张）：像插件那样存一个英文网页，像设置页那样给外文翻译分一个假模型，再像窗口那样点「翻译」；
// 看详情、内容.md、列表那一行、关键词搜索、重新抓取以后。防：网页点了说「暂不支持」、图和代码也交去翻、译文没进 内容.md 和搜索、
// 重新抓取后旧译文对着新原文。
@Suite struct WebTranslateTests {
    typealias W = FakeWeb
    static let folder = "收藏/网页/@blog.example.com/2026-12-15 A made-up post about…"

    static func body(_ last: String = "Write less, read more.") -> String {
        W.xhtml("""
            <p>Small tools are <strong>fine</strong> for notes.</p><figure><img src="https://img.example.com/one.png" alt=""/></figure>\
            <h2>Why it matters</h2><pre><code>let value = 1</code></pre><p>\(last)</p>
            """)
    }

    static func page(_ last: String = "Write less, read more.") -> JSONValue {
        W.page(title: "A made-up post about small tools",
               extra: ["content": .string(body(last)), "description": .string("Why short notes work"), "site": .string("Made-up Blog")])
    }

    /// 照 OpenAI 通用格式回：把交过来的每一段前面加「译：」
    private static let echo: @Sendable (String) -> String = { asked in
        let items = (try? JSONValue.parse(Data(asked.utf8)))?.array ?? []
        let out = JSONValue.array(items.map { .object(["id": $0["id"], "text": .string("译：" + ($0["text"].string ?? ""))]) })
        return String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? ""
    }

    private func start(_ ai: FakeAIServer) async throws -> TestAgent {
        let agent = try await TestAgent.start()
        _ = try await agent.post("/v1/collect", W.collect(raw: Self.page()))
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
        try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
    }

    private func asked(_ ai: FakeAIServer) -> [String] {
        ai.asked.flatMap(\.says).flatMap { said in (try? JSONValue.parse(Data(said.utf8)))?.array?.compactMap { $0["text"].string } ?? [] }
    }

    @Test("英文网页出「翻译」；图和代码块不交去翻")
    func flags() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start(ai)
        defer { agent.stop() }
        let shown = try await detail(agent)
        #expect(shown.root.translatable == true && shown.root.translation == nil)
        #expect(try await translate(agent).status == 200)
        #expect(asked(ai) == ["A made-up post about small tools", "Small tools are **fine** for notes.", "### Why it matters", "Write less, read more."],
                "\(asked(ai))")
    }

    @Test("翻到一半停下：翻好的段先换成中文、没翻到的照原文，写着没翻完和翻到几成，不写进 内容.md；再点只翻剩下的")
    func half() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let agent = try await start(ai)
        defer { agent.stop() }
        ai.reply = { [unowned ai] said in
            guard ai.asked.count == 1, let items = (try? JSONValue.parse(Data(said.utf8)))?.array else { return "接不下去了" }
            return Self.echo(String(data: (try? JSONValue.array(Array(items.prefix(2))).encoded()) ?? Data(), encoding: .utf8) ?? "")
        }
        #expect(try await translate(agent).status == 502)
        let shown = try await detail(agent)
        let half = try #require(shown.root.translation)
        #expect(half.partial == true && half.article?.title == "译：A made-up post about small tools")
        let blocks = half.article?.blocks.map { $0 ?? "原文" } ?? []
        #expect(blocks.first == "译：Small tools are **fine** for notes." && blocks.dropFirst().allSatisfy { $0 == "原文" }, "\(blocks)")
        #expect(shown.progress?.running == false && shown.progress?.pieces == 4 && (shown.progress?.done ?? 0) > 0)
        #expect(try !agent.contents(Self.folder).contains("译："), "防：半份译文写进了 内容.md")

        let before = asked(ai).count
        ai.reply = Self.echo
        #expect(try await translate(agent).status == 200)
        #expect(Array(asked(ai).dropFirst(before)) == ["### Why it matters", "Write less, read more."], "防：翻过的又花一回钱：\(asked(ai))")
        let done = try await detail(agent)
        #expect(done.root.translation?.partial == nil && done.progress == nil && done.root.translation?.article?.blocks.last == "译：Write less, read more.")
        #expect(try agent.contents(Self.folder).contains("译：Small tools are **fine** for notes."))
    }

    @Test("中文网页不出「翻译」，点了也不问模型")
    func chinese() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        #expect(try await detail(agent).root.translatable == nil)
        #expect(ai.asked.isEmpty)
    }

    @Test("点「翻译」：译文进详情（段落对得上）、内容.md 末尾「译文」一节、列表那一行换成译文、搜得到；再点不再问")
    func translates() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start(ai)
        defer { agent.stop() }
        let reply = try await translate(agent)
        #expect(reply.status == 200, "\(reply.body)")
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data)
        let article = try #require(shown.root.translation?.article)
        #expect(article.title == "译：A made-up post about small tools")
        let blocks = try #require(shown.root.article?.blocks)
        #expect(article.blocks.count == blocks.count, "译文的段和原文的段一一对着：\(article.blocks) \(blocks)")
        #expect(article.blocks.compactMap { $0 } == ["译：Small tools are **fine** for notes.", "译：### Why it matters", "译：Write less, read more."])

        let text = try agent.contents(Self.folder)
        #expect(text.contains("\n## 译文\n") && text.contains("**译：A made-up post about small tools**") && text.contains("译：Write less, read more."), "\(text)")
        #expect(text.contains("Write less, read more.\n"), "原文还在")
        let row = try #require(try await agent.get("/v1/items?source=web&limit=5").body["items"].array?.first)
        #expect(row["lead"].string == "译：A made-up post about small tools")
        for word in ["译：Write", "Write less"] {
            #expect(try await agent.get("/v1/items?q=\(SearchRoutesTests.encoded(word))").body["items"].array?.count == 1, "搜「\(word)」")
        }
        let before = ai.asked.count
        #expect(try await translate(agent).status == 200 && ai.asked.count == before)
    }

    @Test("翻过以后重新抓取：内容没变的译文还在；改了的那一段当没翻，再点只翻它")
    func refresh() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start(ai)
        defer { agent.stop() }
        _ = try await translate(agent)
        _ = try await agent.post("/v1/collect", W.collect("refresh", raw: Self.page()))
        #expect(try await detail(agent).root.translation?.article?.blocks.compactMap { $0 }.count == 3, "没变的还在")

        _ = try await agent.post("/v1/collect", W.collect("refresh", raw: Self.page("A new ending.")))
        let changed = try await detail(agent)
        #expect(changed.root.translation == nil && changed.root.translatable == true, "有没翻过的段：回到「翻译」")
        let before = ai.asked.count
        #expect(try await translate(agent).status == 200)
        #expect(asked(ai).suffix(1) == ["A new ending."] && ai.asked.count == before + 1, "只翻改了的：\(asked(ai))")
        let article = try #require(try await detail(agent).root.translation?.article)
        #expect(article.blocks.compactMap { $0 } == ["译：Small tools are **fine** for notes.", "译：### Why it matters", "译：A new ending."])
        #expect(!(try agent.contents(Self.folder)).contains("译：Write less"), "改掉的段的译文不留在 内容.md 里")
    }
}
