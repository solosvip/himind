import Foundation
import Shared
import Testing
@testable import Agent

// 翻译（第 1 段第 23 张工单，Shared 的 TranslateAPI）：像插件那样收一段外文对话，像设置页那样加一个模型分给外文翻译，
// 再像外框那样点「翻译」，看详情、译文文件、内容.md、列表那一行、关键词搜索，关掉再开、重新抓取以后还在不在。模型是本机的假 AI 服务。
@Suite struct TranslateRoutesTests {
    typealias T = FakeTweets

    /// alice 用英文发的第一条（引用了 erin 的日文推文）和推文串；bob 的英文评论、carol 的中文评论、alice 回 bob（作者补充）、只有链接的一条
    private static let conversation = [
        T.tweet("100", handle: "alice", name: "Alice", text: "Hello world, this is the first post", lang: "en",
                quote: T.tweet("90", handle: "erin", name: "Erin", text: "こんにちは、引用です", lang: "ja")),
        T.tweet("101", handle: "alice", text: "@alice Second post in the thread", replyTo: "100", lang: "en"),
        T.tweet("102", handle: "bob", text: "@alice Nice idea from bob", replyTo: "100", lang: "en"),
        T.tweet("103", handle: "alice", text: "@bob Thanks Bob, author reply", replyTo: "102", lang: "en"),
        T.tweet("104", handle: "carol", text: "@alice 中文的评论", replyTo: "100", lang: "zh"),
        T.tweet("105", handle: "dave", text: "@alice https://example.com/a", replyTo: "100", lang: "zxx"),
    ]

    /// 照 OpenAI 通用格式回：把交过来的每一段前面加「译：」
    private static let echo: @Sendable (String) -> String = { asked in
        let items = (try? JSONValue.parse(Data(asked.utf8)))?.array ?? []
        let out = JSONValue.array(items.map { .object(["id": $0["id"], "text": .string("译：" + ($0["text"].string ?? ""))]) })
        return "```json\n" + (String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? "") + "\n```"
    }

    private func start(secrets: MemorySecrets = MemorySecrets(), library: URL? = nil) async throws -> TestAgent {
        try await TestAgent.start(library: library, secrets: secrets)
    }

