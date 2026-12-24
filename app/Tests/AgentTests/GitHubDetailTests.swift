import Foundation
import Shared
import Testing
@testable import Agent

// 点开一个 GitHub 项目（GitHub这条线第 04 张）：窗口问「存下了什么」，回资料和说明书；外文的说明书能翻译。
// 防：说明书里指到自己别的小节的链接点了没反应；小标题比原来低两级、目录是歪的；简介、资料混进说明书；
// 翻译点了说「暂不支持」，翻过的没进 内容.md、列表和搜索。
@Suite struct GitHubDetailTests {
    typealias G = FakeGitHub

    /// 一节：照 GitHub 排出来的样子，小标题旁边带着链接记号
    static func section(_ level: Int, _ title: String, _ name: String) -> String {
        """
        <div class="markdown-heading"><h\(level) class="heading-element">\(title)</h\(level)>\
        <a id="user-content-\(name)" class="anchor" href="#\(name)"><svg class="octicon"><path d="m7 3"/></svg></a></div>
        """
    }

    static let english = G.readme("""
        \(section(1, "Tiny Lamp", "tiny-lamp"))<p>Read <a href="#how-to--install">how to install</a>, <a href="\(G.url)#usage">usage</a>, \
        <a href="#nowhere">nothing</a> or <a href="https://lamp.example.com/#usage">the site</a>.</p>
        \(section(2, "How to &amp; Install", "how-to--install"))<pre>brew install tiny-lamp</pre>
        \(section(2, "Usage", "usage"))<p>Turn it on.</p>\(section(3, "Options", "options"))<p>None yet.</p>
        """)

    /// 没换过封面的：只有原来的一张，正用着
    private static let original = ProjectCoverAPI.Choice(name: "original", kind: .original, current: true)

    private func window(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: try JSONValue.object(body).encoded(), origin: nil)
    }

    private func saved(_ agent: TestAgent, _ id: Int64 = 1) async throws -> SavedArticle.Reply {
        try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=\(id)").data)
    }

    @Test("回资料和说明书：话题、官网、许可证、归没归档；说明书不带简介和资料，小标题照原来的级，图写窗口能读的地址")
    func page() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let shot = images.url("/photo/640x360.jpg")
        let readme = G.readme("\(Self.section(1, "小台灯", "小台灯"))<p><img src=\"\(shot)\" alt=\"\"/></p>\(Self.section(2, "怎么装", "怎么装"))<p>先开灯。</p>")
        _ = try await agent.post("/v1/collect", G.collect(raw: G.project(readme: readme, extra: ["archived": .bool(true)], without: ["cover", "avatar"])))
        await agent.downloaded()
        let reply = try await saved(agent)
        #expect(reply.project == .init(topics: ["lamp", "command-line"], website: "https://lamp.example.com", license: "MIT", archived: true,
                                        introState: .init(phase: .unset), covers: [Self.original], redraw: .init(phase: .unset)))
        let text = try #require(reply.text)
        #expect(text.hasPrefix("# 小台灯\n\n![](himind://files/item/1/1.webp") && text.hasSuffix("\n\n## 怎么装\n\n先开灯。\n"), "\(text)")
        #expect(!text.contains("一盏编出来的小台灯") && !reply.original && reply.page == nil)
    }

    @Test("没有说明书的回资料，说明书那一样不写；没写的几样是空的")
    func bare() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let raw = G.project(without: ["readme", "topics", "website", "license", "cover", "avatar"])
        _ = try await agent.post("/v1/collect", G.collect(raw: raw))
        let reply = try await saved(agent)
        #expect(reply.text == nil && reply.project == .init(topics: [], website: nil, license: nil, archived: false, introState: .init(phase: .unset),
                                                                 covers: [Self.original], redraw: .init(phase: .unset)))
    }

    @Test("说明书里指到自己别的小节的留着（写成完整网址的也算），指到没有的那一节只留字，别的网站上的照旧；内容.md 里一律只留字")
    func jumps() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", G.collect(raw: G.project(readme: Self.english, without: ["cover", "avatar"])))
        let line = "Read [how to install](#how-to--install), [usage](#usage), nothing or [the site](https://lamp.example.com/#usage)."
        let text = try #require(try await saved(agent).text)
        #expect(text.contains(line), "\(text)")
        let home = try #require(try agent.items().first?["folder"]?.text)
        let contents = try agent.contents(home)
        #expect(contents.contains("Read how to install, [usage](\(G.url)#usage), nothing or"), "\(contents)")
        #expect(contents.contains("#### How to & Install"), "内容.md 里上面还有「## 说明书」，照旧降两级")
    }

    @Test("英文说明书出「翻译」：简介和一段段的正文交去翻，代码不交；翻好进详情、内容.md「译文」一节、列表那句话、搜索")
    func translates() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        ai.reply = { asked in
            let items = (try? JSONValue.parse(Data(asked.utf8)))?.array ?? []
            let out = JSONValue.array(items.map { .object(["id": $0["id"], "text": .string("译：" + ($0["text"].string ?? ""))]) })
            return String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? ""
        }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let raw = G.project(readme: Self.english, extra: ["description": .string("A made-up lamp for your terminal")], without: ["cover", "avatar"])
        _ = try await agent.post("/v1/collect", G.collect(raw: raw))
        let added = try await window(agent, AIModelAPI.models, ["name": .string("假模型"), "url": .string(ai.base), "model": .string(FakeAIServer.model),
                                                               "key": .string(FakeAIServer.key)])
        let model = try #require(added.body["models"].array?.first?["id"].string)
        _ = try await window(agent, AIModelAPI.use, ["feature": .string("translate"), "model": .string(model)])
        let before = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(before.root.translatable == true && before.root.translation == nil)

        let reply = try await window(agent, TranslateAPI.path, ["id": .int(1), "part": .string("main")])
        #expect(reply.status == 200, "\(reply.body)")
        let asked = ai.asked.flatMap(\.says).flatMap { said in (try? JSONValue.parse(Data(said.utf8)))?.array?.compactMap { $0["text"].string } ?? [] }
        #expect(asked.contains("A made-up lamp for your terminal") && asked.contains("Turn it on."), "\(asked)")
        #expect(!asked.contains { $0.contains("brew install") }, "代码不交去翻")
        let article = try #require(try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data).root.translation?.article)
        #expect(article.title == "译：A made-up lamp for your terminal" && article.blocks.contains("译：Turn it on."))
        let home = try #require(try agent.items().first?["folder"]?.text)
        let contents = try agent.contents(home)
        #expect(contents.contains("## 译文\n\n**译：A made-up lamp for your terminal**") && contents.contains("译：Turn it on."), "\(contents)")
        let rows = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=github").data).items
        #expect(rows.first?.summary == "译：A made-up lamp for your terminal" && rows.first?.lead == G.name, "名字不翻")
        let found = try await agent.get("/v1/items?source=github&q=\(SearchRoutesTests.encoded("译：Turn it on"))")
        #expect(try WindowAPI.decoder.decode(WindowAPI.Page.self, from: found.data).items.count == 1)
    }

    @Test("中文说明书不出「翻译」")
    func chinese() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", G.collect(raw: G.project(without: ["cover", "avatar"])))
        let shown = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(shown.root.translatable == nil && shown.root.article?.blocks.isEmpty == false)
    }
}
