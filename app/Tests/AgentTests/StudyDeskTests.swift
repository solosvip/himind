import Foundation
import Shared
import Testing
@testable import Agent

// 自己读收藏：看得见读了几条、花了多少，关得掉；一次进来太多先停住；以前收的点了才补（知识库第 39 张）。内容全是编的。
@Suite struct StudyDeskTests {
    typealias Model = StudyModel
    typealias S = StudyTests

    /// 没什么要记的一句：读了不写进树，问一回就完
    static let plain = "今天天气不错"

    /// 一口气存这么多条，不等它读
    static func save(_ run: S.Run, _ ids: ClosedRange<Int>, _ says: String = plain) async throws {
        for id in ids {
            let tweet = FakeTweets.tweet(String(id), handle: "lin", name: "小林", text: says)
            _ = try await run.library.collect(try FakeTweets.capture(FakeTweets.collect(root: String(id), [tweet])))
        }
    }

    static func older(_ run: S.Run, _ query: String = "") async throws -> Knowledge.StudyOlder {
        let reply = try await run.agent.get(KnowledgeAPI.studyOlder + query)
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(Knowledge.StudyOlder.self, from: reply.data)
    }

    /// 关了同一个资料库再开
    static func reopen(_ run: S.Run, _ model: Model) async throws -> S.Run {
        await run.settler.stop()
        run.agent.stop(keepLibrary: true)
        let agent = try await TestAgent.start(library: run.agent.library, clock: run.clock, localAskers: { id, _ in id == "fake0" ? model : nil })
        return .init(agent: agent, model: model, clock: run.clock)
    }

    static func reads(_ run: S.Run) -> Int { run.model.asked(.read).count }

    @Test("一次存进来两百条：一条都不问，等用户点头；点「不用」算作以前收的，往后存的照读。三十一条点了「开始」才读，三十条直接读") func flood() async throws {
        let run = try await S.start(Model([]), calm: Library.studyCalm)
        defer { run.agent.stop() }
        try await Self.save(run, 1000...1199)
        await S.settle(run)
        #expect(Self.reads(run) == 0, "刚存进来的先歇一会儿，不然头几条在后面的到齐以前就读掉了")
        run.clock.advance(seconds: Library.studyCalm + 1)
        await S.settle(run)
        var state = try await S.state(run)
        #expect(Self.reads(run) == 0 && state.held == 200 && state.waiting == 0 && state.older == 0, "\(state)")

        state = try await S.act(run, .init(action: .skip))
        #expect(state.on && state.held == 0 && state.older == 200, "\(state)")
        run.clock.advance(seconds: 5)
        try await Self.save(run, 1200...1200)
        #expect(try await S.state(run).waiting == 1)
        run.clock.advance(seconds: Library.studyCalm + 1)
        await S.settle(run)
        state = try await S.state(run)
        #expect(Self.reads(run) == 1 && state.today == 1 && state.waiting == 0 && state.older == 200, "\(state)")

        try await Self.save(run, 1201...1231)
        run.clock.advance(seconds: Library.studyCalm + 1)
        await S.settle(run)
        #expect(Self.reads(run) == 1)
        #expect(try await S.state(run).held == 31)
        try await S.act(run, .init(action: .start))
        await S.settle(run)
        #expect(Self.reads(run) == 32)

        run.clock.advance(seconds: 5)
        try await Self.save(run, 1232...1261)
        run.clock.advance(seconds: Library.studyCalm + 1)
        await S.settle(run)
        state = try await S.state(run)
        #expect(Self.reads(run) == 62 && state.today == 62 && state.month.items == 62 && state.held == 0, "\(state)")
    }

