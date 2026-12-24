import Foundation
import Shared
import Testing
@testable import Agent

// 图片、GitHub 各有自己的一套分类，别的来源共用一套（图片页第 02 张，用户 2026-12-23 定）：从本地接口建分类、放进，验到分类名单和每条在哪几个分类里。
// 防：图片放进了推文的分类；在图片里拖一下顺序，推文那套也跟着乱；用户删掉的分类过一会儿又冒出来。
@Suite struct CategorySetsTests {
    typealias T = FakeTweets
    typealias Desk = AutoFilingTests.Desk

    private func post(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    private func create(_ agent: TestAgent, _ name: String, for source: String? = nil, under parent: Int64? = nil) async throws -> Int64 {
        let more = (source.map { #","source":"\#($0)""# } ?? "") + (parent.map { #","parent":\#($0)"# } ?? "")
        let reply = try await post(agent, CategoryAPI.categories, #"{"name":"\#(name)"\#(more)}"#)
        return try #require(reply.body["id"].int, "\(reply.body)")
    }

    /// 窗口拿到的名单里这一套的（nil 是共用的）；写成「上一层 › 名字」
    private func list(_ agent: TestAgent, _ source: String? = nil) async throws -> [String] {
        let reply = try await agent.get(CategoryAPI.categories)
        let all = try WindowAPI.decoder.decode(CategoryAPI.Categories.self, from: reply.data).categories
        return all.filter { $0.source == source }.map { one in
            all.first { $0.id == one.parent }.map { "\($0.name) › \(one.name)" } ?? one.name
        }
    }

    private func id(_ agent: TestAgent, _ name: String, _ source: String? = nil) throws -> Int64 {
        let set = source.map { "= '\($0)'" } ?? "IS NULL"
        return try #require(try agent.rows("SELECT id FROM categories WHERE name = '\(name)' AND source \(set)").first?[0].integer)
    }

    private func tweet(_ agent: TestAgent, _ id: String) async throws -> Int64 {
        _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, text: "一条推文 \(id)")]))
        return try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(id)'").first?[0].integer)
    }

    private func image(_ agent: TestAgent, _ name: String, _ width: Int = 80) async throws -> Int64 {
        try await LocalFilesTests.added(agent, name, try #require(FakeImageServer.image(width, 48, .jpeg))).id
    }

    private func filed(_ agent: TestAgent, _ item: Int64) throws -> [Int64] {
        try agent.rows("SELECT category_id FROM item_categories WHERE item_id = \(item) ORDER BY category_id").compactMap { $0[0].integer }
    }

    private static let started = ["界面", "海报", "插画", "照片", "图表", "字体"]

    @Test("存进第一张图片才有图片那几个分类，推文那套不多出来；删光了，再存图片、重开后台都不再建")
    func startsOnce() async throws {
        let agent = try await TestAgent.start()
        _ = try await tweet(agent, "100")
        #expect(try await list(agent, "image").isEmpty, "防：没存过图片的人也看见六个空分类")
        _ = try await image(agent, "一.jpg")
        #expect(try await list(agent, "image") == Self.started)
        #expect(try await list(agent).isEmpty)
        for name in Self.started {
            let one = try id(agent, name, "image")
            #expect(try await post(agent, CategoryAPI.remove, #"{"id":\#(one)}"#).status == 200)
        }
        _ = try await image(agent, "二.jpg", 96)
        #expect(try await list(agent, "image").isEmpty)
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await list(again, "image").isEmpty)
    }

