import Foundation
import Shared
import Testing
@testable import Agent

// 一页最上面的「结论」「常见误解」、每节收着时的一句（知识库第 35 张）：什么时候写、给它看什么、交回来的怎么核对。用假的模型，内容全是编的。
@Suite struct TopTests {
    typealias Fact = StudyModel.Fact
    typealias S = StudyTests
    typealias Rows = KnowledgeRowsTests

    static func facts(_ names: [String], in section: String) -> [Fact] {
        names.map { Fact(says: "\($0)这一步照试过的来就行", section: section, label: $0, short: "照试过的来就行") }
    }

    /// 正好够写的八句；往后再来的几句
    static let eight = [S.warm] + facts(["浅烘", "中烘", "深烘"], in: "豆子") + facts(["闷蒸", "搅拌", "布粉", "注水"], in: "手法")
    static let more = facts(["养豆", "磨豆", "存豆", "挑豆"], in: "豆子")
    static let none = "J0\n没有\n\nF1：讲的是水温\nF2：讲的是豆子\nF3：讲的是手法"

    static func start() async throws -> S.Run { try await Rows.start(eight + more + [S.hotter], Array(eight.dropLast())) }

    static func verdict(_ page: Knowledge.Topic) -> Knowledge.Paragraph? {
        page.paragraphs.first { one in page.facets.contains { $0.id == one.facet && $0.name == KnowledgePage.verdict } }
    }

    // MARK: - 什么时候写

    @Test("够八条才写「结论」和每节一句，引过的那一行照样摆着；当天再来的不重写，隔一天、有新的才重写；用户删了「结论」的不写回来") func enough() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        #expect(run.model.asked(.top).isEmpty, "七条，还不够")
        try await Rows.keep(run, "102", [Self.eight[7]])
        let page = try await Rows.page(run), warm = try #require(page.claims.first { $0.label == "水温" }), verdict = try #require(Self.verdict(page))
        #expect(run.model.asked(.top).count == 1 && page.trouble == nil)
        #expect(page.facets.map(\.name) == ["结论", "水温", "豆子", "手法"] && page.facets.dropFirst().map(\.line) == ["讲的是水温", "讲的是豆子", "讲的是手法"])
        #expect(verdict.text.contains("| 平常冲 | 照这一条做[^\(warm.id)] | 要自己试一杯 |") && page.paragraphs.count == 1, "\(page.paragraphs)")
        #expect(page.claims.count == 8 && page.claims.allSatisfy { $0.row == true && $0.unused == nil }, "\(page.claims)")

        try await Rows.keep(run, "103", [Self.more[0]])
        #expect(run.model.asked(.top).count == 1, "同一天的，页上已经有那一行了，不用重写")
        run.clock.advance(hours: 25)
        await S.settle(run)
        #expect(run.model.asked(.top).count == 2 && run.model.asked(.top)[1].contains("# J0 结论［可以改］\n现在写的：\n| 情况 |"))
        run.clock.advance(hours: 25)
        await S.settle(run)
        #expect(run.model.asked(.top).count == 2, "没有新的，不重写")

