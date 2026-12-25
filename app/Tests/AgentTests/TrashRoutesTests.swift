import Foundation
import Shared
import Testing
@testable import Agent

// 废纸篓和撤销（第 1 段第 15 张工单，Shared 的 TrashAPI）：从本地接口喂收件请求，像外框那样放进废纸篓、放回、彻底删除、撤销，
// 再看列表、条数、插件的蓝勾、核心库和资料库里的文件夹；最后像插件那样再存一次。
@Suite struct TrashRoutesTests {
    typealias T = FakeTweets

    /// 存 n 条（编号 100、200、…，后存的在前），回它们在核心库里的编号，从先存的排起
    private func save(_ agent: TestAgent, _ clock: TestClock, count: Int) async throws -> [Int64] {
        for n in 1...count {
            _ = try await agent.post("/v1/collect", T.collect(root: "\(n * 100)", [T.tweet("\(n * 100)", text: "第 \(n) 条")]))
            clock.advance(days: 1)
        }
        return try agent.rows("SELECT id FROM items ORDER BY id").compactMap { $0[0].integer }
    }

    private func post(_ agent: TestAgent, _ path: String, _ body: String, origin: String? = nil) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: origin)
    }

    private func trash(_ agent: TestAgent, _ ids: [Int64], _ trashed: Bool = true) async throws -> TestAgent.Reply {
        try await post(agent, TrashAPI.trash, #"{"ids": [\#(ids.map(String.init).joined(separator: ","))], "trashed": \#(trashed)}"#)
    }

    /// 每 15 分钟几条的小表（第 1 段第 42 张，列表的条数、排第几、时间轴照它加）和照收藏一条条数的一样
    private func slotsMatch(_ agent: TestAgent) throws -> Bool {
        let table = try agent.rows("SELECT slot, source, count FROM item_slots WHERE count != 0 ORDER BY slot, source")
        return table == (try agent.rows("""
            SELECT CAST(strftime('%s', saved_at) AS INTEGER) / 900, source, COUNT(*) FROM items WHERE trashed_at IS NULL GROUP BY 1, 2 ORDER BY 1, 2
            """))
    }

    private func undo(_ agent: TestAgent, _ reply: TestAgent.Reply) async throws -> TestAgent.Reply {
        try await post(agent, TrashAPI.undo, #"{"undo": \#(reply.body["undo"].int ?? 0)}"#)
    }

    private func leads(_ agent: TestAgent, _ query: String = "") async throws -> [String?] {
        try await agent.get("/v1/items?\(query)").body["items"].array?.map { $0["lead"].string } ?? []
    }

    private func tally(_ agent: TestAgent) async throws -> [Int?] {
        let tallies = try WindowAPI.decoder.decode(MarkAPI.Tallies.self, from: try await agent.get(MarkAPI.tallies).data)
        guard let x = tallies.sources.first(where: { $0.source == "x" }) else { return [nil, nil, nil, nil] }
        return [x.total, x.unread, x.starred, x.trashed]
    }

    @Test("放进废纸篓、放回：列表、时间轴、条数、作者、插件的蓝勾都不算废纸篓里的；废纸篓自己按保存时间列；推给窗口") func trashes() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 3)
        _ = try await post(agent, MarkAPI.mark, #"{"ids": [\#(ids[0])], "starred": true}"#)
        let first = try await agent.get("/v1/events").body
        let before = first["seq"].int ?? 0, instance = first["instance"].string ?? ""

        let trashed = try await trash(agent, [ids[0], ids[1], ids[0], 999])
        #expect(trashed.status == 200)
        // 回真的变了的那几条，带撤销编号（防：重复的、没有的也算进去）
        #expect(trashed.body["changed"].array?.compactMap(\.int) == [ids[0], ids[1]] && (trashed.body["undo"].int ?? 0) > 0)
        #expect(try await leads(agent) == ["第 3 条"])
        #expect(try await leads(agent, "trash=1") == ["第 2 条", "第 1 条"])
        #expect(try await leads(agent, "trash=1&filter=starred") == ["第 1 条"])
        // 侧栏的数字：一共、未读、标星都不算废纸篓里的，废纸篓另写几条
        #expect(try await tally(agent) == [1, 1, 0, 2])
        let counts = try await agent.get("/v1/items/counts").body
        #expect(counts["total"].int == 1)
        #expect(try await agent.get("/v1/items/counts?trash=1").body["total"].int == 2)
        // 详情、按编号再要照样要得到，写着在废纸篓里；不在废纸篓里的那条不写 trashed（和原来一字不差）
        let looked = try await agent.get("/v1/items/lookup?ids=\(ids[0]),\(ids[2])").body["items"].array ?? []
        #expect(looked.map { [$0["id"], $0["trashed"]] } == [[.int(ids[2]), .null], [.int(ids[0]), .bool(true)]])
        #expect(try await agent.get("/v1/authors?source=x").body["authors"].array?.first?["count"].int == 1)
        // 插件那边：废纸篓里的不打蓝勾（用户再点保存就放回来）
        let collected = try await agent.post(PluginProtocol.Path.collected, T.query(["100", "200", "300"]))
        #expect(collected.body["collected_ids"].array?.compactMap(\.string) == ["300"])
        let events = try await agent.get("/v1/events?after=\(before)&instance=\(instance)")
        #expect(Set(events.body["changed"].array?.compactMap(\.int) ?? []) == [ids[0], ids[1]])

        // 已经在废纸篓里的再放一次：什么都不变，不记撤销
        let again = try await trash(agent, [ids[1]])
        #expect(again.body["changed"].array == [] && again.body["undo"] == .null)
        let back = try await trash(agent, [ids[1]], false)
        #expect(back.body["changed"].array?.compactMap(\.int) == [ids[1]])
        #expect(try await leads(agent) == ["第 3 条", "第 2 条"])

        // 关掉后台再开：废纸篓里的还在废纸篓里
        agent.stop(keepLibrary: true)
        let reopened = try await TestAgent.start(library: agent.library, clock: clock)
        defer { reopened.stop() }
        #expect(try await leads(reopened, "trash=1") == ["第 1 条"])
    }

    @Test("撤销：标星、标读、放进废纸篓都能撤；撤过的不能再撤；打开一条自己算读过的不记；关掉后台再开从头记") func undoes() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        let ids = try await save(agent, clock, count: 2)
        let star = try await post(agent, MarkAPI.mark, #"{"ids": [\#(ids[0]), \#(ids[1])], "starred": true}"#)
        let read = try await post(agent, MarkAPI.mark, #"{"ids": [\#(ids[0])], "read": true}"#)
        let quiet = try await post(agent, MarkAPI.mark, #"{"ids": [\#(ids[1])], "read": true, "quiet": true}"#)
        // 防：翻几十条自动算读过，把能撤的挤掉
        #expect(quiet.body["changed"].array?.compactMap(\.int) == [ids[1]] && quiet.body["undo"] == .null)
        let trashed = try await trash(agent, [ids[1]])

        // 提示条撤的是哪一步就撤哪一步：先撤标星（更早的），废纸篓那步还在
        let unstar = try await undo(agent, star)
        #expect(unstar.status == 200 && Set(unstar.body["changed"].array?.compactMap(\.int) ?? []) == Set(ids))
        #expect(unstar.body["categories"] == .bool(false))
        #expect(try agent.rows("SELECT read_state, starred, trashed_at IS NULL FROM items ORDER BY id") == [
            [.text("read"), .integer(0), .integer(1)], [.text("read"), .integer(0), .integer(0)],
        ])
        // 撤标读只撤读过没有，不碰标星；撤放进废纸篓：放回来
        _ = try await undo(agent, read)
        _ = try await undo(agent, trashed)
        #expect(try agent.rows("SELECT read_state, starred, trashed_at IS NULL FROM items ORDER BY id") == [
            [.text("unread"), .integer(0), .integer(1)], [.text("read"), .integer(0), .integer(1)],
        ])
        // 防：⌘Z 和提示条各撤一遍，同一步撤两回
        let twice = try await undo(agent, star)
        #expect(twice.status == 410 && twice.body["error"].string == "此操作已撤销，或时间过久无法撤销")

        let later = try await trash(agent, [ids[0]])
        agent.stop(keepLibrary: true)
        let reopened = try await TestAgent.start(library: agent.library, clock: clock)
        defer { reopened.stop() }
        #expect(try await undo(reopened, later).status == 410)
    }

    @Test("撤销最多记 100 步：再多从最早的扔") func undoLimit() throws {
        var log = UndoLog()
        let ids = (1...TrashAPI.maxUndo + 1).map { log.record(.created(category: Int64($0))) }
        #expect(log.step(ids[0]) == nil && log.step(ids[1]) == .created(category: 2) && log.step(ids.last!) != nil)
        // 彻底删掉的那几条从记录里拿掉；只跟它们有关的整步扔掉
        log.drop(ids.last!)
        let both = log.record(.trash([5: .init(), 6: .init()]))
        let only = log.record(.marks([5: ItemMarks.State(read: false, starred: false)], read: false, starred: true))
        log.forget(items: [5])
        #expect(log.step(both) == .trash([6: .init()]) && log.step(only) == nil)
    }

    @Test("分类能撤：放进、移出（照原来放进来的时间放回去）、新建、删掉（原来的编号、位置，里面的回来）；名字被占了撤不成，留着能再撤") func categories() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 2)
        func make(_ name: String) async throws -> TestAgent.Reply { try await post(agent, CategoryAPI.categories, #"{"name": "\#(name)"}"#) }
        let tools = try await make("AI 工具"), writing = try await make("写作")
        let toolsId = tools.body["id"].int ?? 0, writingId = writing.body["id"].int ?? 0
        let names = { try await agent.get(CategoryAPI.categories).body["categories"].array?.map { $0["name"].string } }
        let file = { (ids: [Int64], category: Int64, add: Bool) in
            try await post(agent, CategoryAPI.file, #"{"ids": [\#(ids.map(String.init).joined(separator: ","))], "category": \#(category), "add": \#(add)}"#)
        }
        _ = try await file(ids, toolsId, true)
        let addedAt = try agent.rows("SELECT added_at FROM item_categories WHERE item_id = \(ids[0])")
        clock.advance(days: 1)

        let filed = try await file([ids[0], ids[1]], writingId, true)
        _ = try await undo(agent, filed)
        #expect(try agent.rows("SELECT COUNT(*) FROM item_categories WHERE category_id = \(writingId)") == [[.integer(0)]])
        let unfiled = try await file([ids[0]], toolsId, false)
        _ = try await undo(agent, unfiled)
        // 防：撤销移出以后，它在分类里排的位置（放进来的时间）变成刚才
        #expect(try agent.rows("SELECT added_at FROM item_categories WHERE item_id = \(ids[0]) AND category_id = \(toolsId)") == addedAt)

        let removed = try await post(agent, CategoryAPI.remove, #"{"id": \#(toolsId)}"#)
        #expect(try await names() == ["写作"])
        let back = try await undo(agent, removed)
        #expect(back.body["categories"] == .bool(true) && Set(back.body["changed"].array?.compactMap(\.int) ?? []) == Set(ids))
        // 回到原来的位置、原来的编号（网页记着的「在哪些分类里」不用改）
        #expect(try await names() == ["AI 工具", "写作"])
        #expect(try agent.rows("SELECT category_id FROM item_categories WHERE item_id = \(ids[1])") == [[.integer(toolsId)]])

        let made = try await make("临时")
        _ = try await undo(agent, made)
        #expect(try await names() == ["AI 工具", "写作"])

        // 删掉「写作」以后又新建了一个叫「写作」的：撤不成，说清楚；把新的改名以后再撤就成了
        let gone = try await post(agent, CategoryAPI.remove, #"{"id": \#(writingId)}"#)
        let twin = try await make("写作")
        let taken = try await undo(agent, gone)
        #expect(taken.status == 409 && taken.body["error"].string == "已有名为「写作」的分类")
        _ = try await post(agent, CategoryAPI.rename, #"{"id": \#(twin.body["id"].int ?? 0), "name": "写作 2"}"#)
        #expect(try await undo(agent, gone).status == 200)
        let after = try await names()
        #expect(after == ["AI 工具", "写作", "写作 2"])
    }

    @Test("彻底删除：只删废纸篓里的，核心库的记录、文件夹、缩略图一起删；清空一个来源的废纸篓；删掉的再存一次照常存回来") func purges() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let photo = ListFixtures.photo(server.url("/photo/300x200.jpg"), width: 10, height: 10)
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [ListFixtures.tweet("100", handle: "alice", media: [photo])]))
        clock.advance(days: 1)
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200", text: "第 2 条")]))
        clock.advance(days: 1)
        _ = try await agent.post("/v1/collect", T.collect(root: "300", [T.tweet("300", text: "第 3 条")]))
        await agent.downloaded()
        let ids = try agent.rows("SELECT id FROM items ORDER BY id").compactMap { $0[0].integer }
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = \(ids[0])").first?.first?.text)
        let thumbnails = agent.library.appending(path: "缓存/缩略图/\(ids[0])")
        #expect(FileManager.default.fileExists(atPath: thumbnails.path))
        let starred = try await post(agent, MarkAPI.mark, #"{"ids": [\#(ids[0])], "starred": true}"#)

        // 防：没进废纸篓的被一下删掉
        let notInTrash = try await post(agent, TrashAPI.purge, #"{"ids": [\#(ids[0])]}"#)
        #expect(notInTrash.status == 200 && notInTrash.body["purged"].array == [])
        #expect(try slotsMatch(agent), "新存以后")
        let trashed = try await trash(agent, [ids[0], ids[1]])
        #expect(try slotsMatch(agent), "放进废纸篓以后")
        let purged = try await post(agent, TrashAPI.purge, #"{"ids": [\#(ids[0]), \#(ids[2])]}"#)
        #expect(purged.body["purged"].array?.compactMap(\.int) == [ids[0]])
        #expect(try slotsMatch(agent), "彻底删除以后")
        #expect(try agent.rows("SELECT COUNT(*) FROM items WHERE id = \(ids[0])") == [[.integer(0)]])
        for table in ["item_members", "files", "item_previews", "item_categories"] {
            #expect(try agent.rows("SELECT COUNT(*) FROM \(table) WHERE item_id = \(ids[0])") == [[.integer(0)]], "\(table)")
        }
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: folder).path))
        #expect(!FileManager.default.fileExists(atPath: thumbnails.path))
        // 撤销记录里不再有它：撤放进废纸篓只放回还在的那条，撤标星（只有它）撤不成
        let undone = try await undo(agent, trashed)
        #expect(undone.body["changed"].array?.compactMap(\.int) == [ids[1]])
        #expect(try slotsMatch(agent), "撤销放进废纸篓以后")
        #expect(try await undo(agent, starred).status == 410)

        // 清空一个来源的废纸篓
        _ = try await trash(agent, [ids[1], ids[2]])
        let emptied = try await post(agent, TrashAPI.purge, #"{"source": "x"}"#)
        #expect(emptied.body["purged"].array?.compactMap(\.int) == [ids[2], ids[1]])
        #expect(try agent.rows("SELECT COUNT(*) FROM items") == [[.integer(0)]])
        #expect(try await tally(agent) == [nil, nil, nil, nil])
        #expect(try slotsMatch(agent), "清空废纸篓以后")

        // 彻底删除过的再存一次：照常存成新的一条（删除名单只管评论）
        let again = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200", text: "第 2 条")]))
        #expect(again.body["status"].string == "accepted")
        #expect(try await leads(agent) == ["第 2 条"])
        #expect(try slotsMatch(agent), "再存一次以后")
    }

    @Test("废纸篓里的再存一次：从废纸篓放回来，插件说「已从废纸篓放回」；手机存它的链接也一样") func resave() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 1)
        _ = try await trash(agent, ids)
        let saved = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "第 1 条")]))
        #expect(saved.body["status"].string == "restored")
        #expect(try slotsMatch(agent), "从废纸篓放回来以后")
        let listed = try await leads(agent), inTrash = try await leads(agent, "trash=1")
        #expect(listed == ["第 1 条"] && inTrash == [])
        // 已经放回来了，再点就是平常的「已存过」
        let twice = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "第 1 条")]))
        #expect(twice.body["status"].string == "already_collected")
    }

    @Test("网页发的样例请求后台都读得懂（app/Tests/Samples/WindowMessages.json）") func samplesFromWeb() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        #expect(try await save(agent, clock, count: 7).last == 7)  // 样例删的是第 7 条
        // 先标两回，放进废纸篓的那一步正好是样例撤的第 3 步
        _ = try await post(agent, MarkAPI.mark, #"{"ids": [7], "starred": true}"#)
        _ = try await post(agent, MarkAPI.mark, #"{"ids": [6], "starred": true}"#)
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONValue.parse(Data(contentsOf: file))["webToShell"]
        func send(_ name: String) async throws -> TestAgent.Reply {
            let sample = samples[name]
            let method = try #require(sample["method"].string, "样例里没有 \(name)")
            let reply = try await agent.send(method, try #require(sample["path"].string), body: Data((sample["body"].string ?? "").utf8), origin: nil)
            // 防：网页改了正文的写法（字段名、类型），后台不认，删不掉、撤不了
            #expect(reply.status == 200, "\(name)：\(reply.body)")
            return reply
        }
        #expect(try await send("markQuiet").body["undo"] == .null)
        #expect(try await send("trashItems").body["undo"] == .int(3))
        #expect(try await send("requestTrash").body["items"].array?.map { $0["id"] } == [.int(7)])
        #expect(try await send("undo").body["changed"] == .array([.int(7)]))
        _ = try await send("trashItems")
        #expect(try await send("purgeItems").body["purged"] == .array([.int(7)]))
        #expect(try await send("emptyTrash").body["purged"] == .array([]))
    }

    @Test("写错了说清哪里不对；插件和网页脚本用不了（带 Origin 的不收）；只收 POST") func rejects() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 1)
        _ = try await trash(agent, ids)
        let plugin = try await post(agent, TrashAPI.purge, #"{"source": "x"}"#, origin: TestAgent.pluginOrigin)
        #expect(plugin.status == 403)
        #expect(try agent.rows("SELECT COUNT(*) FROM items") == [[.integer(1)]])
        let cases: [(String, String, String)] = [
            (TrashAPI.trash, "不是 JSON", "正文不是合法的 JSON"),
            (TrashAPI.trash, #"{"ids": [1]}"#, "trashed 要写 true（放进废纸篓）或 false（放回）"),
            (TrashAPI.trash, #"{"ids": [], "trashed": true}"#, "ids 要 1～\(TrashAPI.maxIds) 个收藏的编号"),
            (TrashAPI.trash, #"{"ids": [1], "trashed": true, "all": true}"#, "不认识的一项：all"),
            // 防：写错一个字段名，把整个废纸篓清空
            (TrashAPI.purge, #"{}"#, "ids、source 要写一样"),
            (TrashAPI.purge, #"{"ids": [1], "source": "x"}"#, "ids、source 只能写一样"),
            (TrashAPI.purge, #"{"source": ""}"#, "source 要来源的编号，例如 x"),
            (TrashAPI.purge, #"{"sources": "x"}"#, "不认识的一项：sources"),
            (TrashAPI.undo, #"{"undo": "1"}"#, "undo 要撤销编号"),
        ]
        for (path, body, message) in cases {
            let reply = try await post(agent, path, body)
            #expect(reply.status == 400, "\(path) \(body)")
            #expect(reply.body["error"].string == message, "\(path) \(body)")
        }
        #expect(try await agent.send("GET", TrashAPI.undo, origin: nil).status == 405)
        #expect(try agent.rows("SELECT COUNT(*) FROM items") == [[.integer(1)]])
    }
}
