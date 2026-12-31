import Foundation
import Shared
import Testing
@testable import Agent

// 每一页从表里排，一行一件事（知识库第 35 张）；旧的划掉留着（第 18 张）、时间线（第 19 张）、点得到原文（第 21 张）的后台那一半。
// 用假的模型读，内容全是编的。
@Suite struct KnowledgeRowsTests {
    typealias Fact = StudyModel.Fact
    typealias S = StudyTests
    typealias Walk = SettlerTests

    static func start(_ facts: [Fact], _ first: [Fact], rest: TimeInterval = 0) async throws -> S.Run {
        let run = try await S.start(StudyModel(facts, pages: S.pages), rest: rest)
        run.clock.advance(hours: 1)
        try await keep(run, "101", first, by: Walk.lin)
        return run
    }

    /// 存一条，过一个钟头
    static func keep(_ run: S.Run, _ id: String, _ facts: [Fact], by: (handle: String, name: String) = Walk.mu) async throws {
        try await S.keep(run, id, facts.map(\.says), by: by)
        run.clock.advance(hours: 1)
    }

    static func page(_ run: S.Run, _ name: String = "手冲咖啡") async throws -> Knowledge.Topic { try #require(try await S.page(run, name)) }

    @discardableResult
    static func change(_ run: S.Run, _ change: Knowledge.Change) async throws -> Knowledge.Changed {
        let at = run.clock.date
        return try await run.library.withKnowledge { try $0.change(change, at: at).reply }
    }

    // MARK: - 一行一件事

    @Test("加一条、改一条、划一条：不问 AI，页上当场就对；换过的留着原来那句，不算了的写着到哪天、为什么；其他 AI 先读到现在的整句，划掉的另列在后面")
    func onTheSpot() async throws {
        let dry = Fact(says: "滤纸不用先冲了，直接用", section: "滤纸", old: S.paper.says, how: .ended)
        let run = try await Self.start(S.facts + [dry], [S.warm, S.finer, S.paper])
        defer { run.agent.stop() }
        let first = try await Self.page(run)
        #expect(first.paragraphs.isEmpty && first.claims.allSatisfy { $0.row == true } && first.past == nil, "\(first.claims)")
        #expect(first.timeline?.map(\.text) == ["改用 92 度"] && first.timeline?.first?.published == true, "只有写着时间线那一句的上：\(first.timeline ?? [])")

        try await Self.keep(run, "102", [S.hotter])
        try await Self.keep(run, "103", [dry])
        let page = try await Self.page(run), now = try #require(page.claims.first { $0.label == "水温" })
        let warm = try #require(page.past?.first { $0.text == S.warm.says }), paper = try #require(page.past?.first { $0.text == S.paper.says })
        #expect(page.claims.map(\.text) == [S.hotter.text, S.finer.says, dry.says], "改成的坐原来的位置：\(page.claims.map(\.text))")
        #expect(now.short == "94 度才不酸" && now.was == [warm.id] && now.row == true)
        #expect(warm.state == .changed && warm.became == now.id && warm.over == "x/102" && warm.short == S.warm.short, "\(warm)")
        #expect(warm.support?.item == "x/101")
        #expect(now.supports.map(\.item) == ["x/102", "x/101"] && now.supports.map(\.was) == [nil, true], "小林说的是原来那句：\(now.supports)")
        #expect(paper.state == .ended && paper.until == "2026-11-09" && paper.why == "新的这份说了" && paper.over == "x/103", "\(paper)")
        #expect(page.past?.map(\.id) == [paper.id, warm.id], "后划掉的在前")
        #expect(page.claims.last?.was == nil, "凭它划掉的，不算是从它改来的")
        let moments = page.timeline ?? []
        #expect(Set(moments.map(\.text)) == ["水温：94 度才不酸", dry.says, "改用 92 度"], "\(moments)")
        #expect(moments.first { $0.text == "改用 92 度" }?.claims == [now.id] && moments.first { $0.olds == [warm.id] }?.who == ["阿木"], "点了去现在那一句：\(moments)")
        #expect(run.model.asked(.top).isEmpty, "不够八条，不写「结论」：\(run.model.asked)")

        let text = ReaderPages.topic(page, timeZone: .gmt).text, parts = text.components(separatedBy: "\n## 以前的说法，现在不算数了\n")
        #expect(text.contains("## 水温\n\n- 〔单一来源，说法 1〕\(S.hotter.text)（2026-11-09 起）\n"), "给它的是整句：\(text)")
        let gone = "- 〔已改变〕\(S.warm.says)（到 2026-11-09 为止；新的这份说了；现在看说法 1）　小林 · 编号 x/101"
        #expect(parts.count == 2 && !parts[0].contains("- 〔已") && parts[1].contains(gone), "\(text)")
        let proof = try #require(text.components(separatedBy: "## 每句说法凭什么").last?.components(separatedBy: "\n## ").first)
        #expect(proof.contains(S.hotter.says) && !proof.contains(S.warm.says), "原来那句的原话不当成现在这句的凭据：\(proof)")
        #expect(parts.last?.contains("- 〔已过时〕\(S.paper.says)（到 2026-11-09 为止；新的这份说了") == true, "\(text)")
    }

    @Test("一条连着换过三次：点开按先后都在，新的在前；退回最后一次，剩两次") func thrice() async throws {
        let chain = [(94, 95), (95, 93)].map { from, to in
            Fact(says: "我改用 \(to) 度了", text: "手冲水温 \(to) 度最稳", short: "\(to) 度最稳", old: from == 94 ? S.hotter.text : "手冲水温 \(from) 度最稳", how: .changed)
        }
        let run = try await Self.start(S.facts + chain, [S.warm])
        defer { run.agent.stop() }
        for (index, one) in ([S.hotter] + chain).enumerated() { try await Self.keep(run, "10\(index + 2)", [one]) }
        func olds() async throws -> [String] {
            let page = try await Self.page(run), now = try #require(page.claims.first)
            #expect(page.claims.count == 1 && now.label == "水温")
            return (now.was ?? []).compactMap { id in page.past?.first { $0.id == id }?.text }
        }
        #expect(try await olds() == ["手冲水温 95 度最稳", S.hotter.text, S.warm.says])
        try await S.undo(run)
        #expect(try await olds() == [S.hotter.text, S.warm.says])
    }

    @Test("用户点了换排法：几节里一段段的正文收掉，每句都有一行，「结论」和自己写的段留着；撤回来一样不差") func layOut() async throws {
        typealias Section = KnowledgeSectionTests
        let (library, spot, verdict, _) = try await Section.tree()
        let paragraph = try #require(try await library.knowledgeTopic(spot.topic).paragraphs.first { $0.facet == spot.craft }?.id)
        try await Section.Write.change(library, .init(op: .create, to: spot.topic, text: "自己写的一段", kind: .paragraph), after: 1)
        let old = try await library.knowledgeTopic(spot.topic), before = try await KnowledgeTreeTests.snapshot(library)
        #expect(!old.claims.contains { $0.row == true }, "写成一段段的页，照旧那样排")
        let turn = try await Section.Write.change(library, .init(op: .layout, id: spot.topic), after: 2).turn
        let page = try await library.knowledgeTopic(spot.topic)
        #expect(!page.paragraphs.contains { $0.id == paragraph } && page.paragraphs.contains { $0.facet == verdict })
        #expect(page.paragraphs.contains { $0.by == .user })
        #expect(page.claims.count == old.claims.count && page.claims.allSatisfy { $0.row == true && $0.unused == nil }, "\(page.claims)")
        #expect(page.history.first?.text == KnowledgeTurn.laidOut)
        #expect(try await Section.Write.now(library, spot).waits == [], "换过的不再等着写成正文")
        try await Section.Write.change(library, .init(op: .undo, turn: turn), after: 3)
        #expect(try await KnowledgeTreeTests.snapshot(library) == before)
    }

    // MARK: - 用户改一行

    @Test("用户改了一行：这一页一个字不差，别的页先写整句，AI 改好整句再跟着换；连 AI 改的一起退；开关关着时只照他写的，不问 AI")
    func editRow() async throws {
        let kettle = Fact(says: "小林手冲用的是细嘴壶", on: ["手冲咖啡", "小林"], section: "器具", label: "用什么壶", short: "细嘴壶"), mine = "换成宽嘴壶了"
        let run = try await Self.start([S.warm, kettle], [S.warm, kettle], rest: 120)
        defer { run.agent.stop() }
        func both() async throws -> [Knowledge.Claim] {
            var found: [Knowledge.Claim] = []
            for name in ["手冲咖啡", "小林"] { found.append(try #require(try await Self.page(run, name).claims.first { $0.label == "用什么壶" })) }
            return found
        }
        let before = try await both(), topic = try await Self.page(run).id
        #expect(before[0].id == before[1].id && before[0].also?.map(\.name) == ["小林"] && before[1].also?.map(\.name) == ["手冲咖啡"])
        let edit = Knowledge.Change(op: .edit, id: before[0].id, to: topic, field: "short", text: mine)
        let turn = try await Self.change(run, edit).turn
        var after = try await both()
        #expect(after.map(\.short) == [mine, nil], "\(after)")
        #expect(after.allSatisfy { $0.text == "手冲咖啡，用什么壶：" + mine && $0.editedFields == ["text"] }, "\(after)")
        #expect(after[0].ai == ["text": kettle.says])
        await S.settle(run)
        #expect(run.model.asked(.reword).isEmpty, "刚改完，等他歇下来")

        run.clock.advance(hours: 1)
        await S.settle(run)
        after = try await both()
        #expect(run.model.asked(.reword).count == 1 && run.model.asked(.reword)[0].contains("现在：［用什么壶］\(mine)\n整句：\(kettle.says)\nP1「小林」［用什么壶］细嘴壶"))
        #expect(after.map(\.short) == [mine, "别处也" + mine], "\(after)")
        #expect(after.allSatisfy { $0.text == "手冲的时候，" + mine && $0.editedFields == ["text"] }, "\(after)")

        // 退回他那一回，AI 跟着改的也退；不再问一遍
        try await Self.change(run, .init(op: .undo, turn: turn))
        run.clock.advance(hours: 1)
        await S.settle(run)
        after = try await both()
        #expect(after.map(\.short) == ["细嘴壶", "细嘴壶"] && after.allSatisfy { $0.text == kettle.says && $0.editedFields.isEmpty }, "\(after)")
        #expect(run.model.asked(.reword).count == 1)

        try await S.turn(run, false)
        try await Self.change(run, edit)
        run.clock.advance(hours: 1)
        await S.settle(run)
        #expect(try await both().map(\.short) == [mine, nil] && run.model.asked(.reword).count == 1)
        try await Self.change(run, .init(op: .reset, id: before[0].id, field: "text"))
        #expect(try await both().map(\.short) == ["细嘴壶", "细嘴壶"] && run.agent.rows("SELECT COUNT(*) FROM kb_rewords") == [[.integer(0)]], "换回 AI 写的，各页一起换回")
        #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
    }

    @Test("改了一行，还没轮到改整句就把这一页并进了别的页：改的字还在，照样跟着改；两页都有这一句的，改的字跟到留下的那一处")
    func movedRow() async throws {
        let mine = "换成宽嘴壶了"
        for (into, others) in [("水温", "P1「小林」［用什么壶］细嘴壶\n"), ("小林", "")] {
            let kettle = Fact(says: "小林手冲用的是细嘴壶", on: ["手冲咖啡", "小林"], section: "器具", label: "用什么壶", short: "细嘴壶")
            let degrees = Fact(says: "水温差两度，味道差很多", on: ["水温"], section: "说法")
            let run = try await Self.start([S.warm, kettle, degrees], [S.warm, kettle, degrees], rest: 120)
            defer { run.agent.stop() }
            let page = try await Self.page(run), claim = try #require(page.claims.first { $0.label == "用什么壶" }).id
            func row(_ name: String) async throws -> Knowledge.Claim? { try await Self.page(run, name).claims.first { $0.id == claim } }
            try await Self.change(run, .init(op: .edit, id: claim, to: page.id, field: "short", text: mine))
            let merged = try await Self.change(run, .init(op: .merge, ids: [page.id], into: Self.page(run, into).id))
            #expect(try await row(into)?.short == mine, "并过去以后，他改的字还在")
            run.clock.advance(hours: 1)
            await S.settle(run)
            #expect(run.model.asked(.reword).map { $0.components(separatedBy: "<材料>\n").last } == ["""
                改的是「\(into)」这一页上的一行。
                原来：［用什么壶］细嘴壶
                现在：［用什么壶］\(mine)
                整句：\(kettle.says)
                \(others)</材料>
                """])
            let after = try await row(into)
            #expect(after?.short == mine && after?.text == "手冲的时候，" + mine, "\(String(describing: after))")
            if !others.isEmpty { #expect(try await row("小林")?.short == "别处也" + mine) }
            try await Self.change(run, .init(op: .undo, turn: merged.turn))
            #expect(try await row("手冲咖啡")?.short == mine)
            #expect(try await KnowledgeTreeTests.broken(run.library).isEmpty)
        }
    }

    @Test("改整句的一问：他写的数一个不能少，材料里没有的不收；一页的短句不对不耽误整句；退回去说清哪里不对") func rewording() async throws {
        var row = Rewording.Row(claim: "sA", page: "手冲发酸", label: "提高水温", before: "提到 92 度，酸味会轻", after: "提到 94 度才不酸，92 度不够",
                                whole: "手冲发酸时，水温从 88 度提到 92 度，酸味会轻", holds: "浅烘")
        row.others = [.init(topic: "nB", name: "浅烘豆", label: "水温", short: "用 92 度冲")]
        #expect(Rewording.material(row) == """
            改的是「手冲发酸」这一页上的一行。
            原来：［提高水温］提到 92 度，酸味会轻
            现在：［提高水温］提到 94 度才不酸，92 度不够
            整句：手冲发酸时，水温从 88 度提到 92 度，酸味会轻
            只在：浅烘
            P1「浅烘豆」［水温］用 92 度冲
            """)
        let good = "整句：手冲发酸时，水温要提到 94 度才不酸，92 度不够\nP1：用 94 度冲，92 度不够"
        let read = Rewording.read(good, row)
        #expect(read.whole == "手冲发酸时，水温要提到 94 度才不酸，92 度不够" && read.shorts == ["nB": "用 94 度冲，92 度不够"] && read.troubles.isEmpty, "\(read)")
        #expect(Rewording.read("整句：水温要提到 95 度\nP1：用 94 度冲", row).troubles.first?.hasPrefix("整句里有材料里没有的：95") == true)
        let less = Rewording.read("整句：水温再高一点就不酸了\nP1：用 94 度冲", row)
        #expect(less.whole.isEmpty && less.shorts == ["nB": "用 94 度冲"] && less.troubles.first?.hasPrefix("整句里少了他写的：94") == true, "\(less)")

        let asked = ScriptedAsk(["整句：要 94 度，92 度不够", good])
        let result = try await Rewording(ask: { question, _ in await asked.next(question) }).write(row)
        #expect(result?.shorts.count == 1 && result?.whole == "要 94 度，92 度不够", "头一回对的那一行照头一回的")
        let again = await asked.questions.last
        #expect(again?.contains("\n<上一回>\nP1：（没写）\n</上一回>\n\n哪里不对：\n- P1没写") == true && again?.contains("只交这几行：P1。") == true, "\(again ?? "")")
        let few = ScriptedAsk(["整句：要 94 度，92 度不够", "整句：94 度，92 度，收下过的又换了\nP1：用 94 度冲"])
        let kept = try await Rewording(ask: { question, _ in await few.next(question) }).write(row)
        #expect(kept?.whole == "要 94 度，92 度不够" && kept?.shorts == ["nB": "用 94 度冲"], "收下过的照原来的：\(String(describing: kept))")
        let blank = ScriptedAsk(["不会", "还是不会"])
        #expect(try await Rewording(ask: { question, _ in await blank.next(question) }).write(row) == nil)
    }

    // MARK: - 时间线

    @Test("时间线照事情发生的先后，不照存进来的先后；没写哪天的用发布的日子；同一天同一份的合成一条；没变化可写的、当时就说错了的不上")
    func timeline() {
        func one(_ id: String, _ event: String?, since: String? = nil, day: String? = nil, item: String, state: String = "current", until: String? = nil,
                 became: String? = nil, because: String? = nil, over: String? = nil) -> KnowledgeStore.Placed {
            func value(_ text: String?) -> SQLite.Value { text.map(SQLite.Value.text) ?? .null }
            let row: KnowledgeTable.Row = ["id": .text(id), "text": .text("整句 \(id)"), "state": .text(state), "since": value(since), "until": value(until),
                                           "dated": value(since.map { _ in "happened" }), "became": value(became), "because": value(because)]
            var placed = KnowledgeStore.Placed(row: OwnedRow(row), facet: "f", label: nil, short: nil, event: event, unused: "")
            placed.supports = [.init(claim: "c", entry: "e", title: "", item: item, relation: .same, text: "", quotes: [])]
            (placed.day, placed.over, placed.who) = (day, over, ["某某 \(item)"])
            return placed
        }
        let moments = KnowledgeTimeline([
            one("late", "涨到 30 元", since: "2026-09", day: "2026-08-20", item: "x/1"), one("told", "有人写了", day: "2026-07-01", item: "x/3"),
            one("early", "发布", since: "2026-08-15", item: "x/2"), one("open", "开放下载", since: "2026-08-15", item: "x/2"),
            one("plain", nil, since: "2026-08-15", item: "x/2"), one("when", "不知道哪天", item: "x/4"),
            one("wrong", "说错的", since: "2026-10-05", item: "x/5", state: "wrong"),
            one("cheap", nil, since: "2026-08-15", item: "x/2", state: "changed", until: "2026-09", became: "late"),
            one("gone", nil, item: "x/2", state: "ended", until: "2026-10-01", because: "停售了", over: "x/9"),
            one("lost", nil, item: "x/2", state: "ended", until: "2026-10-01", because: "停售了", over: "x/9"),
        ]).moments
        #expect(moments.map(\.on) == ["2026-10-01", "2026-09", "2026-08-15", "2026-07-01"], "\(moments)")
        #expect(moments.map(\.text) == ["「整句 gone」「整句 lost」不再算数", "涨到 30 元", "发布；开放下载", "有人写了"], "为什么写在那两句自己下面")
        #expect(moments.map(\.olds) == [["gone", "lost"], ["cheap"], [], []] && moments.map(\.published) == [nil, nil, nil, true])
        #expect(moments.map(\.claims) == [[], ["late"], ["early", "open"], ["told"]] && moments[0].item == "x/9" && moments[1].who == ["某某 x/1"])
        #expect(KnowledgeTimeline([one("a", nil, since: "2026-08-15", item: "x/1")]).moments.isEmpty, "讲方法、讲观点的，不出这一节")
    }

    // MARK: - 点得到原文

    @Test("直接从收藏读出来的，看原文那一页画着自己的那句；后来换掉了的写着已过时、为什么，不替新的那句担着；详情里查得到长到了哪一页")
    func original() async throws {
        let run = try await Self.start(S.facts, [S.warm, S.finer])
        defer { run.agent.stop() }
        try await Self.keep(run, "102", [S.hotter])
        let old = try await run.library.knowledgeOriginal(source: "x", sourceId: "101")
        let new = try await run.library.knowledgeOriginal(source: "x", sourceId: "102")
        #expect(old.notes.map(\.text) == [S.warm.says, S.finer.says] && old.notes.map(\.mark) == [.outdated, .single], "\(old.notes)")
        #expect(old.notes[0].why == "新的这份说了" && old.notes.allSatisfy { !$0.at.isEmpty && $0.topic.name == "手冲咖啡" })
        #expect(new.notes.map(\.quotes) == [[S.hotter.says]] && new.notes[0].mark == .single, "\(new.notes)")
        let grown = try await run.library.withKnowledge { try $0.grown(source: "x", sourceId: "101") }
        #expect(grown.says?.map(\.mark) == [.outdated, .single] && grown.topics.map(\.name) == ["手冲咖啡"] && grown.topics.first?.claims == 2, "\(grown)")
    }

    @Test("新的说法来自不给其他 AI 看的收藏：它说的、为什么、哪天、时间线上那一条都不给，旧的那句只说不算数了；别的照旧") func withheld() async throws {
        let run = try await Self.start(S.facts, [S.warm, S.finer])
        defer { run.agent.stop() }
        try await Self.keep(run, "102", [S.hotter])
        let id = try #require(try await run.library.extractItem("x/102")), topic = try await Self.page(run).id
        func seen() async throws -> String {
            let page = try await run.library.knowledgeTopic(topic), gate = try await run.library.withKnowledge { try $0.readerGate() }
            return ReaderPages.topic(try gate.topic(page), timeZone: .gmt).text
        }
        #expect(try await seen().contains(S.hotter.text))
        _ = try await run.library.mark(.init(ids: [id], withheld: true))
        let text = try await seen()
        for word in ["94 度", "新的这份说了", "x/102", "阿木"] { #expect(!text.contains(word), "漏了「\(word)」：\(text)") }
        #expect(text.contains("- 〔已改变〕\(S.warm.says)　小林 · 编号 x/101") && text.contains("- 〔单一来源，说法 1〕\(S.finer.says)"), "\(text)")
        #expect(text.contains("（发布）：改用 92 度") == false, "它的那一条讲的是换过的这一句，一起不给")
    }
}

/// 照给的几份一回回答，问了什么都记着
actor ScriptedAsk {
    private(set) var questions: [String] = []
    private var answers: [String]

    init(_ answers: [String]) { self.answers = answers }

    func next(_ question: String) -> SettleAnswer {
        questions.append(question)
        return SettleAnswer(text: answers.count > 1 ? answers.removeFirst() : answers.first ?? "", model: "编的模型")
    }
}