        try await Rows.change(run, .init(op: .remove, id: verdict.id))
        run.clock.advance(hours: 1)
        try await Rows.keep(run, "104", [Self.more[1]])
        run.clock.advance(hours: 25)
        await S.settle(run)
        // 删掉它也算这一页动过，隔天照样问一回别的几样；问几回不管，只管不再要「结论」（说明书的例子里也有，前面带着 >）
        let later = run.model.asked(.top).dropFirst(2)
        #expect(!later.isEmpty && later.allSatisfy { !$0.contains("\n# J0") }, "\(later.last ?? "没再问")")
        #expect(try await Self.verdict(Rows.page(run)) == nil)
        #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
    }

    @Test("页上有一句被指出说错了：只有两条也写，给它看那一句说错了；隔天又来一条，再写一回。只是后来变了的、别的页，照旧等够八条") func wrong() async throws {
        let heard = Fact(says: "听人说滤纸不用先冲", section: "滤纸", label: "冲滤纸", short: "不用先冲")
        let right = Fact(says: "滤纸不冲喝得出纸味，那句不对", section: "滤纸", label: "纸味", short: "不冲喝得出", old: heard.says, how: .wrong)
        let run = try await Rows.start([heard, right, S.warm, S.hotter] + Self.more, [S.warm])
        defer { run.agent.stop() }
        try await Rows.keep(run, "102", [S.hotter])
        try await Rows.keep(run, "103", [heard])
        #expect(run.model.asked(.top).isEmpty, "改了一句、听来一句，都还不算说错")
        try await Rows.keep(run, "104", [right])
        let page = try await Rows.page(run), asked = run.model.asked(.top)
        #expect(asked.count == 1 && page.claims.count == 2 && page.past?.contains { $0.state == .wrong && $0.text == heard.says } == true, "\(page.past ?? [])")
        #expect(asked.first?.components(separatedBy: "<材料>\n").last?.contains(heard.says) == true, "\(asked.first ?? "没问")")
        #expect(page.facets.contains { $0.line?.isEmpty == false } && page.trouble == nil)

        try await Rows.keep(run, "105", [Self.more[0]])
        #expect(run.model.asked(.top).count == 1, "同一天的不重写")
        run.clock.advance(hours: 25)
        await S.settle(run)
        #expect(run.model.asked(.top).count == 2)
        run.clock.advance(hours: 25)
        await S.settle(run)
        #expect(run.model.asked(.top).count == 2, "没有新的，不重写")
    }

    @Test("「结论」引的那句换掉了，马上重写；没写成的，原来的字还在、标着等重写、写明没成，过一个钟头自己再来；一路撤到头，什么都不剩") func again() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        try await Rows.keep(run, "102", [Self.eight[7]])
        run.model.now { kind, _ in kind == .top ? .says("看不懂") : .usual }
        try await Rows.keep(run, "103", [S.hotter])
        var page = try await Rows.page(run), told = try #require(Self.verdict(page))
        #expect(told.stale == true && told.text.contains("照这一条做") && page.trouble == "「结论」未通过核对，稍后自动重试", "\(told) \(page.trouble ?? "")")
        let asked = run.model.asked(.top).count
        #expect(asked == 4, "退回去重交两回：\(asked - 1)")

        run.model.now { _, _ in .usual }
        await S.settle(run)
        page = try await Rows.page(run)
        told = try #require(Self.verdict(page))
        let now = try #require(page.claims.first { $0.label == "水温" })
        #expect(now.text == S.hotter.text && told.stale == nil && told.text.contains("照这一条做[^\(now.id)]") && page.trouble == nil, "\(told)")
        #expect(run.model.asked(.top).count == asked + 1)
        #expect(run.model.asked(.top).last?.contains("# J0 结论［要写］") == true && run.model.asked(.top).last?.contains("照这一条做[^删]") == true)

        for _ in 0..<12 where try await S.recent(run).contains(where: \.canUndo) { try await S.undo(run) }
        #expect(try S.names(run).isEmpty && run.agent.rows("SELECT COUNT(*) FROM kb_tops") == [[.integer(0)]])
        #expect(run.model.asked(.top).count == asked + 1, "撤了的不再写")
        #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
    }

    @Test("答了没什么可选的：不硬开一节，每节一句照写；涨到一倍半再问一回") func noVerdict() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        run.model.now { kind, _ in kind == .top ? .says(Self.none) : .usual }
        try await Rows.keep(run, "102", [Self.eight[7]])
        let page = try await Rows.page(run)
        #expect(page.facets.map(\.name) == ["水温", "豆子", "手法"] && page.facets.first?.line == "讲的是水温" && page.trouble == nil)
        #expect(try run.agent.rows("SELECT verdict, claims FROM kb_tops") == [[.integer(0), .integer(8)]])
        for (index, one) in Self.more.enumerated() {
            run.clock.advance(hours: 25)
            try await Rows.keep(run, "10\(index + 3)", [one])
            #expect(run.model.asked(.top).count == (index == 3 ? 2 : 1), "\(9 + index) 条")
        }
    }

    // MARK: - 给它看什么

    @Test("材料：一节一节、一行一条，条件、哪天起、说不准、谁说的都写着；凭什么只是重复谁说的不写；划掉的写成换成了哪一行；现在的「结论」里拿掉了的写成删")
    func material() {
        var page = TopQuestion.Page(id: "n1", name: "手冲发酸", place: "咖啡 › 冲煮", what: "喝起来发酸怎么调", voices: 2)
        page.facets = [
            .init(id: "f1", name: "水温", line: "92 度左右最稳", rows: [
                .init(id: "sA", label: "提高水温", short: "提到 92 度", text: "水温从 88 度提到 92 度，酸味会轻", holds: "浅烘", since: "2026-11", doubt: "只试过一包豆子",
                      mark: .confirmed, why: "小林、阿木都这么说", who: ["小林", "阿木"], day: "2026-11-02", stakes: ["卖水壶的"]),
            ]),
            .init(id: "f2", name: "粗细", rows: [.init(id: "sB", text: "滴得太快就磨细一格", mark: .disputed, why: "两边说法相反", who: ["小林"], needsName: true)]),
        ]
        page.struck = [.init(text: "88 度就够", isWrong: false, why: "试了还是酸", became: "sA"), .init(text: "是豆子不新鲜", isWrong: true, why: "换水温就好了")]
        page.gaps = [.init(id: "g1", text: "深烘要几度")]
        page.verdict = .init(id: "f0", state: .must, text: "| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 发酸 | 提到 92 度[^sA] | 靠[^sGone] |")
        let question = TopQuestion(page, today: "2026-12-30")
        #expect(question.material == """
            今天是 2026-12-30。

            主题：手冲发酸（咖啡 › 冲煮）
            是什么：喝起来发酸怎么调
            几处来源：2
            G1 深烘要几度

            # F1 水温
            现在的一句：92 度左右最稳
            S1［提高水温］水温从 88 度提到 92 度，酸味会轻（只在：浅烘；2026-11 起；说不准：只试过一包豆子）［已证实］小林、阿木，2026-11-02。利害关系：卖水壶的

            # F2 粗细
            S2［没有名字］滴得太快就磨细一格［有争议］小林。两边说法相反

            # 划掉的
            - 88 度就够（不再是这样：试了还是酸） → S1
            - 是豆子不新鲜（说错了：换水温就好了）

            # J0 结论［要写］
            现在写的：
            | 情况 | 选择 | 代价 |
            | --- | --- | --- |
            | 发酸 | 提到 92 度[^S1] | 靠[^删] |
            """, "\(question.material)")
        #expect(question.nameless == ["S2"] && question.section("M0") == nil && !question.evidence.contains("S1"))
    }

    // MARK: - 交回来的

    /// 说明书里那份例子的材料
    static var sample: TopQuestion.Page {
        var page = TopQuestion.Page(id: "n1", name: "手冲发酸", place: "咖啡 › 冲煮", what: "手冲咖啡喝起来发酸的原因和调法", voices: 2)
        page.facets = [
            .init(id: "f1", name: "水温", rows: [
                .init(id: "sA", label: "提高水温", short: "提到 92 度，酸味会轻", text: "水温从 88 度提到 92 度，酸味会轻", mark: .confirmed, who: ["小林", "阿木"], day: "2026-11-02"),
                .init(id: "sB", label: "上限", short: "别超过 96 度", text: "水温别超过 96 度，会发苦", mark: .single, who: ["阿木"], day: "2025-03-02"),
            ]),
            .init(id: "f2", name: "粗细", rows: [
                .init(id: "sC", text: "两分钟就滴完的，磨细一格", mark: .single, who: ["小林"], day: "2026-11-02", needsName: true),
            ]),
        ]
        page.struck = [.init(text: "发酸是豆子不新鲜", isWrong: true, why: "同一包豆子只换水温就不酸了", became: "sA")]
        (page.verdict, page.myths) = (.init(state: .must), .init())
        return page
    }

    /// 说明书里那份「好的一份」：材料几行、交回的那一份
    static var shown: (material: [String], answer: String) {
        let parts = SettleGuides.top.components(separatedBy: "\n交回：\n\n")
        let quoted = (parts.first ?? "").components(separatedBy: "\n").filter { $0.hasPrefix("> ") }.map { String($0.dropFirst(2)) }
        return (quoted, parts.last ?? "")
    }

    @Test("说明书里的例子：材料和程序真写出来的一样；那份好答案一处毛病没有，变成一步步，「结论」在「常见误解」上面，补上了的去掉") func sampleWorks() {
        var page = Self.sample
        #expect(TopQuestion(page, today: "2026-12-23").material.components(separatedBy: "\n").filter { !$0.isEmpty } == Self.shown.material)
        page.gaps = [.init(id: "g1", text: "滴得快怎么办")]
        let question = TopQuestion(page, today: "2026-12-23"), read = TopReader(.read(Self.shown.answer + "\n补上了：G1", names: question.names), for: question)
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        let made = TopSteps(read, for: question)
        #expect(made.steps.map(\.op) == [.facet, .write, .facet, .write, .brief, .brief, .label, .filled, .gap] && made.hasVerdict, "\(made.steps)")
        #expect(made.steps.filter { $0.op == .facet }.map(\.name) == ["常见误解", "结论"] && made.steps[3].text?.contains("磨细一格[^sC]") == true)
        #expect(made.steps[1].text == "- **发酸是豆子不新鲜**：同一包豆子，只把水温提到 92 度就不酸了[^sA]")
        #expect(made.steps[4...5].map(\.text) == ["92 度左右最稳，别过 96 度", "滴得太快就磨细一格"])
        #expect(made.steps[6].claim == "sC" && made.steps[6].name == "滴得太快" && made.steps[6].text == "两分钟就滴完的，磨细一格")
        #expect(made.steps[8].text == "豆子烘得浅的，92 度够不够" && made.steps[8].why == "两个人都没说用的是什么豆子")
    }

    @Test("没标出处的、少写一节的，退回去说清哪里不对，改对了照收；两回都不对的那一样不要，别的照收") func handedBack() async throws {
        let page = Self.sample, good = Self.shown.answer, question = TopQuestion(page, today: "2026-12-23")
        let bad = good.replacingOccurrences(of: "| 磨细一格[^S3] |", with: "| 磨细一格 |").replacingOccurrences(of: "F2：滴得太快就磨细一格\n", with: "")
        #expect(bad.count < good.count - 10)
        let asked = ScriptedAsk([bad, good]), result = try await Topper(ask: { text, _ in await asked.next(text) }).write(question)
        let again = await asked.questions
        #expect(again.count == 2 && again[1].hasSuffix("""
            哪里不对：
            - F2：没写这一节的一句
            - J0：「磨细一格」没标出处：凭哪几句定的，标在「选择」那一格

            照上面的说明改好，只交这几样：F2、J0。别的收下了，不要再交；别的话也不写。
            """), "\(again.last?.suffix(300) ?? "")")
        let shown = try #require(again[1].components(separatedBy: "\n<上一回>\n").last)
        #expect(shown.hasPrefix("F2：（没写）\nJ0\n| 情况 |") && !shown.contains("F1：") && !shown.contains("M0"), "只带不对的那几样：\(shown)")
        #expect(result.failed.isEmpty && result.steps == TopSteps(TopReader(.read(good, names: question.names), for: question), for: question).steps)

        // 只交那两样的，和整份交的一样；又把收下过的改了一遍的，照原来的
        let table = try #require(good.components(separatedBy: "\n\n").first { $0.hasPrefix("J0") })
        let few = ScriptedAsk([bad, "F1：收下过的换了个说法\nF2：滴得太快就磨细一格\n\n" + table])
        #expect(try await Topper(ask: { text, _ in await few.next(text) }).write(question).steps == result.steps)

        let stubborn = ScriptedAsk([bad]), left = try await Topper(ask: { text, _ in await stubborn.next(text) }).write(question)
        #expect(await stubborn.questions.count == 3)
        #expect(left.failed == ["结论"] && !left.hasVerdict && left.steps.map(\.op) == [.facet, .write, .brief, .label, .gap], "\(left)")
    }

    @Test("几处都这么写、只是没写全是谁：材料里写清几处，不写「单一来源」；交回来写「只有一处」的退回去，真只有一处的不管") func spots() {
        var page = Self.sample
        (page.facets[0].rows[1].spots, page.facets[0].rows[1].who, page.facets[0].rows[1].why) = (2, [], "几处都没写是谁说的")
        let question = TopQuestion(page, today: "2026-12-23")
        #expect(question.material.contains("\nS2［上限］水温别超过 96 度，会发苦［2 处这么写，没写全是谁，也许是同一个人］2025-03-02\n"), "\(question.material)")
        func trouble(_ row: String) -> String? {
            let answer = "J0\n| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n\(row)\n\nF1：别过 96 度\nF2：滴得快就磨细\n\n补 S3｜滴得太快｜两分钟就滴完的，磨细一格"
            let read = TopReader(.read(answer, names: question.names), for: question)
            #expect(read.must.isEmpty, "\(read.must)")
            return read.better["J0"]?.first { $0.contains("不止一处") }
        }
        #expect(trouble("| 水太烫 | 别过 96 度[^S2] | 只有一处这么写 |") == "S2 不止一处这么写，「只有一处」这句去掉")
        #expect(trouble("| 水太烫 | 别过 96 度[^S2] | 2 处这么写，没写是谁 |") == nil)
        #expect(trouble("| 滴得太快 | 磨细一格[^S3] | 只有一个人这么试过 |") == nil)
        #expect(trouble("| 滴得太快 | 磨细一格[^S2][^S3] | 只有一个人这么试过 |") == nil, "标的几句里有真只有一处的，说的可能是那一句")
    }

    @Test("补的小名字太长、短句里有这一行没有的数，不收；写了没让写的一节、材料里没有的号也不收") func refused() {
        let question = TopQuestion(Self.sample, today: "2026-12-23")
        func read(_ old: String, _ new: String) -> TopReader {
            let text = Self.shown.answer.replacingOccurrences(of: old, with: new)
            #expect(text != Self.shown.answer, "没换上：\(old)")
            return TopReader(.read(text, names: question.names), for: question)
        }
        let name = "补 S3｜滴得太快｜两分钟就滴完的，磨细一格"
        #expect(read(name, "补 S3｜两分钟就滴完了的那种情况｜磨细一格").must["S3"] == ["小名字太长：最多九个字"])
        let made = read(name, "补 S3｜滴得太快｜5 分钟就滴完的，磨细一格")
        #expect(made.must["S3"]?.first?.hasPrefix("这一行里没有这几样：5") == true && !TopSteps(made, for: question).steps.contains { $0.op == .label })
        #expect(read("92 度就不酸了[^S1]", "92 度就不酸了[^S7]").must["M0"]?.first?.hasPrefix("标了 S7，材料里没有这个号") == true)
        #expect(read("F1：92 度左右最稳，别过 96 度", "F1：95 度左右最稳").must["F1"]?.first?.hasPrefix("材料里找不到这几样：95") == true)
        var page = Self.sample
        page.myths = nil
        let only = TopQuestion(page, today: "2026-12-23"), steps = TopSteps(TopReader(.read(Self.shown.answer, names: only.names), for: only), for: only).steps
        #expect(steps.filter { $0.op == .write }.count == 1 && steps.first?.name == "结论")
    }
}
