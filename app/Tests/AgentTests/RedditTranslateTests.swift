import Foundation
import Shared
import Testing
@testable import Agent

// Reddit 帖子的翻译（Reddit这条线第 02 张，照推特这条线第 09 张那一套）：像插件那样存一篇英文帖子，像设置页那样给外文翻译分一个假模型，
// 再像窗口那样点「翻译」：帖子一回（标题、原帖，代码块不翻），评论各自一回；看详情、译文文件、内容.md、列表那一行、关键词搜索。
// 防：Reddit 点了说「暂不支持」、代码块也交去翻、评论跟着帖子一起翻、中文的评论也出「翻译」、译文没进 内容.md 和搜索。
@Suite struct RedditTranslateTests {
    typealias F = FakeReddit

    /// 照 OpenAI 通用格式回：把交过来的每一段前面加「译：」
    private static let echo: @Sendable (String) -> String = { asked in
        let items = (try? JSONValue.parse(Data(asked.utf8)))?.array ?? []
        let out = JSONValue.array(items.map { .object(["id": $0["id"], "text": .string("译：" + ($0["text"].string ?? ""))]) })
        return String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? ""
    }

    /// 翻过以后列表那一行的简介：翻过的几段去掉 Markdown 记号（加粗、链接、转义）连成一行，代码块不要
    private static let summary = "译：Small models are fine for notes, see my notes. 译：- fast cheap 译：# not a heading"

