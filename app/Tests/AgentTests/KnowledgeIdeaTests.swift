import Foundation
import Shared
import Testing
@testable import Agent

// 选题写没写过、还来不来得及（工单 知识库 25）：三种状态来回改、撤得回，重新拆不丢；写着日子的过了那天自己排到后面；认不准的日子不当过时。内容全是编的。
@Suite struct KnowledgeIdeaTests {
    typealias State = Knowledge.Idea.State
    static let direction = TopicUsesTests.ideas

    /// 拆出一条选题，回它的号
    @discardableResult
    static func idea(_ library: Library, _ item: String, _ title: String, due: String = "一直能写", kind: String = "清单") async throws -> String {
        try await TopicUsesTests.entry(library, item, direction, title, fields: [.init(name: "时效", text: due), .init(name: "内容类型", text: kind)])
    }

    static func library(_ clock: TestClock) throws -> Library {
        let root = TestTemp.root.appending(path: "himind-idea-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return try Library(root: root, now: { clock.date }, timeZone: try #require(TimeZone(identifier: "Asia/Shanghai")))
    }

    @discardableResult
    static func mark(_ library: Library, _ id: String, _ state: State, _ url: String? = nil) async throws -> Knowledge.Changed {
        try await library.withKnowledge { try $0.change(.init(op: .status, id: id, state: state, url: url), at: $0.clock.now()).reply }
    }

    static func list(_ library: Library, _ state: State?, group: String? = nil) async throws -> Knowledge.Entries {
        try await library.withKnowledge { try $0.entries(direction: direction, group: group, state: state, offset: 0, limit: 50) }
    }

    private static func ids(_ library: Library, _ state: State?, group: String? = nil) async throws -> [String] {
        try await list(library, state, group: group).rows.map(\.first.id)
    }

    private static func idea(_ library: Library, _ id: String) async throws -> Knowledge.Idea? { try await library.knowledgeEntry(id).first.idea }

    // MARK: - 三种状态

    @Test("未写、已写、已过时来回改，每一种只列自己的、分组和左栏的数跟着；网址只有已写的留着；每一步都撤得回") func states() async throws {
        let clock = TestClock(), library = try Self.library(clock)
        let a = try await Self.idea(library, "9601", "窗台上种菜的第一个月"), b = try await Self.idea(library, "9602", "一把剪刀剪出三种叶子", kind: "教程")
        #expect(try await Self.idea(library, a) == .init(state: .unwritten))
        #expect(Set(try await Self.ids(library, .unwritten)) == [a, b])
        #expect(try await Self.ids(library, .written).isEmpty)

        let first = clock.date
        try await Self.mark(library, a, .written, "写好了，发在这里：https://mp.weixin.qq.com/s/balcony?utm_source=feed。")
        let written = Knowledge.Idea(state: .written, at: first, url: "https://mp.weixin.qq.com/s/balcony")
        #expect(try await Self.idea(library, a) == written)
        let kept = try await Self.list(library, .unwritten)
        #expect(kept.rows.map(\.first.id) == [b] && kept.total == 1 && kept.groups?.map(\.name) == ["教程"])
        #expect(try await Self.ids(library, .written) == [a])
        #expect(try await Self.ids(library, .written, group: "清单") == [a])
        #expect(try await Self.ids(library, .written, group: "教程").isEmpty)
        #expect(try await Set(Self.ids(library, nil)) == [a, b], "不说哪一种的全列")
        let counted = try #require(try await library.knowledgeDirections().directions.first { $0.id == Self.direction })
        #expect(counted.ideas == .init(unwritten: 1, written: 1, passed: 0) && counted.entries == 2)
        #expect(try await library.knowledgeDirections().directions.filter { $0.ideas != nil }.map(\.use) == [.pick])

        // 晚一天补上另一个网址：还是头一回标成已写那天
        clock.advance(days: 1)
        try await Self.mark(library, a, .written, "example.com/balcony")
        #expect(try await Self.idea(library, a) == .init(state: .written, at: first, url: "https://example.com/balcony"))
        try await Self.mark(library, b, .written)
        #expect(try await Self.ids(library, .written) == [b, a], "刚标的在前")

        let passed = try await Self.mark(library, a, .passed, "https://example.com/balcony")
        #expect(try await Self.idea(library, a) == .init(state: .passed, at: clock.date), "只有已写的带网址")
        try await KnowledgeTreeTests.change(library, .init(op: .undo, turn: passed.turn))
        #expect(try await Self.idea(library, a) == .init(state: .written, at: first, url: "https://example.com/balcony"), "网址也撤得回来")
        try await Self.mark(library, a, .unwritten)
        #expect(try await Self.idea(library, a) == .init(state: .unwritten))

        for wrong in ["还没发", "3.5 倍", "https://", "https://localhost/a"] {
            await #expect(throws: Rejection.self, "\(wrong)") { try await Self.mark(library, a, .written, wrong) }
        }
        #expect(try await Self.idea(library, a) == .init(state: .unwritten), "网址不对的整个没标")
        await #expect(throws: Rejection.self) { try await KnowledgeTreeTests.change(library, .init(op: .status, id: a)) }
    }

    @Test("重新拆那条收藏：标过的还在；这回没拆出来的，标过的留着、没人动过的收起来；AI 碰不了；带到另一台也在") func keepsMark() async throws {
        let clock = TestClock(), library = try Self.library(clock)
        let id = try await Self.idea(library, "9601", "窗台上种菜的第一个月")
        try await Self.mark(library, id, .written, "https://example.com/balcony")
        let marked = try #require(try await Self.idea(library, id))
        clock.advance(days: 3)
        #expect(try await Self.idea(library, "9601", "窗台上种菜的第一个月", due: "要赶在 12 月 1 日以前") == id, "重新拆出来还是同一份（检查自己的准备）")
        #expect(try await Self.idea(library, id) == .init(state: .written, at: marked.at, url: marked.url, due: "2026-12-01"))

        let other = try await Self.idea(library, "9601", "阳台朝北能种什么")
        #expect(try await Self.ids(library, .written) == [id])
        #expect(try await Self.ids(library, .unwritten) == [other])
        let third = try await Self.idea(library, "9601", "浇水浇到什么时候停")
        #expect(try await Self.ids(library, .unwritten) == [third], "没标过的那一份收起来了")

        await #expect(throws: KnowledgeTurn.UserOwned.self) {
            try await library.withKnowledge { store in _ = try store.turn(.ai, at: clock.date) { _ = try $0.update(.entries, id, ["status": .null]) } }
        }

        let path = try await library.withKnowledge { try $0.database.rows("SELECT folder FROM items WHERE source_id = '9601'")[0][0].text ?? "" }
        let file = await library.root.appending(path: path).appending(path: KnowledgeSplitFile.name), data = try Data(contentsOf: file)
        let mac = try Self.library(clock)
        try await KnowledgeLibraryTests.keep(mac, "9601", "编的第 9601 条。")
        let there = try await mac.withKnowledge { try $0.database.rows("SELECT id, folder FROM items")[0] }
        let folder = await mac.root.appending(path: there[1].text ?? "", directoryHint: .isDirectory), item = try #require(there[0].integer)
        try data.write(to: folder.appending(path: KnowledgeSplitFile.name))
        try await mac.withKnowledge { try $0.adopt(item, in: folder, at: clock.date) }
        #expect(try await Self.idea(mac, id) == .init(state: .written, at: marked.at, url: marked.url, due: "2026-12-01"))
    }