    @Test("升级以前就存过图片的：打开时补上那几个；原来的分类一个不少，都算共用的")
    func startsForOldLibrary() async throws {
        let agent = try await TestAgent.start()
        let tools = try await create(agent, "AI 工具"), item = try await tweet(agent, "100")
        #expect(try await post(agent, CategoryAPI.file, #"{"ids":[\#(item)],"category":\#(tools),"add":true}"#).status == 200)
        _ = try await image(agent, "一.jpg")
        agent.stop(keepLibrary: true)
        // 退回到还没有这一步的样子：图片在，图片那几个分类没有，也没记着建过
        do {
            let old = try SQLite(path: agent.library.appending(path: "数据库/核心库.sqlite").path)
            try old.script("DELETE FROM categories WHERE source = 'image'; DELETE FROM settings WHERE key = 'image_categories_started'")
        }
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await list(again, "image") == Self.started)
        #expect(try await list(again) == ["AI 工具"])
        #expect(try filed(again, item) == [tools])
    }

    @Test("图片放不进共用的分类，推文放不进图片的；一次放几条有一条不对就一条都不放，说清楚为什么；移出不拦")
    func filing() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let tools = try await create(agent, "AI 工具", for: "x"), post1 = try await tweet(agent, "100"), photo = try await image(agent, "一.jpg")
        let poster = try id(agent, "海报", "image")
        for (items, category) in [([photo], tools), ([post1], poster), ([post1, photo], tools), ([post1, photo], poster)] {
            let reply = try await post(agent, CategoryAPI.file, #"{"ids":\#(items),"category":\#(category),"add":true}"#)
            #expect(reply.status == 409 && reply.body["error"].string == "图片和 GitHub 有单独的分类，不能放进其他来源的分类", "\(reply.body)")
        }
        #expect(try filed(agent, post1).isEmpty)
        #expect(try filed(agent, photo).isEmpty)
        #expect(try await post(agent, CategoryAPI.file, #"{"ids":[\#(photo)],"category":\#(poster),"add":true}"#).status == 200)
        #expect(try await post(agent, CategoryAPI.file, #"{"ids":[\#(post1)],"category":\#(tools),"add":true}"#).status == 200)
        #expect(try filed(agent, photo) == [poster])
        #expect(try filed(agent, post1) == [tools])
        #expect(try await post(agent, CategoryAPI.file, #"{"ids":[\#(photo),\#(post1)],"category":\#(poster),"add":false}"#).status == 200)
        #expect(try filed(agent, photo).isEmpty)
        #expect(try filed(agent, post1) == [tools], "没放进过它的那条不受影响")
    }

    @Test("两套里可以同名，同一套里不行；建在上一层下面的跟着上一层那一套；排顺序、挪动只在自己那一套里")
    func apart() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let shared = try await create(agent, "字体"), tools = try await create(agent, "AI 工具")
        _ = try await image(agent, "一.jpg")
        let again = try await post(agent, CategoryAPI.categories, #"{"name":"字体","source":"image"}"#)
        #expect(again.status == 409 && again.body["error"].string == "已有名为「字体」的分类")
        let fonts = try id(agent, "字体", "image"), poster = try id(agent, "海报", "image")
        let film = try await create(agent, "电影", for: "x", under: poster)
        #expect(try await list(agent, "image").contains("海报 › 电影"), "防：照正在看的来源建，和上一层不在一套里")
        #expect(try await list(agent) == ["字体", "AI 工具"])

        // 照图片这一套排：共用的原地不动
        let others = try ["界面", "插画", "照片", "图表"].map { try id(agent, $0, "image") }
        let mine = [fonts, poster, film] + others
        #expect(try await post(agent, CategoryAPI.order, #"{"ids":\#(mine)}"#).status == 200)
        #expect(try await list(agent, "image") == ["字体", "海报", "海报 › 电影", "界面", "插画", "照片", "图表"])
        #expect(try await list(agent) == ["字体", "AI 工具"])
        #expect(try await post(agent, CategoryAPI.order, #"{"ids":[\#(tools),\#(shared)]}"#).status == 200)
        #expect(try await list(agent) == ["AI 工具", "字体"])
        #expect(try await post(agent, CategoryAPI.order, #"{"ids":\#(mine + [tools, shared])}"#).status == 409, "两套混在一起的不认")

        let across = try await post(agent, CategoryAPI.move, #"{"id":\#(tools),"parent":\#(poster)}"#)
        #expect(across.status == 409, "防：共用的挪到图片的分类下面")
        // 删上一层留着子分类：升到自己那一套的最上层，和共用的同名不算撞
        #expect(try await post(agent, CategoryAPI.rename, #"{"id":\#(film),"name":"AI 工具"}"#).status == 200)
        let removed = try await post(agent, CategoryAPI.remove, #"{"id":\#(poster)}"#)
        #expect(removed.status == 200, "\(removed.body)")
        #expect(try await list(agent, "image").contains("AI 工具"))
        #expect(try await post(agent, TrashAPI.undo, #"{"undo":\#(removed.body["undo"].int ?? 0)}"#).status == 200)
        #expect(try await list(agent, "image") == ["字体", "海报", "海报 › AI 工具", "界面", "插画", "照片", "图表"])
    }

    @Test("自动归类只问自己那一套；共用的分类找一遍时不把图片算进去；图片的分类没有字可找，不提")
    func questions() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let photo = try await image(desk.agent, "一.jpg")
        _ = try await create(desk.agent, "表情", for: "image")
        await desk.settled()
        #expect(desk.fake.asked.isEmpty, "图片没有字，不问；防：拿文件名去问推文的分类 \(desk.fake.asked.map(\.questions))")
        // 只有图片那一套时，推文没什么可问的
        try await desk.save("100", "帐篷怎么搭")
        #expect(desk.fake.asked.isEmpty)
        let camping = try await desk.create("露营")
        let finds = try await desk.agent.get(FindAPI.finds).body["finds"].array ?? []
        #expect(finds.map { $0["category"].int } == [camping], "防：给图片的分类也提一行「查找」")
        #expect(finds.first?["total"].int == 1, "防：把图片（\(photo)）也算进要看的条数")
        try await desk.save("101", "露营灯推荐")
        #expect(desk.fake.asked.last?.questions == ["这条收藏的内容适合放进「露营」这个分类吗？"])
    }

    @Test("彻底删除再整条恢复：两套里都有同名的，图片放回图片那一套的")
    func revives() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await create(agent, "海报")
        let photo = try await image(agent, "一.jpg"), poster = try id(agent, "海报", "image")
        #expect(try await post(agent, CategoryAPI.file, #"{"ids":[\#(photo)],"category":\#(poster),"add":true}"#).status == 200)
        let database = try SQLite(path: agent.library.appending(path: "数据库/核心库.sqlite").path)
        try database.execute("PRAGMA foreign_keys = ON")
        try database.execute("INSERT INTO backup_destinations (id, kind, name, location, added_at) VALUES ('d', 'folder', '硬盘', '/备份', '2026-12-15T00:00:00Z')")
        _ = try await agent.agent.library.trash(TrashAPI.Trash(ids: [photo], trashed: true))
        _ = try await agent.agent.library.purge(TrashAPI.Purge(ids: [photo]))
        let record = try #require(try database.rows("SELECT record FROM backup_differences WHERE kind = 'purged'").first?[0].text)
        let back = try PurgedRecords(database).revive(record, at: CoreDatabase.timestamp(Date()), present: [])
        #expect(try filed(agent, back) == [poster])
    }
}
