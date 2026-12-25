import Foundation
import Shared
import Testing
@testable import Agent

// 别的来源有的那些能力，GitHub 的项目一样能用（GitHub这条线第 02 张，照 WebSharedTests）：导出、下载和删掉图、只在备份里的图认得出来、
// 标星、分类、为什么收、按作者看、复制路径给 AI、自动分类、按意思搜、废纸篓和撤销。防：接上以后某一样悄悄对它不管用。
@Suite struct GitHubSharedTests {
    typealias G = FakeGitHub

    private func id(_ agent: TestAgent) throws -> Int64 {
        try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    private func folder(_ agent: TestAgent) throws -> String {
        try #require(try agent.items().first?["folder"]?.text)
    }

    private func window(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    private func count(_ agent: TestAgent, _ query: String) async throws -> Int? {
        try await agent.get("/v1/items?source=github&limit=5&\(query)").body["items"].array?.count
    }

    /// 说明书里一张图（1.webp）、单独一张封面（2.webp），都在假的图片服务器上
    private func project(_ images: FakeImageServer) -> JSONValue {
        G.project(readme: G.readme("<p>开灯的样子</p><p><img src=\"\(images.url("/photo/640x360.jpg"))\"/></p>"),
                  extra: ["cover": .string(images.url("/photo/1280x640.jpg"))])
    }

    @Test("导出：MD、网页、图片三样都导得出，图拷本机那一份")
    func exports() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.github.id]))
        _ = try await agent.post("/v1/collect", G.collect(raw: project(images)))
        await agent.downloaded()
        let item = try id(agent)
        let out = TestTemp.root.appending(path: "himind-github-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }
        for format in [ExportAPI.Format.markdown, .html, .media] {
            _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [item], format: format, folder: out.path))
            await agent.agent.exporter.idle()
            let state = try WindowAPI.decoder.decode(ExportAPI.State.self, from: try await agent.get(ExportAPI.state).data)
            #expect(state.failures.isEmpty && state.missing == 0, "\(format)：\(state)")
        }
        let name = URL(filePath: try folder(agent)).lastPathComponent
        let files = Set(FileManager.default.enumerator(atPath: out.path)?.allObjects.compactMap { $0 as? String } ?? [])
        for file in ["\(name)/\(name).md", "\(name)/图片/1.webp", "\(name) 2/\(name).html", "\(name) 3/1.webp"] {
            #expect(files.contains(file), "\(file)：\(files)")
        }
    }

    @Test("说明书里的图单独下载、删掉已下载的；删掉的只在备份里时，详情带着哪几张、在哪个备份位置")
    func media() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: false, sources: []))
        _ = try await agent.post("/v1/collect", G.collect(raw: project(images)))
        await agent.downloaded()
        let item = try id(agent), home = try folder(agent)
        let file = agent.library.appending(path: home).appending(path: "图片/1.webp")
        #expect(!FileManager.default.fileExists(atPath: file.path), "没勾下载：只记地址")
        #expect(try await window(agent, MediaAPI.download, #"{"ids":[\#(item)]}"#).status == 200)
        await agent.downloaded()
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(try agent.contents(home).contains("![](图片/1.webp)"))

        try agent.sql("""
            INSERT INTO backup_destinations (id, kind, name, location, added_at) VALUES ('t7', 'folder', 'T7', '/Volumes/没插上的T7', '2026-11-01T00:00:00Z')
            """)
        #expect(try await window(agent, MediaAPI.remove, #"{"ids":[\#(item)]}"#).status == 200)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(try agent.contents(home).contains("![](\(images.url("/photo/640x360.jpg")))"), "删了的内容.md 写回原地址")
        try agent.sql("INSERT INTO backup_places (difference, destination, time) SELECT id, 't7', '2026-12-01T00:00:00Z' FROM backup_differences")
        let saved = try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=\(item)").data)
        #expect(saved.text?.contains("开灯的样子") == true, "先借文章的详情看：说明书在里面")
        let found = try #require(saved.backup)
        #expect(found.folder == home && found.kinds == [.only] && found.places == ["t7"] && found.images.contains("1.webp"), "\(found)")
    }

    @Test("标星、放进 GitHub 的分类、为什么收、按作者看、复制路径给 AI；重新抓取以后都还在，搜的是新内容")
    func marksAndFiling() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", G.collect())
        let item = try id(agent)
        #expect(try await window(agent, MarkAPI.mark, #"{"ids":[\#(item)],"starred":true}"#).status == 200)
        let category = try #require(try agent.rows("SELECT id FROM categories WHERE source = 'github' AND name = '开发与编程'").first?.first?.integer)
        #expect(try await window(agent, CategoryAPI.file, #"{"ids":[\#(item)],"category":\#(category),"add":true}"#).status == 200)
        let shared = try #require(try await window(agent, CategoryAPI.categories, #"{"name":"写作"}"#).body["id"].int)
        #expect(try await window(agent, CategoryAPI.file, #"{"ids":[\#(item)],"category":\#(shared),"add":true}"#).status == 409, "别的来源那套放不进")
        let reason = try #require(try await window(agent, ReasonAPI.reasons, #"{"name":"以后要用"}"#).body["id"].int)
        #expect(try await window(agent, ReasonAPI.mark, #"{"id":\#(item),"reason":\#(reason),"add":true}"#).status == 200)
        #expect(try await count(agent, "starred=1") == 1)
        #expect(try await count(agent, "category=\(category)") == 1)

        let authors = try await agent.get("\(AuthorAPI.authors)?source=github").body["authors"].array ?? []
        #expect(authors.map { $0["name"].string } == [G.owner], "\(authors)")
        #expect(try await count(agent, "author=7001") == 1)
        let paths = try WindowAPI.decoder.decode(ContentPaths.Paths.self, from: try await agent.get("\(ContentPaths.path)?ids=\(item)").data).paths
        #expect(paths.map(\.path) == [agent.library.appending(path: try folder(agent)).appending(path: "内容.md").path], "\(paths)")

        _ = try await agent.post("/v1/collect", G.collect("refresh", raw: G.project(readme: G.readme("<p>换过的一段说明。</p>"), extra: ["stars": .int(2000)])))
        let after = try #require(try await agent.get("/v1/items?source=github&limit=5&starred=1").body["items"].array?.first, "重抓以后标星还在")
        #expect(after["categories"].array?.compactMap(\.int) == [category] && after["reasons"].array?.count == 1, "\(after)")
        #expect(after["stats"]["likes"].int == 2000)
        #expect(try await count(agent, "q=\(SearchRoutesTests.encoded("换过的一段"))") == 1)
        #expect(try await count(agent, "q=\(SearchRoutesTests.encoded("折起来的一段"))") == 0, "旧说明书里的不再搜得到")
    }

    @Test("废纸篓：放进去列表里没有、插件的蓝勾不亮；撤销放回来；彻底删掉连文件夹一起没")
    func trash() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", G.collect())
        let item = try id(agent), home = agent.library.appending(path: try folder(agent))
        let asked: JSONValue = .object(["version": .int(2), "source": .string("github"), "ids": .array([.string(G.id)])])
        func ticked() async throws -> [String]? { try await agent.post("/v1/collected", asked).body["collected_ids"].array?.compactMap(\.string) }
        #expect(try await ticked() == [G.id])
        let thrown = try await window(agent, TrashAPI.trash, #"{"ids":[\#(item)],"trashed":true}"#)
        #expect(thrown.status == 200)
        #expect(try await count(agent, "") == 0)
        #expect(try await ticked() == [])
        #expect(try await window(agent, TrashAPI.undo, #"{"undo":\#(thrown.body["undo"].int ?? 0)}"#).status == 200)
        #expect(try await count(agent, "") == 1)
        _ = try await window(agent, TrashAPI.trash, #"{"ids":[\#(item)],"trashed":true}"#)
        #expect(try await window(agent, TrashAPI.purge, #"{"ids":[\#(item)]}"#).status == 200)
        #expect(try agent.items().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: home.path))
    }

    @Test("自动分类：只问 GitHub 自己那十二个，名字、简介、说明书交给决策模型，有把握的放进去")
    func autoFiling() async throws {
        let desk = try await AutoFilingTests.Desk.open()
        defer { desk.close() }
        _ = try await desk.create("写作")
        desk.fake.chance = { $0.contains("「开发与编程」") ? 0.95 : 0.02 }
        _ = try await desk.agent.post("/v1/collect", G.collect())
        await desk.settled()
        let category = try #require(try desk.agent.rows("SELECT id FROM categories WHERE source = 'github' AND name = '开发与编程'").first?.first?.integer)
        let found = try await desk.places(try id(desk.agent))
        #expect(found.all == [category] && found.byAI == [category], "\(found)")
        let asked = try #require(desk.fake.asked.last)
        #expect(asked.questions.count == 12 && !asked.questions.contains { $0.contains("「写作」") }, "\(asked.questions)")
        #expect(asked.content?.contains("一盏编出来的小台灯") == true && asked.content?.contains("折起来的一段话") == true, "\(String(describing: asked.content))")
    }

    @Test("按意思搜：说明书也切段算向量、搜得到")
    func semantic() async throws {
        let ready = try await SemanticSearchTests.Ready.start(concepts: ["记忆": 0, "memory": 0])
        defer { ready.stop() }
        _ = try await ready.agent.post("/v1/collect", G.collect(raw: G.project(readme: G.readme("<p>长记忆的做法：把旧对话压成几句。</p>"))))
        try await SemanticSearchTests().settled(ready.agent)
        let found = try await SemanticSearchTests().search(ready.agent, "memory")
        #expect(found.items.map(\.source) == ["github"], "\(found.items)")
    }
}