    @Test("以前收的：没点一条不读；每个来源、分类各几条，子分类的算在上一层；挑了来源的只读那几条，读到一半关掉再开，接着读剩下的，不重读")
    func fills() async throws {
        let run = try await S.start(Model([]), on: false)
        defer { run.agent.stop() }
        try await Self.save(run, 101...103)
        _ = try await LocalFilesTests.added(run.agent, "笔记.md", Data("\(Self.plain)。".utf8))
        try run.agent.sql("""
            INSERT INTO categories (id, name, position, created_at, parent_id) VALUES (901, '做饭', 90, '2026-11-01T00:00:00Z', NULL),
              (902, '咖啡', 91, '2026-11-01T00:00:00Z', 901)
            """)
        try run.agent.sql("""
            INSERT INTO item_categories (category_id, item_id, added_at)
              SELECT CASE source_id WHEN '101' THEN 901 ELSE 902 END, id, '2026-11-10T01:00:00Z' FROM items WHERE source = 'x' AND source_id != '103';
            """)
        #expect(try await S.state(run).older == 4, "没开的时候也看得到有多少")
        run.clock.advance(seconds: 700)
        try await S.turn(run, true)
        await S.settle(run)
        #expect(Self.reads(run) == 0)
        let all = try await Self.older(run)
        #expect(all.count == 4 && all.sources == [.init(id: "x", count: 3), .init(id: "file", count: 1)], "\(all)")
        #expect(all.categories.filter { $0.id > 900 } == [.init(id: 901, count: 2), .init(id: 902, count: 1)], "\(all.categories)")
        #expect(try await Self.older(run, "?sources=x&categories=901").count == 2)
        #expect(try await Self.older(run, "?sources=file&categories=901").count == 0)

        run.model.now { _, nth in nth == 2 ? .hangs : .usual }
        try await S.act(run, .init(action: .fill, sources: ["x"]))
        try await ExtractTests.until("读到第二条") { Self.reads(run) == 2 }
        let half = try await S.state(run)
        #expect(half.filling == 2 && half.waiting == 2 && half.today == 1 && half.older == 1, "\(half)")
        #expect(all.picked == nil)
        #expect(try await Self.older(run).picked == .init(sources: ["x"], categories: []), "下回打开照上回挑的")

        let again = try await Self.reopen(run, Model([]))
        defer { again.agent.stop() }
        await S.settle(again)
        #expect(Self.reads(again) == 2, "第一条读过了，不重读")
        let done = try await S.state(again)
        #expect(done.filling == 0 && done.today == 3 && done.older == 1, "\(done)")
        #expect(try S.outcomes(again).count == 3, "那个文件没挑，不读")
    }

    @Test("读到一半点停下：剩下的留着，下次点只剩没读过的；关了开关也一样。没开的时候补不了，说清楚去哪开") func stops() async throws {
        let model = Model([]) { _, nth in nth == 2 ? .hangs : .usual }, run = try await S.start(model, on: false)
        defer { run.agent.stop() }
        try await Self.save(run, 101...104)
        for act in [Knowledge.StudyAct(action: .fill), .init(action: .read, keys: ["x/101"])] {
            let asked = try JSONDecoder().decode(JSONValue.self, from: WindowAPI.encoder.encode(act))
            let refused = try await run.agent.post(KnowledgeAPI.study, asked, origin: nil)
            #expect(refused.status == 409 && refused.body["error"].string?.contains("设置") == true, "\(refused.body)")
        }
        run.clock.advance(seconds: 5)
        try await S.turn(run, true)
        try await S.act(run, .init(action: .fill))
        try await ExtractTests.until("读到第二条") { Self.reads(run) == 2 }
        let state = try await S.act(run, .init(action: .off))
        #expect(!state.on && state.filling == 0 && state.waiting == 0 && state.older == 3, "\(state)")
        await S.settle(run)
        #expect(try S.outcomes(run) == ["nothing"], "手上那一条不算数")

        try await S.turn(run, true)
        await S.settle(run)
        #expect(Self.reads(run) == 2, "再开也不自己接着补")
        try await S.act(run, .init(action: .fill))
        #expect(try await S.act(run, .init(action: .stop)).older <= 3)
        await S.settle(run)
        try await S.act(run, .init(action: .fill))
        await S.settle(run)
        #expect(try S.outcomes(run).count == 4)
        #expect(try await S.state(run).older == 0)
    }

