import Foundation
import Shared
import Testing
@testable import Agent

// 分类再分一层（快速决策和技能第 09 张，ItemCategories+Tree）：从本地接口喂收件请求，像外框那样建子分类、挪、删、撤销，再看核心库。
@Suite struct CategoryTreeTests {
    typealias T = FakeTweets

    private func post(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    /// 新建一个，回它的编号
    private func create(_ agent: TestAgent, _ name: String, under parent: Int64? = nil) async throws -> Int64 {
        let under = parent.map { #","parent":\#($0)"# } ?? ""
        return try #require(try await post(agent, CategoryAPI.categories, #"{"name":"\#(name)"\#(under)}"#).body["id"].int)
    }

    /// 侧栏从上往下的样子：子分类前面带「› 」
    private func tree(_ agent: TestAgent) async throws -> [String] {
        try await agent.get(CategoryAPI.categories).body["categories"].array?.map {
            ($0["parent"].int == nil ? "" : "› ") + ($0["name"].string ?? "")
        } ?? []
    }

    /// 存 n 条，回它们的编号，从先存的排起
    private func save(_ agent: TestAgent, _ clock: TestClock, count: Int) async throws -> [Int64] {
        for n in 1...count {
            _ = try await agent.post("/v1/collect", T.collect(root: "\(n * 100)", [T.tweet("\(n * 100)", text: "第 \(n) 条")]))
            clock.advance(days: 1)
        }
        return try agent.rows("SELECT id FROM items ORDER BY id").compactMap { $0[0].integer }
    }

    private func file(_ agent: TestAgent, _ ids: [Int64], into category: Int64) async throws {
        _ = try await post(agent, CategoryAPI.file, #"{"ids":\#(ids),"category":\#(category),"add":true}"#)
    }

    @Test("子分类紧跟在上一层后面：先后怎么建、怎么排都收拢；关掉后台再开还是那样") func order() async throws {
        let agent = try await TestAgent.start()
        let prompts = try await create(agent, "生图提示词")
        let writing = try await create(agent, "写作方法")
        let people = try await create(agent, "人像", under: prompts)
        let titles = try await create(agent, "标题", under: writing)
        let views = try await create(agent, "风景", under: prompts)
        #expect(try await tree(agent) == ["生图提示词", "› 人像", "› 风景", "写作方法", "› 标题"])
        // 拖着上一层走：给的先后里子分类没跟上，也收到它后面
        let ordered = try await post(agent, CategoryAPI.order, #"{"ids":[\#(writing),\#(views),\#(people),\#(prompts),\#(titles)]}"#)
        #expect(ordered.status == 200)
        #expect(try await tree(agent) == ["写作方法", "› 标题", "生图提示词", "› 风景", "› 人像"])
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await tree(again) == ["写作方法", "› 标题", "生图提示词", "› 风景", "› 人像"])
    }

    @Test("挪：进别的分类下面排在最后，挪回最上层排在原来那个上一层后面；三层、自己下面、没有的都不让") func move() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let prompts = try await create(agent, "生图提示词")
        let people = try await create(agent, "人像", under: prompts)
        let tools = try await create(agent, "AI 工具")
        _ = try await create(agent, "写作方法")
        #expect(try await post(agent, CategoryAPI.move, #"{"id":\#(tools),"parent":\#(prompts)}"#).status == 200)
        #expect(try await tree(agent) == ["生图提示词", "› 人像", "› AI 工具", "写作方法"])
        #expect(try await post(agent, CategoryAPI.move, #"{"id":\#(people),"parent":null}"#).status == 200)
        #expect(try await tree(agent) == ["生图提示词", "› AI 工具", "人像", "写作方法"])
        // 有子分类的挪到别人下面、挪到子分类下面、在子分类下面再建：都会变成三层
        for (path, body) in [
            (CategoryAPI.move, #"{"id":\#(prompts),"parent":\#(people)}"#), (CategoryAPI.move, #"{"id":\#(people),"parent":\#(tools)}"#),
            (CategoryAPI.move, #"{"id":\#(prompts),"parent":\#(prompts)}"#), (CategoryAPI.categories, #"{"name":"再一层","parent":\#(tools)}"#),
        ] {
            let reply = try await post(agent, path, body)
            #expect(reply.status == 409 && reply.body["error"].string == "分类最多分两层", "\(body)：\(reply.body)")
        }
        #expect(try await post(agent, CategoryAPI.move, #"{"id":99,"parent":null}"#).status == 404)
        #expect(try await post(agent, CategoryAPI.move, #"{"id":\#(people),"parent":99}"#).status == 404)
        // 漏写 parent 不当成挪回最上层
        #expect(try await post(agent, CategoryAPI.move, #"{"id":\#(tools)}"#).status == 400)
        #expect(try await tree(agent) == ["生图提示词", "› AI 工具", "人像", "写作方法"])
    }

    @Test("看上一层连子分类里的一起看、一起数，两处都在的只算一条；看子分类只看它自己的") func scope() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 4)
        let prompts = try await create(agent, "生图提示词")
        let people = try await create(agent, "人像", under: prompts)
        let views = try await create(agent, "风景", under: prompts)
        try await file(agent, [ids[0], ids[1]], into: prompts)
        try await file(agent, [ids[1], ids[2]], into: people)
        func shown(_ category: Int64) async throws -> [Int64] {
            try await agent.get("/v1/items?source=x&category=\(category)").body["items"].array?.compactMap { $0["id"].int } ?? []
        }
        #expect(try await shown(prompts) == [ids[2], ids[1], ids[0]])
        #expect(try await shown(people) == [ids[2], ids[1]])
        #expect(try await shown(views) == [])
        let tallies = try await agent.get("/v1/items/tallies").body["categories"].array?.map { [$0["category"].int, $0["count"].int] }
        #expect(tallies == [[prompts, 3], [people, 2]])
        // 只在子分类里的也算归过类了
        #expect(try await agent.get("/v1/items?source=x&category=none").body["items"].array?.compactMap { $0["id"].int } == [ids[3]])
    }

    @Test("删掉有子分类的：子分类升到最上层、留在原来的位置；撤销又收回它下面，里面的也回来") func removeAndLift() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 2)
        _ = try await create(agent, "AI 工具")
        let prompts = try await create(agent, "生图提示词")
        let people = try await create(agent, "人像", under: prompts)
        _ = try await create(agent, "写作方法")
        try await file(agent, [ids[0]], into: prompts)
        try await file(agent, [ids[1]], into: people)
        let removed = try await post(agent, CategoryAPI.remove, #"{"id":\#(prompts)}"#)
        #expect(removed.body["items"].array?.compactMap(\.int) == [ids[0]])
        #expect(try await tree(agent) == ["AI 工具", "人像", "写作方法"])
        let undone = try await post(agent, TrashAPI.undo, #"{"undo": \#(removed.body["undo"].int ?? 0)}"#)
        #expect(undone.status == 200, "\(undone.body)")
        #expect(try await tree(agent) == ["AI 工具", "生图提示词", "› 人像", "写作方法"])
        #expect(try agent.rows("SELECT category_id, item_id FROM item_categories ORDER BY category_id")
            == [[.integer(prompts), .integer(ids[0])], [.integer(people), .integer(ids[1])]])
    }

    @Test("连子分类一起删：收藏都还在、回到尚未归类；撤销两层连里面的都回来") func removeTree() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 3)
        let prompts = try await create(agent, "生图提示词")
        let people = try await create(agent, "人像", under: prompts)
        _ = try await post(agent, CategoryAPI.icon, #"{"id":\#(people),"icon":"note"}"#)
        _ = try await create(agent, "风景", under: prompts)
        _ = try await create(agent, "写作方法")
        try await file(agent, [ids[0], ids[1]], into: prompts)
        try await file(agent, [ids[1], ids[2]], into: people)
        let before = try agent.rows("SELECT category_id, item_id, added_at FROM item_categories ORDER BY 1, 2")
        let removed = try await post(agent, CategoryAPI.remove, #"{"id":\#(prompts),"children":true}"#)
        // 两处都在的那一条只回一次
        #expect(removed.body["items"].array?.compactMap(\.int) == [ids[2], ids[1], ids[0]])
        #expect(try await tree(agent) == ["写作方法"])
        #expect(try agent.rows("SELECT COUNT(*) FROM items")[0][0].integer == 3)
        let undone = try await post(agent, TrashAPI.undo, #"{"undo": \#(removed.body["undo"].int ?? 0)}"#)
        #expect(Set(undone.body["changed"].array?.compactMap(\.int) ?? []) == Set(ids))
        #expect(try await tree(agent) == ["生图提示词", "› 人像", "› 风景", "写作方法"])
        #expect(try agent.rows("SELECT category_id, item_id, added_at FROM item_categories ORDER BY 1, 2") == before)
        #expect(try agent.rows("SELECT icon FROM categories WHERE name = '人像'") == [[.text("note")]])
        #expect(try agent.rows("PRAGMA foreign_key_check").isEmpty)
    }

    @Test("撤销删掉一个子分类：放回原来那个下面；那个也已经没了，就放在最上层") func undoChild() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let prompts = try await create(agent, "生图提示词")
        let people = try await create(agent, "人像", under: prompts)
        _ = try await create(agent, "风景", under: prompts)
        let first = try await post(agent, CategoryAPI.remove, #"{"id":\#(people)}"#)
        _ = try await post(agent, TrashAPI.undo, #"{"undo": \#(first.body["undo"].int ?? 0)}"#)
        #expect(try await tree(agent) == ["生图提示词", "› 人像", "› 风景"])
        let second = try await post(agent, CategoryAPI.remove, #"{"id":\#(people)}"#)
        _ = try await post(agent, CategoryAPI.remove, #"{"id":\#(prompts),"children":true}"#)
        _ = try await post(agent, TrashAPI.undo, #"{"undo": \#(second.body["undo"].int ?? 0)}"#)
        #expect(try await tree(agent) == ["人像"])
    }

    @Test("网页发的建子分类、挪、连子分类一起删后台都读得懂（app/Tests/Samples/WindowMessages.json）") func samplesFromWeb() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for name in ["AI 工具", "生图提示词", "写作方法"] { _ = try await create(agent, name) }
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONValue.parse(Data(contentsOf: file))["webToShell"]
        let after = [
            "createSubcategory": ["AI 工具", "生图提示词", "写作方法", "› 标题"], "liftCategory": ["AI 工具", "生图提示词", "写作方法", "标题"],
            "moveCategory": ["AI 工具", "生图提示词", "写作方法", "› 标题"], "removeCategoryTree": ["AI 工具", "生图提示词"],
        ]
        for name in ["createSubcategory", "liftCategory", "moveCategory", "removeCategoryTree"] {
            let reply = try await post(agent, try #require(samples[name]["path"].string, "样例里没有 \(name)"), samples[name]["body"].string ?? "")
            #expect(reply.status == 200, "\(name)：\(reply.body)")
            #expect(try await tree(agent) == after[name])
        }
    }
}
