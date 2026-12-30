import Foundation
import Testing
@testable import Agent

// 旧的一条变了，靠着它才成立的当场一起改（知识库第 20 张）。用假的模型：哪条靠着哪条写在 Tied 里。内容全是编的。
@Suite struct StudyFollowTests {
    typealias Fact = StudyModel.Fact
    typealias Tied = StudyModel.Tied

    static let home = Fact(says: "我们家住在河边小区", on: ["我们家"], section: "住处", label: "住处", short: "河边小区")
    static let walk = Fact(says: "小满上学走路 8 分钟", on: ["我们家", "小满"], section: "上学", label: "上学路上", short: "走路 8 分钟")
    static let pick = Fact(says: "放学由隔壁的王奶奶顺路接", on: ["小满"], section: "上学", label: "谁来接")
    static let birth = Fact(says: "小满是三月生的", on: ["小满"], section: "生日")
    static let net = Fact(says: "河边小区的宽带是 500 兆", on: ["家里的网"], section: "宽带")
    static let moved = Fact(says: "我们家上周搬到城南了，旧房子退了租", text: "我们家住在城南", on: ["我们家"], short: "城南", old: home.says, how: .changed)
    static let bus = Fact(says: "小满现在坐两站公交上学", old: "小满上学坐两站公交")

    /// 住处变了，上学路上、宽带、「我们家」那句是什么跟着变；上学路上变了，谁来接就说不准了
    static let ties = [
        Tied(to: home.says, old: walk.says, how: .changed, text: "小满上学坐两站公交", short: "坐两站公交", why: "搬家以后离学校远了。"),
        Tied(to: home.says, old: net.says, why: "旧房子退了租"),
        Tied(to: home.says, old: "我们家", head: "一家三口"),
        Tied(to: walk.says, old: pick.says, how: .unsure, why: "不再走那条路"),
    ]
    static let pages = [StudyModel.Page(name: "我们家", what: "住在河边小区的一家三口", under: "家"), .init(name: "小满", what: "我们家的孩子", under: "家"),
                        .init(name: "家里的网", what: "路由器和宽带", under: "家")]

    static func start(_ ties: [Tied] = ties, _ facts: [Fact] = [home, walk, pick, birth, net, moved, bus],
                      _ turn: @escaping @Sendable (StudyModel.Kind, Int) async -> StudyModel.Turn = { _, _ in .usual }) async throws -> StudyTests.Run {
        try await StudyTests.start(StudyModel(facts, pages: pages, ties: ties, turn))
    }

    static func state(_ run: StudyTests.Run, _ text: String) throws -> String? {
        try run.agent.rows("SELECT state FROM kb_claims WHERE text = '\(text)' AND gone_at IS NULL").first?[0].text
    }

    static func states(_ run: StudyTests.Run, _ facts: [Fact]) throws -> [String?] { try facts.map { try state(run, $0.says) } }