    @Test("花了多少：接口报的真花的钱和订阅折合的分开写；一条大约多少照读过的算；这一周的额度过了日子就不写") func money() async throws {
        let week = AIClient.Reply.Plan.Week(used: 0.12, resets: TestAgent.now.addingTimeInterval(3 * 86_400))
        let model = Model([], cost: 2_000, plan: .init(worth: 150_000, week: week)), run = try await S.start(model)
        defer { run.agent.stop() }
        var state = try await S.state(run)
        #expect(state.month == .init(items: 0) && state.each == nil && state.week == nil, "一条都没读过，写不出来就不写：\(state)")
        try await Self.save(run, 101...102)
        await S.settle(run)
        state = try await S.state(run)
        #expect(state.month == .init(items: 2, money: .init(paid: 0.004, worth: 0.3)) && state.each == .init(paid: 0.002, worth: 0.15), "\(state)")
        #expect(state.week == .init(used: 0.12, resets: week.resets), "\(state)")
        #expect(try S.report(run).worth == 150_000)

        // 拆条目花的不算在这一行里
        try await run.library.knowledgeSpent(.init(asks: 1, sent: 1, got: 1, cost: 9_000_000), .split, model: "甲")
        run.clock.advance(days: 4)
        state = try await S.state(run)
        #expect(state.today == 0 && state.month.items == 2 && state.month.money?.paid == 0.004 && state.week == nil, "\(state)")
        run.clock.advance(days: 30)
        state = try await S.state(run)
        #expect(state.month == .init(items: 0) && state.each != nil, "\(state)")
    }

    @Test("存到知识库的小窗：开着的时候说其中几条没读过，点了就读；读过的、没开的时候不说") func picks() async throws {
        let run = try await S.start(Model([]), on: false)
        defer { run.agent.stop() }
        try await Self.save(run, 101...102)
        func unread() async throws -> JSONValue {
            let keys = JSONValue.object(["keys": .array([.string("x/101"), .string("x/102")])])
            return try await run.agent.post(KnowledgeAPI.extractPlan, keys, origin: nil).body["unread"]
        }
        #expect(try await unread() == .null)
        run.clock.advance(seconds: 5)
        try await S.turn(run, true)
        #expect(try await unread() == .int(2))
        let state = try await S.act(run, .init(action: .read, keys: ["x/102"]))
        #expect(state.older == 1, "\(state)")
        await S.settle(run)
        #expect(Self.reads(run) == 1)
        #expect(try await unread() == .int(1))
        try await S.act(run, .init(action: .read, keys: ["x/101", "x/102"]))
        await S.settle(run)
        #expect(Self.reads(run) == 2, "读过的不再读一遍")
        #expect(try await unread() == .null)
    }

    @Test("试了几回都没读成的：写着有几条，不算在排着的里；点了重试再来") func fails() async throws {
        let model = Model([]) { _, _ in .says("好的，我来看看。") }, run = try await S.start(model)
        defer { run.agent.stop() }
        try await Self.save(run, 101...101)
        await S.settle(run)
        var state = try await S.state(run)
        #expect(state.waiting == 1 && state.failed == 0, "过一个钟头自己再来：\(state)")
        for hours in [1.1, 25] {
            run.clock.advance(hours: hours)
            await S.settle(run)
        }
        state = try await S.state(run)
        #expect(state.waiting == 0 && state.failed == 1 && state.today == 0, "\(state)")
        model.now { _, _ in .usual }
        try await S.act(run, .init(action: .retry))
        await S.settle(run)
        state = try await S.state(run)
        #expect(state.failed == 0 && state.today == 1 && state.stopped == nil, "\(state)")
    }
}