    /// 加一个指着假 AI 服务的模型，分给外文翻译
    private func useFakeModel(_ agent: TestAgent, _ ai: FakeAIServer) async throws {
        let added = try await window(agent, AIModelAPI.models, ["name": .string("假模型"), "url": .string(ai.base), "model": .string(FakeAIServer.model),
                                                               "key": .string(FakeAIServer.key)])
        let id = try #require(added.body["models"].array?.first?["id"].string)
        _ = try await window(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(id)])
    }

    private func window(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: try JSONValue.object(body).encoded(), origin: nil)
    }

    private func translate(_ agent: TestAgent, _ part: String = "main", id: Int64 = 1, origin: String? = nil) async throws -> TestAgent.Reply {
        try await agent.send("POST", TranslateAPI.path, body: Data(#"{"id": \#(id), "part": "\#(part)"}"#.utf8), origin: origin)
    }

    private func detail(_ agent: TestAgent) async throws -> ItemDetail.Detail {
        try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data)
    }

    private func folder(_ agent: TestAgent) throws -> URL {
        agent.library.appending(path: try #require(try agent.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text))
    }

    /// 评论区里每一条（连回复），按评论区的顺序
    private func everyone(_ comments: [ItemDetail.Comment]) -> [ItemDetail.Post] {
        comments.flatMap { [$0.post] + everyone($0.replies) }
    }

    @Test("不下载时存的，后来打开了下载再翻译：没下的图在内容.md 里照旧写原地址，文件记录不动（媒体下载第 01 张；防：指到一张没下的本地图）")
    func translateKeepsRemoteLinks() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await TestAgent.start(secrets: MemorySecrets(), downloadMedia: false)
        defer { agent.stop() }
        let photo = ListFixtures.photo("https://pbs.twimg.com/media/fake-translate.jpg", width: 100, height: 100)
        let tweet = Self.conversation[0].setting(["legacy", "extended_entities", "media"], .array([photo]))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet]))
        try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: ["x"]))
        try await useFakeModel(agent, ai)
        #expect(try await translate(agent).status == 200)
        let md = try String(contentsOf: try folder(agent).appending(path: "内容.md"), encoding: .utf8)
        #expect(md.contains("## 译文"))
        #expect(md.contains("](https://pbs.twimg.com/media/fake-translate.jpg?name=orig)") && !md.contains("图片/1.webp"))
        #expect(try agent.rows("SELECT state FROM files") == [[.text("remote")]])
    }

    @Test("外文、有字的出「翻译」；中文、只有链接的不出；还没翻过时没有译文")
    func marksTranslatable() async throws {
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))
        let shown = try await detail(agent)
        #expect(shown.root.translatable == true && shown.root.quote.first?.translatable == true && shown.thread.first?.translatable == true)
        let byId = Dictionary(uniqueKeysWithValues: everyone(shown.comments).map { ($0.id, $0) })
        #expect(byId["102"]?.translatable == true && byId["103"]?.translatable == true)
        // 防：中文、只有链接的也出「翻译」
        #expect(byId["104"]?.translatable == nil && byId["105"]?.translatable == nil)
        #expect(shown.root.translation == nil)
    }

    @Test("点「翻译」：第一条、引用、推文串、作者补充一次翻完，别人的评论不动；存进译文文件和 内容.md、列表那一行换成译文标「译」、搜得到，推给窗口")
    func translatesMain() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))
        try await useFakeModel(agent, ai)
        let before = try await agent.get("/v1/events").body
        let reply = try await translate(agent)
        #expect(reply.status == 200)
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data)
        #expect(shown.root.translation?.text == "译：Hello world, this is the first post")
        #expect(shown.root.quote.first?.translation?.text == "译：こんにちは、引用です")
        #expect(shown.thread.first?.translation?.text == "译：Second post in the thread")
        let byId = Dictionary(uniqueKeysWithValues: everyone(shown.comments).map { ($0.id, $0) })
        #expect(byId["103"]?.translation?.text == "译：Thanks Bob, author reply")
        // 防：别人的评论也跟着翻（要各自点）
        #expect(byId["102"]?.translation == nil)
        // 一回问完，交给模型的是这几段，用的是分配的模型和它的密钥
        #expect(ai.asked.count == 1 && ai.asked[0].model == FakeAIServer.model && ai.asked[0].authorization == "Bearer \(FakeAIServer.key)")
        let asked = try JSONValue.parse(Data((ai.asked[0].says.last ?? "").utf8)).array?.compactMap { $0["id"].string }
        #expect(asked == ["100", "90", "101", "103"])

        // 存进隐藏的译文文件；内容.md 末尾多一节「译文」，按原文的顺序
        let saved = Translations.read(in: try folder(agent))
        #expect(Set(saved.byPost.keys) == ["100", "90", "101", "103"])
        let md = try agent.contents(try #require(try agent.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text))
        let section = try #require(md.range(of: "\n## 译文\n")).upperBound
        let tail = String(md[section...])
        let order = ["译：Hello world", "译：こんにちは", "译：Second post", "译：Thanks Bob"].compactMap { tail.range(of: $0)?.lowerBound }
        #expect(order.count == 4 && order == order.sorted())
        // 作者补充放在「评论」下面；别人的评论没翻，不在这一节里
        #expect(tail.contains("### 第 1 条：Alice（@alice）") && tail.contains("### 评论：") && !tail.contains("Nice idea"))
        // 原文还在原处（「显示原文」照原始数据，原帖删了也看得到）
        #expect(md.contains("Hello world, this is the first post\n"))

        // 列表那一行换成译文、标「译」
        let list = try await agent.get("/v1/items?source=x&limit=10").body
        let row = try #require(list["items"].array?.first)
        #expect(row["lead"].string == "译：Hello world, this is the first post" && row["translated"] == .bool(true))
        // 译文、原文都搜得到
        for word in ["译：Second", "Hello world"] {
            let found = try await agent.get("/v1/items?q=\(SearchRoutesTests.encoded(word))").body
            #expect(found["items"].array?.count == 1, "搜「\(word)」")
        }
        let events = try await agent.get("/v1/events?after=\(before["seq"].int ?? 0)&instance=\(before["instance"].string ?? "")")
        #expect(events.body["changed"].array?.compactMap(\.int) == [1])

        // 再点一次：都翻过了，不再问模型
        let again = try await translate(agent)
        #expect(again.status == 200 && ai.asked.count == 1)
    }

    @Test("别人的评论各自点：只翻那一条；没有这条评论回 404")
    func translatesOneComment() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))
        try await useFakeModel(agent, ai)
        let reply = try await translate(agent, "102")
        #expect(reply.status == 200)
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data)
        #expect(everyone(shown.comments).first { $0.id == "102" }?.translation?.text == "译：Nice idea from bob")
        // 防：点一条评论把第一条也翻了
        #expect(shown.root.translation == nil)
        // 列表那一行只看第一条：还没翻，不标「译」
        let row = try #require(try await agent.get("/v1/items?source=x&limit=10").body["items"].array?.first)
        #expect(row["translated"] == .null && row["lead"].string == "Hello world, this is the first post")
        #expect(try await translate(agent, "999").status == 404)
    }

    @Test("没分配模型：428 说去设置里选；模型不通、回的格式不对：502 说原因；没翻好的不存，翻好的整条留着")
    func failures() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))

        let none = try await translate(agent)
        #expect(none.status == TranslateAPI.noModelStatus && none.body["error"].string == TranslateAPI.noModel)

        try await useFakeModel(agent, ai)
        ai.reply = { _ in "好的，我来翻译" }
        let garbled = try await translate(agent)
        #expect(garbled.status == 502 && garbled.body["error"].string?.hasPrefix("模型返回的格式不正确") == true)
        #expect(Translations.read(in: try folder(agent)).isEmpty)
        // 少回了几段的再问还是不给：算没翻成；翻好的那一条留着，别的还是原文
        ai.reply = { _ in #"[{"id": "100", "text": "只翻了一段"}]"# }
        #expect(try await translate(agent).status == 502)
        #expect(Set(Translations.read(in: try folder(agent)).byPost.keys) == ["100"])

        // 模型名改错：照真接口那样回 404，原因说成人话
        _ = try await window(agent, AIModelAPI.edit, ["id": .string(try #require(try await agent.agent.ai.list().uses["translate"])),
                                                      "name": .string("假模型"), "url": .string(ai.base), "model": .string("no-such-model")])
        let wrong = try await translate(agent)
        #expect(wrong.status == 502 && !(wrong.body["error"].string ?? "").isEmpty)
        let after = try await detail(agent)
        #expect(Set(Translations.read(in: try folder(agent)).byPost.keys) == ["100"] && after.thread.first?.translation == nil)
    }

    @Test("关掉再开、插件重新抓取：译文还在，内容.md 还有「译文」一节，列表还是译文")
    func keepsTranslations() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = Self.echo
        let secrets = MemorySecrets()
        let agent = try await start(secrets: secrets)
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))
        try await useFakeModel(agent, ai)
        #expect(try await translate(agent).status == 200)
        agent.stop(keepLibrary: true)

        let reopened = try await start(secrets: secrets, library: agent.library)
        defer { reopened.stop() }
        #expect(try await detail(reopened).root.translation?.text == "译：Hello world, this is the first post")
        // 重新抓取（又多了一条评论）：内容.md 照新的原始数据重写，「译文」一节还在
        _ = try await reopened.post("/v1/collect", T.collect("refresh", root: "100", Self.conversation + [
            T.tweet("106", handle: "frank", text: "@alice Late comment", replyTo: "100", lang: "en"),
        ]))
        let md = try reopened.contents(try #require(try reopened.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text))
        #expect(md.contains("Late comment"), "\(md)")
        #expect(md.contains("\n## 译文\n") && md.contains("译：Hello world"), "\(md)")
        let row = try #require(try await reopened.get("/v1/items?source=x&limit=10").body["items"].array?.first)
        #expect(row["lead"].string == "译：Hello world, this is the first post" && row["translated"] == .bool(true))
    }

    @Test("带 Origin 的不收；正文写错、方法不对拒收")
    func rejects() async throws {
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", Self.conversation))
        #expect(try await translate(agent, origin: TestAgent.pluginOrigin).status == 403)
        for body in [#"not json"#, #"{"id": 1}"#, #"{"id": 0, "part": "main"}"#, #"{"id": 1, "part": "main", "all": true}"#] {
            #expect(try await agent.send("POST", TranslateAPI.path, body: Data(body.utf8), origin: nil).status == 400, "\(body)")
        }
        #expect(try await agent.send("GET", TranslateAPI.path, origin: nil).status == 405)
        #expect(try await translate(agent, id: 99).status == 404)
    }

    @Test("模型回的：认 ``` 包着的、前面多说两句的；少一段、空的不认；长的分几回问")
    func readsReplies() {
        #expect(Translator.read("好的：\n```json\n[{\"id\": \"1\", \"text\": \" 一 \"}]\n```", expecting: ["1"]) == ["1": "一"])
        #expect(Translator.read(#"[{"id": "1", "text": "一"}]"#, expecting: ["1", "2"]) == nil)
        #expect(Translator.read(#"[{"id": "1", "text": "  "}]"#, expecting: ["1"]) == nil)
        #expect(Translator.read("没有 JSON", expecting: ["1"]) == nil)
        let long = String(repeating: "a", count: Translator.batchChars - 10)
        let batches = Translator.batches([.init(id: "1", text: long), .init(id: "2", text: "bbbbbbbbbbbbbbbbbbbb"), .init(id: "3", text: "c")])
        #expect(batches.map { $0.map(\.id) } == [["1"], ["2", "3"]])
    }
}
