import Foundation
import Shared
import Testing
@testable import Agent

// 阅读状态和标星（第 1 段第 12 张工单，Shared 的 MarkAPI）：从本地接口喂收件请求，像外框那样来标、来筛、来数，再看核心库。
@Suite struct MarkRoutesTests {
    typealias T = FakeTweets

    /// 存 n 条（编号 100、200、…，后存的在前），回它们在核心库里的编号，从先存的排起
    private func save(_ agent: TestAgent, _ clock: TestClock, count: Int) async throws -> [Int64] {
        for n in 1...count {
            _ = try await agent.post("/v1/collect", T.collect(root: "\(n * 100)", [T.tweet("\(n * 100)", text: "第 \(n) 条")]))
            clock.advance(days: 1)
        }
        return try agent.rows("SELECT id FROM items ORDER BY id").compactMap { $0[0].integer }
    }

    private func mark(_ agent: TestAgent, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", MarkAPI.mark, body: Data(body.utf8), origin: nil)
    }

    private func leads(_ agent: TestAgent, _ query: String) async throws -> [String?] {
        try await agent.get("/v1/items?\(query)").body["items"].array?.map { $0["lead"].string } ?? []
    }

    @Test("标已读、标星：列表里那一条跟着变，回的是真的变了的那几条，推给窗口") func marks() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 3)
        let first = try await agent.get("/v1/events").body
        let before = first["seq"].int ?? 0, instance = first["instance"].string ?? ""
        // 新存的都算未读、没标星
        #expect(try await agent.get("/v1/items").body["items"].array?.map { [$0["read"], $0["starred"]] } == Array(repeating: [.bool(false), .bool(false)], count: 3))

        let read = try await mark(agent, #"{"ids": [\#(ids[0]), \#(ids[1]), \#(ids[0])], "read": true}"#)
        #expect(read.status == 200)
        #expect(read.body["changed"].array?.compactMap(\.int) == [ids[0], ids[1]])
        // 防：本来就是这样的也算「变了」，窗口白白再要一遍
        let again = try await mark(agent, #"{"ids": [\#(ids[1]), \#(ids[2])], "read": true, "starred": false}"#)
        #expect(again.body["changed"].array?.compactMap(\.int) == [ids[2]])
        let starred = try await mark(agent, #"{"ids": [\#(ids[2]), 999], "starred": true}"#)
        #expect(starred.body["changed"].array?.compactMap(\.int) == [ids[2]])

        let lookup = try await agent.get("/v1/items/lookup?ids=\(ids[0]),\(ids[2])").body["items"].array ?? []
        #expect(lookup.map { [$0["read"], $0["starred"]] } == [[.bool(true), .bool(true)], [.bool(true), .bool(false)]])
        let events = try await agent.get("/v1/events?after=\(before)&instance=\(instance)")
        #expect(Set(events.body["changed"].array?.compactMap(\.int) ?? []) == Set(ids))

        let unread = try await mark(agent, #"{"ids": [\#(ids[0])], "read": false}"#)
        #expect(unread.body["changed"].array?.compactMap(\.int) == [ids[0]])
        #expect(try agent.rows("SELECT read_state, starred FROM items ORDER BY id") == [
            [.text("unread"), .integer(0)], [.text("read"), .integer(0)], [.text("read"), .integer(1)],
        ])
    }

    @Test("按未读、标星筛：列表、时间轴、各来源的条数都对得上") func filters() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 4)
        _ = try await mark(agent, #"{"ids": [\#(ids[1]), \#(ids[3])], "read": true}"#)
        _ = try await mark(agent, #"{"ids": [\#(ids[0]), \#(ids[1])], "starred": true}"#)

        #expect(try await leads(agent, "source=x") == ["第 4 条", "第 3 条", "第 2 条", "第 1 条"])
        #expect(try await leads(agent, "source=x&filter=unread") == ["第 3 条", "第 1 条"])
        #expect(try await leads(agent, "source=x&filter=starred") == ["第 2 条", "第 1 条"])
        // 一段一段地接着要也照筛过的排：第几条、一共几条都只数这一类
        let page = try await agent.get("/v1/items?source=x&filter=unread&before=\(ids[2])").body
        #expect(page["items"].array?.map { $0["lead"].string } == ["第 1 条"])
        #expect(page["start"].int == 1)
        #expect(page["total"].int == 2)
        let around = try await agent.get("/v1/items?source=x&filter=starred&limit=1&around=\(ids[0])").body
        #expect(around["items"].array?.map { $0["lead"].string } == ["第 1 条"])
        #expect(around["start"].int == 1)

        // 时间轴：一天存一条，筛过的只数这一类
        let first = Int64((TestAgent.now.timeIntervalSince1970 * 1000).rounded())
        let edges = (0...4).map { String(first + Int64($0) * 86_400_000) }.joined(separator: ",")
        #expect(try await agent.get("/v1/items/counts?source=x&edges=\(edges)").body["counts"].array?.compactMap(\.int) == [1, 1, 1, 1])
        let unread = try await agent.get("/v1/items/counts?source=x&filter=unread&edges=\(edges)").body
        #expect(unread["counts"].array?.compactMap(\.int) == [1, 0, 1, 0])
        #expect(unread["total"].int == 2)

        let tallies = try await agent.get(MarkAPI.tallies)
        #expect(tallies.status == 200)
        #expect(try WindowAPI.decoder.decode(MarkAPI.Tallies.self, from: tallies.data)
            == MarkAPI.Tallies(sources: [MarkAPI.Tally(source: "x", total: 4, unread: 2, starred: 2, unsorted: 4)]))
        #expect(try await agent.get("/v1/items?filter=read").status == 400)
        #expect(try await agent.get("/v1/items?filter=read").body["error"].string == "filter 只能是 unread、starred")
    }

    @Test("筛选走只收这一类的索引，不把整张表从头翻一遍") func filtersUseIndexes() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let database = try SQLite(path: agent.library.appending(path: "数据库/\(CoreDatabase.fileName)").path)
        // 防：条件写成参数（read_state = ?），SQLite 认不出和索引的条件是一回事，几十万条时筛一下要等很久
        for (filter, index) in [(WindowAPI.Filter.unread, "items_unread"), (.starred, "items_starred")] {
            let scope = ItemPages.Scope(source: "x", filter: filter)
            let plan = try database.rows("EXPLAIN QUERY PLAN SELECT id FROM items WHERE \(scope.sql) ORDER BY saved_at DESC, id DESC LIMIT 50", scope.values)
            #expect(plan.contains { ($0.last?.text ?? "").contains(index) }, "\(filter)：\(plan)")
        }
        #if os(macOS)
        // 只在 Mac 上：几个索引都能用时挑哪个，各版 SQLite 不一样；用户用的是 Mac 系统带的那份
        let tally = try database.rows("EXPLAIN QUERY PLAN SELECT source, COUNT(*) FROM items WHERE read_state = 'unread' AND trashed_at IS NULL GROUP BY source")
        #expect(tally.contains { ($0.last?.text ?? "").contains("items_unread") }, "\(tally)")
        #endif
    }

    @Test("插件重新抓取不改读过和星标；关掉后台再开还在") func survives() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        let ids = try await save(agent, clock, count: 2)
        _ = try await mark(agent, #"{"ids": [\#(ids[0])], "read": true, "starred": true}"#)
        // 防：重新抓取把读过的改回未读、把星标抹掉
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [T.tweet("100", text: "重新抓取后的全文")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "又存一次")]))
        #expect(try agent.rows("SELECT lead, read_state, starred FROM items ORDER BY id") == [
            [.text("重新抓取后的全文"), .text("read"), .integer(1)], [.text("第 2 条"), .text("unread"), .integer(0)],
        ])
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await again.get("/v1/items/lookup?ids=\(ids[0])").body["items"].array?.first.map { [$0["read"], $0["starred"]] }
            == [.bool(true), .bool(true)])
        #expect(try await leads(again, "filter=starred") == ["重新抓取后的全文"])
    }

    @Test("网页发的样例请求后台都读得懂（app/Tests/Samples/WindowMessages.json）") func samplesFromWeb() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        #expect(try await save(agent, clock, count: 7).last == 7)  // 样例标的是第 7 条
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONValue.parse(Data(contentsOf: file))["webToShell"]
        for name in ["requestMark", "requestTallies"] {
            let sample = samples[name]
            let method = try #require(sample["method"].string, "样例里没有 \(name)")
            let reply = try await agent.send(method, try #require(sample["path"].string), body: Data((sample["body"].string ?? "").utf8), origin: nil)
            // 防：网页改了正文的写法（字段名、类型），后台不认，标星一直标不上
            #expect(reply.status == 200, "\(name)：\(reply.body)")
        }
        #expect(try agent.rows("SELECT starred FROM items WHERE id = 7") == [[.integer(1)]])
    }

    @Test("写错了不标，原话说清哪里不对；只给窗口") func rejects() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let ids = try await save(agent, clock, count: 1)
        for (body, message) in [
            (#"{"ids": [\#(ids[0])]}"#, "read、starred、withheld 至少写一样"),
            (#"{"ids": [], "read": true}"#, "ids 要 1～3000 个收藏的编号"),
            (#"{"ids": ["\#(ids[0])"], "read": true}"#, "ids 要 1～3000 个收藏的编号"),
            (#"{"ids": [0], "read": true}"#, "ids 要 1～3000 个收藏的编号"),
            (#"{"ids": [\#(ids[0])], "read": "yes"}"#, "read 要写 true 或 false"),
            (#"{"ids": [\#(ids[0])], "star": true}"#, "不认识的标记：star"),
            ("不是 JSON", "要标的不是合法的 JSON"),
        ] {
            let reply = try await mark(agent, body)
            #expect(reply.status == 400, "\(body)")
            #expect(reply.body["error"].string == message, "\(body)")
        }
        #expect(try agent.rows("SELECT read_state, starred FROM items") == [[.text("unread"), .integer(0)]])
        // 防：插件（或冒充插件的网页脚本）改掉读过、星标，或者数出用户存了多少
        let body = Data(#"{"ids": [\#(ids[0])], "read": true}"#.utf8)
        #expect(try await agent.send("POST", MarkAPI.mark, body: body).status == 403)
        #expect(try await agent.send("POST", MarkAPI.mark, body: body, origin: "https://x.com").status == 403)
        #expect(try await agent.get(MarkAPI.tallies, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.send("GET", MarkAPI.mark, origin: nil).status == 405)
        #expect(try await agent.send("POST", MarkAPI.tallies, origin: nil).status == 405)
        #expect(try agent.rows("SELECT read_state FROM items") == [[.text("unread")]])
    }
}
