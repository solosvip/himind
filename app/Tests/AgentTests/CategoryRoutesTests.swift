import Foundation
import Shared
import Testing
@testable import Agent

// 分类（第 1 段第 13 张工单，Shared 的 CategoryAPI）：从本地接口喂收件请求，像外框那样来建分类、放进去、按分类看，再看核心库。
@Suite struct CategoryRoutesTests {
    typealias T = FakeTweets

    /// 存 n 条（编号 100、200、…，后存的在前），回它们在核心库里的编号，从先存的排起
    private func save(_ agent: TestAgent, _ clock: TestClock, count: Int) async throws -> [Int64] {
        for n in 1...count {
            _ = try await agent.post("/v1/collect", T.collect(root: "\(n * 100)", [T.tweet("\(n * 100)", text: "第 \(n) 条")]))
            clock.advance(days: 1)
        }
        return try agent.rows("SELECT id FROM items ORDER BY id").compactMap { $0[0].integer }
    }

    private func post(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    /// 新建一个，回它的编号
    private func create(_ agent: TestAgent, _ name: String) async throws -> Int64 {
        try #require(try await post(agent, CategoryAPI.categories, #"{"name":"\#(name)"}"#).body["id"].int)
    }

    private func names(_ agent: TestAgent) async throws -> [String?] {
        try await agent.get(CategoryAPI.categories).body["categories"].array?.map { $0["name"].string } ?? []
    }

    private func leads(_ agent: TestAgent, _ query: String) async throws -> [String?] {
        try await agent.get("/v1/items?\(query)").body["items"].array?.map { $0["lead"].string } ?? []
    }

    @Test("新建、改名、排顺序、删掉：回话照新的样子，关掉后台再开还是那样") func lifecycle() async throws {
        let agent = try await TestAgent.start()
        #expect(try await agent.get(CategoryAPI.categories).body == .object(["categories": .array([])]))
        let tools = try await create(agent, "AI 工具")
        let prompts = try await create(agent, "  生图提示词 ")
        let writing = try await create(agent, "写作方法")
        // 新建的排在最后；名字去掉头尾的空白
        #expect(try await names(agent) == ["AI 工具", "生图提示词", "写作方法"])

        let renamed = try await post(agent, CategoryAPI.rename, #"{"id":\#(writing),"name":"写作"}"#)
        #expect(renamed.status == 200)
        // 带着拼音首字母（⌘K、搜索面板里打首字母找得到，第 19 张工单），改了名跟着换
        #expect(renamed.body == .object(["id": .int(writing), "name": .string("写作"), "initials": .string("xz")]))
        let ordered = try await post(agent, CategoryAPI.order, #"{"ids":[\#(writing),\#(tools),\#(prompts)]}"#)
        #expect(ordered.body["categories"].array?.map { $0["name"].string } == ["写作", "AI 工具", "生图提示词"])
        #expect(ordered.body["categories"].array?.map { $0["initials"].string } == ["xz", "agj", "sttsc"])
        let removed = try await post(agent, CategoryAPI.remove, #"{"id":\#(tools)}"#)
        #expect(removed.status == 200)
        // 删分类能撤销（第 15 张工单）：回话里多一个撤销编号
        #expect(removed.body["items"] == .array([]) && (removed.body["undo"].int ?? 0) > 0)
        // 删掉以后再新建：排在最后，不占删掉的那个的位置
        _ = try await create(agent, "一人公司")
        let expected: [String?] = ["写作", "生图提示词", "一人公司"]
        #expect(try await names(agent) == expected)

        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await names(again) == expected)
    }

    @Test("放进、移出：回真的变了的那几条、推给窗口；列表每条写着在哪几个分类里") func filing() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 3)
        let tools = try await create(agent, "AI 工具")
        let prompts = try await create(agent, "生图提示词")
        let first = try await agent.get("/v1/events").body
        let before = first["seq"].int ?? 0, instance = first["instance"].string ?? ""

        let put = try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0]),\#(ids[1]),\#(ids[0]),999],"category":\#(prompts),"add":true}"#)
        #expect(put.status == 200)
        // 同一条写两遍、已经没有了的不算
        #expect(put.body["changed"].array?.compactMap(\.int) == [ids[0], ids[1]])
        // 防：本来就在里面的也算「变了」，窗口白白再要一遍
        let again = try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[1]),\#(ids[2])],"category":\#(prompts),"add":true}"#)
        #expect(again.body["changed"].array?.compactMap(\.int) == [ids[2]])
        _ = try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0])],"category":\#(tools),"add":true}"#)
        let events = try await agent.get("/v1/events?after=\(before)&instance=\(instance)")
        #expect(Set(events.body["changed"].array?.compactMap(\.int) ?? []) == Set(ids))

        // 一条在几个分类里：照侧栏的顺序写，不照放进去的先后（第 1 条先放进「生图提示词」，侧栏里「AI 工具」在上面）
        func filed() async throws -> [[Int64]?] {
            try await agent.get("/v1/items/lookup?ids=\(ids[0]),\(ids[1])").body["items"].array?.map { $0["categories"].array?.compactMap(\.int) } ?? []
        }
        #expect(try await filed() == [[prompts], [tools, prompts]])
        _ = try await post(agent, CategoryAPI.order, #"{"ids":[\#(prompts),\#(tools)]}"#)
        #expect(try await filed() == [[prompts], [prompts, tools]])

        let out = try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0]),\#(ids[2])],"category":\#(tools),"add":false}"#)
        #expect(out.body["changed"].array?.compactMap(\.int) == [ids[0]])
        #expect(try agent.rows("SELECT category_id, item_id FROM item_categories ORDER BY category_id, item_id") == [
            [.integer(prompts), .integer(ids[0])], [.integer(prompts), .integer(ids[1])], [.integer(prompts), .integer(ids[2])],
        ])
    }

    @Test("按分类看：列表、一段一段接着要、时间轴、各分类几条都只数这个分类里的，能再按未读、标星筛") func scope() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 4)
        let prompts = try await create(agent, "生图提示词")
        let tools = try await create(agent, "AI 工具")
        _ = try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0]),\#(ids[2]),\#(ids[3])],"category":\#(prompts),"add":true}"#)
        _ = try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0])],"category":\#(tools),"add":true}"#)
        _ = try await agent.send("POST", MarkAPI.mark, body: Data(#"{"ids":[\#(ids[3])],"read":true,"starred":true}"#.utf8), origin: nil)

        #expect(try await leads(agent, "source=x&category=\(prompts)") == ["第 4 条", "第 3 条", "第 1 条"])
        #expect(try await leads(agent, "source=x&category=\(prompts)&filter=unread") == ["第 3 条", "第 1 条"])
        #expect(try await leads(agent, "source=x&category=\(prompts)&filter=starred") == ["第 4 条"])
        #expect(try await leads(agent, "category=\(tools)") == ["第 1 条"])
        // 接着要的一段也照这个分类排：第几条、一共几条只数这个分类里的
        let page = try await agent.get("/v1/items?source=x&category=\(prompts)&before=\(ids[2])").body
        #expect(page["items"].array?.map { $0["lead"].string } == ["第 1 条"])
        #expect(page["start"].int == 2)
        #expect(page["total"].int == 3)

        let first = Int64((TestAgent.now.timeIntervalSince1970 * 1000).rounded())
        let edges = (0...4).map { String(first + Int64($0) * 86_400_000) }.joined(separator: ",")
        let counts = try await agent.get("/v1/items/counts?source=x&category=\(prompts)&edges=\(edges)").body
        #expect(counts["counts"].array?.compactMap(\.int) == [1, 0, 1, 1])
        #expect(counts["total"].int == 3)

        let tallies = try WindowAPI.decoder.decode(MarkAPI.Tallies.self, from: try await agent.get(MarkAPI.tallies).data)
        #expect(tallies.categories == [MarkAPI.CategoryTally(category: prompts, source: "x", count: 3),
                                       MarkAPI.CategoryTally(category: tools, source: "x", count: 1)])
        #expect(try await agent.get("/v1/items?category=0").body["error"].string == "category 要分类的编号，尚未归类写 none")
        // 没有的分类：一条都没有，不报错（刚删掉的分类，窗口还开着它的列表）
        #expect(try await leads(agent, "category=999") == [])
    }

    @Test("按分类看照样顺着保存时间的索引取，不把整张表从头翻一遍") func scopeUsesIndex() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let database = try SQLite(path: agent.library.appending(path: "数据库/\(CoreDatabase.fileName)").path)
        let scope = ItemPages.Scope(source: "x", category: 1)
        let plan = try database.rows("EXPLAIN QUERY PLAN SELECT id FROM items WHERE \(scope.sql) ORDER BY saved_at DESC, id DESC LIMIT 50", scope.values)
        // 防：几十万条时点开一个分类，把整张收藏表挨个比一遍
        #expect(!plan.contains { ($0.last?.text ?? "") == "SCAN items" }, "\(plan)")
    }

    @Test("删分类：里面的收藏不删，只是不在里面了；回原来在里面的几条、推给窗口") func remove() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 3)
        let prompts = try await create(agent, "生图提示词")
        let tools = try await create(agent, "AI 工具")
        _ = try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0]),\#(ids[2])],"category":\#(prompts),"add":true}"#)
        _ = try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0])],"category":\#(tools),"add":true}"#)
        let first = try await agent.get("/v1/events").body
        let before = first["seq"].int ?? 0, instance = first["instance"].string ?? ""

        let removed = try await post(agent, CategoryAPI.remove, #"{"id":\#(prompts)}"#)
        // 照列表的顺序：后存的在前
        #expect(removed.body["items"].array?.compactMap(\.int) == [ids[2], ids[0]])
        #expect(try agent.rows("SELECT COUNT(*) FROM items")[0][0].integer == 3)
        #expect(try agent.rows("SELECT category_id, item_id FROM item_categories") == [[.integer(tools), .integer(ids[0])]])
        let events = try await agent.get("/v1/events?after=\(before)&instance=\(instance)")
        #expect(Set(events.body["changed"].array?.compactMap(\.int) ?? []) == Set([ids[0], ids[2]]))
        #expect(try await names(agent) == ["AI 工具"])
        #expect(try await post(agent, CategoryAPI.remove, #"{"id":\#(prompts)}"#).status == 404)
        #expect(try agent.rows("PRAGMA foreign_key_check").isEmpty)
    }

    @Test("插件重新抓取不改分类；关掉后台再开还在") func survives() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        let ids = try await save(agent, clock, count: 2)
        let prompts = try await create(agent, "生图提示词")
        _ = try await post(agent, CategoryAPI.file, #"{"ids":[\#(ids[0])],"category":\#(prompts),"add":true}"#)
        // 防：重新抓取、再存一次把放进去的分类抹掉
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [T.tweet("100", text: "重新抓取后的全文")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "又存一次")]))
        #expect(try await leads(agent, "category=\(prompts)") == ["重新抓取后的全文"])
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await leads(again, "category=\(prompts)") == ["重新抓取后的全文"])
        #expect(try await again.get("/v1/items/lookup?ids=\(ids[0])").body["items"].array?.first?["categories"] == .array([.int(prompts)]))
    }

    @Test("网页发的样例请求后台都读得懂（app/Tests/Samples/WindowMessages.json）") func samplesFromWeb() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        #expect(try await save(agent, clock, count: 7).last == 7)  // 样例放进去的是第 7 条
        #expect(try await create(agent, "AI 工具") == 1)
        #expect(try await create(agent, "生图提示词") == 2)
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONValue.parse(Data(contentsOf: file))["webToShell"]
        for name in ["requestCategories", "createCategory", "renameCategory", "fileItems", "requestCategory", "requestUnsorted", "orderCategories", "removeCategory"] {
            let sample = samples[name]
            let method = try #require(sample["method"].string, "样例里没有 \(name)")
            let reply = try await agent.send(method, try #require(sample["path"].string), body: Data((sample["body"].string ?? "").utf8), origin: nil)
            // 防：网页改了正文的写法（字段名、类型），后台不认，分类一直改不上
            #expect(reply.status == 200, "\(name)：\(reply.body)")
        }
        #expect(try await names(agent) == ["生图提示词", "AI 工具"])
        #expect(try agent.rows("SELECT category_id, item_id FROM item_categories") == [[.integer(2), .integer(7)]])
    }

    @Test("写错了不改，原话说清哪里不对；只给窗口") func rejects() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 1)
        let prompts = try await create(agent, "生图提示词")
        let long = String(repeating: "长", count: CategoryAPI.maxName + 1)
        for (path, body, status, message) in [
            (CategoryAPI.categories, #"{"name":"   "}"#, 400, "分类名称不能为空"),
            (CategoryAPI.categories, #"{"name":"\#(long)"}"#, 400, "分类名称最多 40 个字"),
            (CategoryAPI.categories, #"{"name":" 生图提示词"}"#, 409, "已有名为「生图提示词」的分类"),
            (CategoryAPI.categories, #"{"title":"工具"}"#, 400, "不认识的一项：title"),
            (CategoryAPI.categories, #"{"name":3}"#, 400, "name 要分类名称"),
            (CategoryAPI.categories, "不是 JSON", 400, "正文不是合法的 JSON"),
            (CategoryAPI.rename, #"{"id":999,"name":"工具"}"#, 404, "此分类不存在，可能已被删除"),
            (CategoryAPI.rename, #"{"id":"\#(prompts)","name":"工具"}"#, 400, "id 要分类的编号"),
            (CategoryAPI.order, #"{"ids":[]}"#, 400, "ids 要全部分类的编号，照新的顺序"),
            (CategoryAPI.order, #"{"ids":[\#(prompts),\#(prompts)]}"#, 409, "分类已有变动，请重新排序"),
            (CategoryAPI.order, #"{"ids":[999]}"#, 409, "分类已有变动，请重新排序"),
            (CategoryAPI.file, #"{"ids":[\#(ids[0])],"category":999,"add":true}"#, 404, "此分类不存在，可能已被删除"),
            (CategoryAPI.file, #"{"ids":[],"category":\#(prompts),"add":true}"#, 400, "ids 要 1～3000 个收藏的编号"),
            (CategoryAPI.file, #"{"ids":[\#(ids[0])],"category":\#(prompts),"add":"yes"}"#, 400, "add 要写 true（放进去）或 false（移出来）"),
            (CategoryAPI.file, #"{"ids":[\#(ids[0])],"category":\#(prompts)}"#, 400, "add 要写 true（放进去）或 false（移出来）"),
        ] {
            let reply = try await post(agent, path, body)
            #expect(reply.status == status, "\(path) \(body)")
            #expect(reply.body["error"].string == message, "\(path) \(body)")
        }
        // 改名成自己现在的名字不算重
        #expect(try await post(agent, CategoryAPI.rename, #"{"id":\#(prompts),"name":"生图提示词"}"#).status == 200)
        #expect(try await names(agent) == ["生图提示词"])
        #expect(try agent.rows("SELECT COUNT(*) FROM item_categories")[0][0].integer == 0)
        // 防：插件（或冒充插件的网页脚本）改掉分类，或者读出用户分了哪些类
        let body = Data(#"{"ids":[\#(ids[0])],"category":\#(prompts),"add":true}"#.utf8)
        #expect(try await agent.send("POST", CategoryAPI.file, body: body).status == 403)
        #expect(try await agent.send("POST", CategoryAPI.file, body: body, origin: "https://x.com").status == 403)
        #expect(try await agent.get(CategoryAPI.categories, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.send("GET", CategoryAPI.file, origin: nil).status == 405)
        #expect(try await agent.send("PUT", CategoryAPI.categories, origin: nil).status == 405)
        #expect(try agent.rows("SELECT COUNT(*) FROM item_categories")[0][0].integer == 0)
    }

    @Test("名单变了推一句：新建、改名、图标、说明、排顺序、挪上一层、删掉、撤销都说；没改成、只是放进去一条的不说") func pushesList() async throws {
        let agent = try await TestAgent.start(eventsHold: .milliseconds(50)), clock = TestClock()
        defer { agent.stop() }
        let item = try await save(agent, clock, count: 1)[0]
        let first = try await agent.get("/v1/events")
        let instance = try #require(first.body["instance"].string)
        var seq = try #require(first.body["seq"].int)
        /// 上回问过以后：哪几条收藏变了、说没说名单变了
        func news() async throws -> (items: [Int64], list: Bool) {
            let reply = try await agent.get("/v1/events?after=\(seq)&instance=\(instance)")
            seq = try #require(reply.body["seq"].int)
            return (reply.body["changed"].array?.compactMap(\.int) ?? [], reply.body["categories"] == .bool(true))
        }
        func expectList(_ what: Comment) async throws {
            let heard = try await news()
            #expect(heard.list && heard.items.isEmpty, what)
        }
        let one = try await create(agent, "AI 工具")
        try await expectList("新建")
        let two = try await create(agent, "写作")
        try await expectList("又建一个")
        for (path, body) in [(CategoryAPI.rename, #"{"id":\#(two),"name":"写作方法"}"#), (CategoryAPI.icon, #"{"id":\#(two),"icon":"book"}"#),
                             (CategoryAPI.note, #"{"id":\#(two),"note":"收怎么写"}"#), (CategoryAPI.order, #"{"ids":[\#(two),\#(one)]}"#),
                             (CategoryAPI.move, #"{"id":\#(one),"parent":\#(two)}"#)] {
            #expect(try await post(agent, path, body).status == 200, "\(path)")
            try await expectList("\(path)")
        }
        // 没改成（名字是空的）：名单没变，不说。挪到「写作方法」下面以后改叫「写作方法」是行的：不在一层（待定第 150 张）
        #expect(try await post(agent, CategoryAPI.rename, #"{"id":\#(one),"name":" "}"#).status != 200)
        #expect(try await news() == ([], false))
        // 放进去一条：是那条收藏变了，不是名单（防：每放一条窗口都把分类再要一遍）
        _ = try await post(agent, CategoryAPI.file, #"{"category":\#(one),"ids":[\#(item)],"add":true}"#)
        #expect(try await news() == ([item], false))
        // 删掉：里面那条变了，名单也变了；撤销也是
        let removed = try await post(agent, CategoryAPI.remove, #"{"id":\#(one)}"#)
        #expect(try await news() == ([item], true))
        let undo = try #require(removed.body["undo"].int)
        #expect(try await post(agent, TrashAPI.undo, #"{"undo":\#(undo)}"#).status == 200)
        #expect(try await news() == ([item], true))
    }
}
