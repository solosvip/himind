import Foundation
import Shared
import Testing
@testable import Agent

// 别的来源有的那些能力，网页一样能用（网页这条线第 06 张）：导出、下载和删掉图、只在备份里的图认得出来、标星分类为什么收、按网站看、
// 自动分类、按意思搜、复制路径给 AI。翻译在 WebTranslateTests。防：网页接上以后某一样悄悄对它不管用。
@Suite struct WebSharedTests {
    typealias W = FakeWeb
    static let folder = WebCollectTests.folder

    private func id(_ agent: TestAgent) throws -> Int64 {
        try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    private func window(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    private func saved(_ agent: TestAgent, _ id: Int64) async throws -> SavedArticle.Reply {
        try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=\(id)").data)
    }

    @Test("导出：MD、网页、图片三样都导得出，图拷本机那一份")
    func exports() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.web.id]))
        let raw = W.page(extra: ["content": .string(W.content(image: images.url("/photo/640x360.jpg")))])
        _ = try await agent.post("/v1/collect", W.collect(raw: raw))
        await agent.downloaded()
        let item = try id(agent)
        let out = TestTemp.root.appending(path: "himind-web-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }
        let name = URL(filePath: Self.folder).lastPathComponent

        for format in [ExportAPI.Format.markdown, .html, .media] {
            _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [item], format: format, folder: out.path))
            await agent.agent.exporter.idle()
            let state = try WindowAPI.decoder.decode(ExportAPI.State.self, from: try await agent.get(ExportAPI.state).data)
            #expect(state.failures.isEmpty && state.missing == 0, "\(format)：\(state)")
        }
        let files = Set(FileManager.default.enumerator(atPath: out.path)?.allObjects.compactMap { $0 as? String } ?? [])
        // 一回导出一个文件夹，重名往后加 2、3；MD、网页的文件照文件夹起名
        for file in ["\(name)/\(name).md", "\(name)/图片/1.webp", "\(name) 2/\(name).html", "\(name) 3/1.webp"] {
            #expect(files.contains(file), "\(file)：\(files)")
        }
    }

    @Test("单独下载、删掉已下载的：正文的图照「下载媒体」下、删得掉；原版的图不受影响")
    func downloadAndRemove() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let raw = W.page(extra: ["content": .string(W.content(image: images.url("/photo/640x360.jpg")))])
        _ = try await agent.post("/v1/collect", W.collect(raw: raw))
        let item = try id(agent)
        let file = agent.library.appending(path: Self.folder).appending(path: "图片/1.webp")
        #expect(!FileManager.default.fileExists(atPath: file.path), "没勾下载：只记地址")

        #expect(try await window(agent, MediaAPI.download, #"{"ids":[\#(item)]}"#).status == 200)
        await agent.downloaded()
        #expect(FileManager.default.fileExists(atPath: file.path))

        #expect(try await window(agent, MediaAPI.remove, #"{"ids":[\#(item)]}"#).status == 200)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(try agent.contents(Self.folder).contains("![](\(images.url("/photo/640x360.jpg")))"), "删了的内容.md 写回原地址")
    }

    @Test("删掉已下载的图只在备份里：详情带着哪几张、在哪个备份位置，能从备份恢复")
    func imageOnlyInBackup() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.web.id]))
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["content": .string(W.content(image: images.url("/photo/640x360.jpg")))])))
        await agent.downloaded()
        let item = try id(agent)
        #expect(try await saved(agent, item).backup == nil)
        try agent.sql("""
            INSERT INTO backup_destinations (id, kind, name, location, added_at) VALUES ('t7', 'folder', 'T7', '/Volumes/没插上的T7', '2026-11-01T00:00:00Z')
            """)
        #expect(try await window(agent, MediaAPI.remove, #"{"ids":[\#(item)]}"#).status == 200)
        try agent.sql("INSERT INTO backup_places (difference, destination, time) SELECT id, 't7', '2026-12-01T00:00:00Z' FROM backup_differences")
        let found = try #require(try await saved(agent, item).backup)
        #expect(found.folder == Self.folder && found.kinds == [.only] && found.places == ["t7"], "\(found)")
        #expect(found.images == ["1.webp", "2.webp"], "2.webp 是列表那一张：没有原版可拍，拿正文第一张图顶的。\(found)")
    }

    @Test("原版里的图丢了：比差异时记成本机异常、详情带着名字能从备份恢复；重新抓取换下来的那些不算")
    func pageImageLost() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        let item = try id(agent)
        let pack = FakeMHTML.pack([.init("text/html", W.url, "<html><body><img src=\"https://img.example.com/kept.png\"></body></html>"),
                                   .init("image/png", "https://img.example.com/kept.png", FakeMHTML.pixel)])
        #expect(try await agent.send("POST", "/v1/page?item=\(item)&width=1440&height=900", body: pack).status == 200)
        let folder = agent.library.appending(path: Self.folder)
        let kept = try #require(FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "原版").path).first { $0.hasSuffix(".png") })
        let from = BackupCompareTests.snapshot(5)
        let judge = { (name: String) -> BackupDifferences.Kind? in
            let exists: (BackupCompare.Place) -> Bool = { place in
                FileManager.default.fileExists(atPath: agent.library.appending(path: place.folder).appending(path: place.file).path)
            }
            var facts = BackupCompare.Facts()
            facts.exists = true
            return BackupCompare.judge(gone: "/\(Self.folder)/原版/\(name)", from: from, facts, first: false, exists: exists, unreadable: [],
                                       uses: { _ in Library.pageTexts(folder: folder).contains { $0.range(of: Data(name.utf8)) != nil } })?.kind
        }
        #expect(judge(kept) == nil, "文件还在")
        try FileManager.default.removeItem(at: folder.appending(path: "原版/\(kept)"))
        #expect(judge(kept) == .missing, "原版还照它，丢了")
        #expect(judge("0123456789abcdef.png") == nil, "原版不照它了（重新抓取换下来的）")
        #expect(judge(".待补.json") == nil)

        try agent.sql("""
            INSERT INTO backup_differences (folder, file, kind, at) VALUES ('\(Self.folder)', '原版/\(kept)', 'missing', '2026-11-09T00:00:00Z')
            """)
        let found = try #require(try await saved(agent, item).backup)
        #expect(found.pages == [kept] && found.images.isEmpty && found.kinds == [.broken], "\(found)")
    }

    @Test("标星、放进分类、为什么收、按网站看、复制路径给 AI：网页和别的来源一样")
    func marksAndFiling() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        let item = try id(agent)

        #expect(try await window(agent, MarkAPI.mark, #"{"ids":[\#(item)],"starred":true}"#).status == 200)
        let category = try #require(try await window(agent, CategoryAPI.categories, #"{"name":"写作"}"#).body["id"].int)
        #expect(try await window(agent, CategoryAPI.file, #"{"ids":[\#(item)],"category":\#(category),"add":true}"#).status == 200)
        let reason = try #require(try await window(agent, ReasonAPI.reasons, #"{"name":"以后要用"}"#).body["id"].int)
        #expect(try await window(agent, ReasonAPI.mark, #"{"id":\#(item),"reason":\#(reason),"add":true}"#).status == 200)

        let row = try #require(try await agent.get("/v1/items?source=web&limit=5&starred=1").body["items"].array?.first)
        #expect(row["categories"].array?.compactMap(\.int) == [category])
        #expect(try await agent.get("/v1/items?source=web&limit=5&category=\(category)").body["items"].array?.count == 1)

        let authors = try await agent.get("\(AuthorAPI.authors)?source=web").body["authors"].array ?? []
        #expect(authors.map { $0["name"].string } == ["编的博客"] && authors.first?["id"].string == "blog_example_com", "按网站看：\(authors)")
        #expect(try await agent.get("/v1/items?source=web&limit=5&author=blog_example_com").body["items"].array?.count == 1)

        let paths = try WindowAPI.decoder.decode(ContentPaths.Paths.self, from: try await agent.get("\(ContentPaths.path)?ids=\(item)").data).paths
        #expect(paths.map(\.path) == [agent.library.appending(path: Self.folder).appending(path: "内容.md").path], "\(paths)")

        // 关键词搜得到；网页改了版再重新抓取，标星、分类、为什么收都还在，搜的是新内容
        #expect(try await agent.get("/v1/items?q=\(SearchRoutesTests.encoded("写短"))").body["items"].array?.count == 1)
        _ = try await agent.post("/v1/collect", W.collect("refresh", raw: W.page(extra: ["content": .string(W.xhtml("<p>改过的一段正文。</p>"))])))
        let after = try #require(try await agent.get("/v1/items?source=web&limit=5&starred=1").body["items"].array?.first, "重抓以后标星还在")
        #expect(after["categories"].array?.compactMap(\.int) == [category] && after["reasons"].array?.count == 1, "\(after)")
        #expect(try await agent.get("/v1/items?q=\(SearchRoutesTests.encoded("改过的一段"))").body["items"].array?.count == 1)
    }

    @Test("自动分类：网页的标题和正文交给决策模型，有把握的放进去")
    func autoFiling() async throws {
        let desk = try await AutoFilingTests.Desk.open()
        defer { desk.close() }
        let category = try await desk.create("写作")
        desk.fake.chance = { _ in 0.95 }
        _ = try await desk.agent.post("/v1/collect", W.collect())
        await desk.settled()
        let item = try id(desk.agent)
        let found = try await desk.places(item)
        #expect(found.all == [category] && found.byAI == [category], "\(found)")
        #expect(desk.fake.asked.last?.content?.contains("记笔记要写短") == true, "\(String(describing: desk.fake.asked.last?.content))")
    }

    @Test("按意思搜：网页的正文也切段算向量、搜得到")
    func semantic() async throws {
        let ready = try await SemanticSearchTests.Ready.start(concepts: ["记忆": 0, "memory": 0])
        defer { ready.stop() }
        _ = try await ready.agent.post("/v1/collect", W.collect(raw: W.page(extra: ["content": .string(W.xhtml("<p>长记忆的做法：把旧对话压成几句。</p>"))])))
        try await SemanticSearchTests().settled(ready.agent)
        let found = try await SemanticSearchTests().search(ready.agent, "memory")
        #expect(found.items.map(\.source) == ["web"], "\(found.items)")
    }
}