    // MARK: - 还来不来得及

    @Test("写着日子的，那天过完才算过了：排到未写的最后，不替用户改成已过时；没写日子的永远不会；用户改了日子照新的算") func late() async throws {
        let clock = TestClock(), library = try Self.library(clock)  // 11 月 10 日
        let soon = try await Self.idea(library, "9603", "新剪刀发布前先别买", due: "要赶在 11 月 12 日的发布会以前")
        clock.advance(days: 1)
        let always = try await Self.idea(library, "9601", "窗台上种菜的第一个月")
        let written = try await Self.idea(library, "9602", "剪刀旧了怎么磨", due: "要赶在 11 月 12 日以前")
        try await Self.mark(library, written, .written)
        clock.advance(days: 1)
        #expect(try await Self.idea(library, soon) == .init(state: .unwritten, due: "2026-11-12"), "到那天为止还来得及")
        clock.advance(days: 1)
        let fresh = try await Self.idea(library, "9604", "阳台朝北能种什么", due: "要赶在下一季以前")
        #expect(try await Self.idea(library, soon) == .init(state: .unwritten, due: "2026-11-12", late: true))
        #expect(try await Self.idea(library, written)?.late == nil, "写过了的不说过没过")
        #expect(try await Self.ids(library, .unwritten) == [fresh, always, soon])
        #expect(try await Self.ids(library, .passed).isEmpty)
        clock.advance(days: 700)
        for id in [always, fresh] { #expect(try await Self.idea(library, id) == .init(state: .unwritten)) }
        #expect(try await Self.ids(library, .unwritten) == [fresh, always, soon])

        // 用户自己改的日子，没写年份的照改的那天算
        let edit = Knowledge.Change(op: .edit, id: soon, field: "时效", text: "赶在 11 月 20 日之前")
        let now = clock.date
        _ = try await library.withKnowledge { try $0.change(edit, at: now).reply }
        #expect(try await Self.idea(library, soon) == .init(state: .unwritten, due: "2028-11-20"))
    }

    /// 写在 2026-12-10 的几句 → 认成哪天；认不准的是空的
    static let told: [(String, String?)] = [
        ("要赶在 2026-12-20 的发布会以前", "2026-12-20"), ("要赶在 2026 年 12 月 20 日以前", "2026-12-20"), ("要赶在12月20号以前", "2026-12-20"),
        ("要赶在１２月２０日以前", "2026-12-20"), ("12 月 20 日前写完", "2026-12-20"), ("要赶在 2026/12/20 或者 2026.12.28 以前", "2026-12-28"),
        // 没写年份：离写下那天最近的一次
        ("要赶在 1 月 5 日以前", "2027-01-05"), ("要赶在 11 月 30 日以前", "2026-11-30"), ("要赶在明年 3 月 1 日以前", "2027-03-01"),
        // 几个日子取最晚
        ("要赶在 12 月 20 日至 25 日的活动以前", "2026-12-25"), ("要赶在 12 月 20 日到 1 月 3 日的活动结束以前", "2027-01-03"),
        // 只写到月份的往后靠
        ("要赶在 12 月上旬以前", "2026-12-10"), ("要赶在 12 月中旬以前", "2026-12-20"), ("要赶在 12 月底以前", "2026-12-31"), ("要赶在 2 月以前", "2027-02-28"),
        ("要赶在 2027 年 3 月以前", "2027-03-31"), ("要赶在 2027-03 以前", "2027-03-31"), ("要赶在年底以前", "2026-12-31"), ("要赶在明年年底以前", "2027-12-31"),
        ("要赶在 2027 年底以前", "2027-12-31"), ("要赶在本月底以前", "2026-12-31"), ("要赶在下个月底以前", "2027-01-31"),
        ("一直能写", nil), ("一直能写，8 月以前发最合适", nil), ("要赶在新品发布以前", nil), ("要赶在春节以前", nil), ("要赶在下周三以前", nil), ("要赶在 2027 年以前", nil),
        ("12 月 20 日发布的新品", nil), ("每年 12 月 20 日以前都能写一回", nil), ("要赶在每个月底以前", nil), ("要赶在每年 年底以前", nil), ("要赶在十二月底以前", nil),
        ("要赶在第 3 版以前", nil), ("要赶在 1200 人报满以前", nil), ("3 个月以前的事", nil), ("要赶在 13 月 40 日以前", nil),
    ]

    @Test("时效里写着的日子：几种写法都认得；认不准的不认，免得还能写的被说成过时") func days() {
        for (text, day) in Self.told {
            let found = DueDay.read(.init(name: "时效", text: text), written: "2026-12-10")
            #expect(found == day, "「\(text)」认成了 \(found ?? "没有")")
            #expect(day == nil || DueDay.hints.contains(where: text.contains), "「\(text)」在库里头一遍挑就漏了")
        }
        #expect(DueDay.read(.init(name: "截止日期", text: "2026-12-20"), written: "2026-12-10") == "2026-12-20", "栏名就叫截止的，光写日子也算")
        #expect(DueDay.read(.init(name: "摘要", text: "要赶在 12 月 20 日以前"), written: "2026-12-10") == nil)
    }

    // MARK: - 别处

    @Test("主题页的相关资源只列还能写的；其他 AI 读到写没写过、发在哪；接口认得状态，写错的说清楚") func elsewhere() async throws {
        let clock = TestClock(), agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let library = agent.agent.library
        let topic = try await KnowledgeFindFixtures.build(library, [TopicUsesTests.opening])[0]
        let kept = try await Self.idea(library, "9601", "窗台上种菜的第一个月"), done = try await Self.idea(library, "9602", "剪刀旧了怎么磨")
        let gone = try await Self.idea(library, "9603", "新剪刀发布前先别买", due: "要赶在 11 月 12 日以前"), old = try await Self.idea(library, "9604", "去年的旧花盆")
        func candidates() async throws -> Set<String> {
            try await library.withKnowledge { Set(try $0.useful(on: $0.topic(topic)).map(\.entry)) }
        }
        #expect(try await candidates() == [kept, done, gone, old])
        func post(_ fields: [String: JSONValue]) async throws -> Int {
            try await agent.post(KnowledgeAPI.change, .object(fields.merging(["op": .string("status")]) { $1 }), origin: nil).status
        }
        #expect(try await post(["id": .string(done), "state": .string("written"), "url": .string("https://example.com/scissors")]) == 200)
        #expect(try await post(["id": .string(old), "state": .string("passed")]) == 200)
        #expect(try await post(["id": .string(old), "state": .string("later")]) == 400)
        #expect(try await post(["id": .string(topic), "state": .string("passed")]) == 400)
        clock.advance(days: 5)
        #expect(try await candidates() == [kept])

        let path = KnowledgeAPI.entries + "?direction=\(Self.direction)&state="
        let listed: Knowledge.Entries = try TestAgent.decoded(try await agent.get(path + "written"))
        #expect(listed.total == 1 && listed.rows.first?.first.idea?.url == "https://example.com/scissors")
        #expect(try await agent.get(path + "later").status == 400)

        let search = SemanticSearch(library: library, setup: agent.agent.semantic, hold: .zero)
        let tools = ReaderTools(library: library, search: search, finder: agent.agent.knowledgeFinder)
        func read(_ id: String) async -> String { await tools.run(.read, .object(["id": .string(id)])).text }
        #expect(await read(done).contains("状态：已写（用户标记于 2026-11-10），发布在 https://example.com/scissors"))
        #expect(await read(old).contains("状态：已过时（用户标记于 2026-11-10）"))
        #expect(await read(gone).contains("状态：未写，写着最晚到 2026-11-12，那天已经过了，可能已过时"))
        #expect(await read(kept).contains("状态：未写\n"))
    }
}