    private func start(_ ai: FakeAIServer) async throws -> TestAgent {
        let agent = try await TestAgent.start()
        let comments = F.comments + [F.comment("c5", author: "local_reader", text: "这个模型我也在用，很省电。")]
        _ = try await agent.post("/v1/collect", F.collect(raw: F.raw(comments: comments)))
        let added = try await window(agent, AIModelAPI.models, ["name": .string("假模型"), "url": .string(ai.base), "model": .string(FakeAIServer.model),
                                                               "key": .string(FakeAIServer.key)])
        let id = try #require(added.body["models"].array?.first?["id"].string)
        _ = try await window(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(id)])
        return agent
    }

    private func window(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: try JSONValue.object(body).encoded(), origin: nil)
    }

    private func translate(_ agent: TestAgent, _ part: String = "main") async throws -> TestAgent.Reply {
        try await agent.send("POST", TranslateAPI.path, body: Data(#"{"id": 1, "part": "\#(part)"}"#.utf8), origin: nil)
    }

    private func everyone(_ comments: [ItemDetail.Comment]) -> [ItemDetail.Post] {
        comments.flatMap { [$0.post] + everyone($0.replies) }
    }

    @Test("英文的帖子、评论出「翻译」，中文的评论不出；还没翻过时没有译文")
    func flags() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let agent = try await start(ai)
        defer { agent.stop() }
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.root.translatable == true && detail.root.translation == nil)
        let byId = Dictionary(uniqueKeysWithValues: everyone(detail.comments).map { ($0.id, $0) })
        #expect(byId["c1"]?.translatable == true && byId["c5"]?.translatable == nil)
    }

    @Test("点帖子的「翻译」：标题和原帖一回问完（代码块不交），评论不动；存进译文文件、内容.md、列表那一行换成译文、搜得到；再点不再问")
    func translatesPost() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start(ai)
        defer { agent.stop() }
        let reply = try await translate(agent)
        #expect(reply.status == 200, "\(reply.body)")
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data)
        let article = try #require(shown.root.translation?.article)
        #expect(article.title == "译：A made-up post about small models")
        #expect(article.blocks == ["译：Small models are **fine** for notes, see [my notes](https://example.com/notes).", "译：- fast\n- cheap", nil,
                                   "译：\\# not a heading"])
        #expect(everyone(shown.comments).allSatisfy { $0.translation == nil })
        let asked = try JSONValue.parse(Data((ai.asked.first?.says.last ?? "").utf8)).array?.compactMap { $0["id"].string }
        #expect(ai.asked.count == 1 && asked == ["\(F.postId)#title", "\(F.postId)#0", "\(F.postId)#1", "\(F.postId)#3"])

        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text)
        #expect(Set(Translations.read(in: agent.library.appending(path: folder)).byPost.keys) == [F.postId])
        let md = try agent.contents(folder)
        let tail = String(md[try #require(md.range(of: "\n## 译文\n")).upperBound...])
        #expect(tail.hasPrefix("\n### 帖子\n\n**译：A made-up post about small models**\n\n译：Small models are **fine**"))
        #expect(!tail.contains("### 评论") && md.contains("# A made-up post about small models\n"))

        let row = try #require(try await agent.get("/v1/items?source=reddit&limit=10").body["items"].array?.first)
        #expect(row["lead"].string == "译：A made-up post about small models" && row["translated"] == .bool(true))
        #expect(row["summary"].string == Self.summary, "防：标题换了译文、简介还是原文（待定第 184 张）")
        for word in ["译：Small", "Small models"] {
            #expect(try await agent.get("/v1/items?q=\(SearchRoutesTests.encoded(word))").body["items"].array?.count == 1, "搜「\(word)」")
        }
        #expect(try await translate(agent).status == 200 && ai.asked.count == 1)
    }

    @Test("评论各自点：只翻那一条，内容.md「译文」一节写是谁的评论；中文的评论点了不问模型；没有这条评论回 404")
    func translatesComment() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start(ai)
        defer { agent.stop() }
        let reply = try await translate(agent, "c2")
        #expect(reply.status == 200)
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data)
        let byId = Dictionary(uniqueKeysWithValues: everyone(shown.comments).map { ($0.id, $0) })
        #expect(byId["c2"]?.translation?.text == "译：The *tiny* one." && byId["c1"]?.translation == nil && shown.root.translation == nil)
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text)
        #expect(try agent.contents(folder).hasSuffix("## 译文\n\n### 评论：made_up_maker · 2026-12-15 · 152 赞\n\n译：The *tiny* one.\n"))
        #expect(try await translate(agent, "c5").status == 200 && ai.asked.count == 1)
        #expect(try await translate(agent, "nope").status == 404)
    }

    @Test("评论区「全部翻译」几条一组：一回问模型只交这几条里没翻过的外文评论（中文的、翻过的不交），被删了的那条跳过、不挡别的；再要一回不再问")
    func translatesSeveral() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start(ai)
        defer { agent.stop() }
        #expect(try await translate(agent, "c2").status == 200 && ai.asked.count == 1)
        let part = TranslateAPI.Request.comments(["c1", "c2", "c5", "gone", "c3"])
        let reply = try await translate(agent, part)
        #expect(reply.status == 200 && ai.asked.count == 2)
        let asked = try JSONValue.parse(Data((ai.asked.last?.says.last ?? "").utf8)).array?.compactMap { $0["id"].string }
        #expect(asked == ["c1", "c3"])
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data)
        let byId = Dictionary(uniqueKeysWithValues: everyone(shown.comments).map { ($0.id, $0) })
        #expect(byId["c1"]?.translation?.text == "译：Which one do you use?" && byId["c3"]?.translation?.text == "译：Same here")
        #expect(byId["c4"]?.translation == nil && shown.root.translation == nil)
        #expect(try await translate(agent, part).status == 200 && ai.asked.count == 2)
    }

    @Test("这张改好以前翻过的（标题换了译文、简介还是原文）：开后台时简介换成译文；只换一回，换过的不再重算")
    func redoOld() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let first = try await start(ai)
        #expect(try await translate(first).status == 200)
        let library = first.library
        first.stop(keepLibrary: true)
        let path = library.appending(path: "数据库").appending(path: CoreDatabase.fileName).path
        let old = "Small models are fine for notes, see my notes."
        try SQLite(path: path).execute("UPDATE item_previews SET summary = ?", [.text(old)])
        try SQLite(path: path).execute("DELETE FROM settings WHERE key = ?", [.text(Library.translatedSummariesKey)])

        let second = try await TestAgent.start(library: library)
        let row = try #require(try await second.get("/v1/items?source=reddit&limit=10").body["items"].array?.first)
        #expect(row["summary"].string == Self.summary)
        #expect(try second.rows("SELECT value FROM settings WHERE key = '\(Library.translatedSummariesKey)'").first?.first?.text == "1")
        second.stop(keepLibrary: true)

        try SQLite(path: path).execute("UPDATE item_previews SET summary = ?", [.text(old)])
        let third = try await TestAgent.start(library: library)
        defer { third.stop() }
        let again = try #require(try await third.get("/v1/items?source=reddit&limit=10").body["items"].array?.first)
        #expect(again["summary"].string == old, "防：每回开后台都把翻过的重算一遍")
    }
}