    @Test("搬了家：同一页的上学路上、别的页的旧宽带、再往下一层的谁来接，都跟着变；生日不动；记着是跟着改的、为什么；撤掉一起回来")
    func movesHouse() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await StudyTests.keep(run, "101", [Self.home, Self.walk, Self.pick, Self.birth, Self.net].map(\.says))
        try await StudyTests.step(run, "102", [Self.moved]) {
            let asked = run.model.asked(.follow), first = try #require(asked.first)
            #expect(asked.count == 2, "\(run.model.asked)")
            #expect(first.contains("\n  现在：改成，c") && first.contains(" 我们家住在城南（") && first.contains(" 我们家：住在河边小区的一家三口"), "\(first.suffix(900))")
            #expect(first.components(separatedBy: "\n# 其他说法").last?.contains(Self.home.says) == false, "变了的那条不再列")

            let page = try #require(try await StudyTests.page(run, "小满"))
            #expect(Set(page.claims.map(\.text)) == ["小满上学坐两站公交", Self.pick.says, Self.birth.says], "\(page.claims.map(\.text))")
            let went = try #require(page.claims.first { $0.text == "小满上学坐两站公交" })
            #expect(went.supports.map { $0.quotes.map(\.text) } == [[Self.moved.says], [Self.walk.says]], "它靠着的那句在头一个")
            #expect(went.supports.allSatisfy { $0.relation == .adds } && went.mark == .single, "两份都没直接这么说")
            #expect(went.why == "由 AI 推断，原文没有直接说：搬家以后离学校远了", "\(went.why)")
            let places = try run.agent.rows("SELECT label, short FROM kb_places WHERE claim = '\(went.id)'")
            #expect(places == Array(repeating: [.text("上学路上"), .text("坐两站公交")], count: 2), "两页上都换了")
            #expect(try Self.states(run, [Self.walk, Self.net, Self.pick, Self.birth]) == ["changed", "ended", "unsure", "current"])
            #expect(try run.agent.rows("SELECT what FROM kb_nodes WHERE name = '我们家'") == [[.text("一家三口")]])

            let told = try #require(try await StudyTests.recent(run).first).did
            #expect(told.first?.topic.name == "我们家", "这一份直接改了的在前")
            #expect(Set(told.map { $0.topic.name + "：" + $0.text }) == [
                "我们家：改了「住处」：城南", "我们家：跟着改了「上学路上」：坐两站公交（搬家以后离学校远了）", "我们家：跟着改了简介",
                "小满：跟着改了「上学路上」：坐两站公交（搬家以后离学校远了）", "小满：跟着标为说不准：「\(Self.pick.says)」（不再走那条路）",
                "家里的网：跟着划掉「\(Self.net.says)」（旧房子退了租）",
            ], "\(told.map(\.text))")
        }
        #expect(try Self.states(run, [Self.walk, Self.net, Self.pick]) == ["current", "current", "current"])
    }

    @Test("推出来的那一句，后来有人直接这么说了：理由换成是谁说的，还是一处来源") func saidLater() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await StudyTests.keep(run, "101", [Self.home, Self.walk].map(\.says))
        try await StudyTests.keep(run, "102", [Self.moved.says])
        try await StudyTests.keep(run, "103", [Self.bus.says], by: SettlerTests.mu)
        let claim = try #require(try await StudyTests.page(run, "小满")?.claims.first)
        #expect(claim.text == "小满上学坐两站公交" && claim.supports.count == 3 && claim.mark == .single && claim.why == "仅阿木一处来源", "\(claim)")
    }

    @Test("几条互相靠着的：改过的不再改，最多查三层就停") func circles() async throws {
        let ring = (0...4).map { Fact(says: "第\($0)级台阶高 \($0 + 10) 厘米", on: ["楼梯"], section: "台阶") }
        // 一级靠着上一级，头一级又靠着后面的
        let ties = (1...4).map { Tied(to: ring[$0 - 1].says, old: ring[$0].says, how: .changed, text: "第\($0)级台阶要重量", why: "上一级变了") }
            + [Tied(to: ring[1].says, old: "第0级台阶高 20 厘米", why: "又绕回来")]
        let first = Fact(says: "楼梯的第0级台阶重砌了，高 20 厘米", text: "第0级台阶高 20 厘米", on: ["楼梯"], old: ring[0].says, how: .changed)
        let run = try await Self.start(ties, ring + [first])
        defer { run.agent.stop() }
        try await StudyTests.keep(run, "101", ring.map(\.says))
        try await StudyTests.keep(run, "102", [first.says])
        #expect(run.model.asked(.follow).count == 3, "\(run.model.asked)")
        #expect(try Self.states(run, ring) == ["changed", "changed", "changed", "changed", "current"], "第四层不查了")
        #expect(try Self.state(run, "第0级台阶高 20 厘米") == "current", "这一份直接说的，不会被绕回来改掉")
        #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
    }

    @Test("一页一百五十条：一次问得下，一条不漏") func longPage() async throws {
        let many = (1...150).map { Fact(says: "\($0) 号豆子磨到第 \($0) 格", section: "粗细") }
        let run = try await StudyTests.start(StudyModel(StudyTests.facts, pages: StudyTests.pages), on: false)
        defer { run.agent.stop() }
        try await StudyTests.write(run.library, "9701", [StudyTests.warm] + many)
        run.clock.advance(seconds: 5)
        try await StudyTests.turn(run, true)
        try await StudyTests.keep(run, "101", [StudyTests.hotter.says], by: SettlerTests.mu)
        #expect(run.model.asked(.follow).count == 1, "\(run.model.asked)")
        let asked = try #require(run.model.asked(.follow).first)
        #expect(many.allSatisfy { asked.contains(" " + $0.says + "（") }, "\(many.filter { !asked.contains(" " + $0.says + "（") }.count) 条没给它看")
    }

    @Test("跟着改的那一问答不成：这一份直接说的照写，记一笔") func garbled() async throws {
        let run = try await Self.start { kind, _ in kind == .follow ? .says("说不上来") : .usual }
        defer { run.agent.stop() }
        try await StudyTests.keep(run, "101", [Self.home, Self.walk].map(\.says))
        try await StudyTests.keep(run, "102", [Self.moved.says])
        #expect(run.model.asked(.follow).count == 2, "\(run.model.asked)")
        #expect(try Self.states(run, [Self.home, Self.walk]) == ["changed", "current"])
        #expect(try StudyTests.report(run).dropped == ["靠着变了的几条才成立的，这一回没有查成"])
    }

    @Test("用户自己定过的那条不列给它，也不动；用户写的简介不换") func usersOwn() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await StudyTests.keep(run, "101", [Self.home, Self.walk, Self.birth].map(\.says))
        let page = try #require(try await StudyTests.page(run, "我们家")), walk = try #require(page.claims.first { $0.text == Self.walk.says })
        for change in [Knowledge.Change(op: .edit, id: walk.id, field: "text", text: "小满上学走路十分钟"), .init(op: .edit, id: page.id, field: "line", text: "我们仨")] {
            _ = try await run.library.withKnowledge { try $0.change(change, at: TestAgent.now).reply }
        }
        try await StudyTests.keep(run, "102", [Self.moved.says])
        #expect(run.model.asked(.follow).allSatisfy { !$0.contains("上学走路") }, "\(run.model.asked)")
        #expect(try await StudyTests.page(run, "小满")?.claims.map(\.text).contains("小满上学走路十分钟") == true)
        #expect(try run.agent.rows("SELECT what FROM kb_nodes WHERE name = '我们家'") == [[.text("住在河边小区的一家三口")]])
    }
}
