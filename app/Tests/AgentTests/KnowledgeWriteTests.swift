import Foundation
import Testing
@testable import Agent

// 照树上的说法写正文，「存」这一头：哪几面等着写、没写进去的怎么记、更新记录怎么写、退一回时正文怎么跟着走；从库里搭一问、写好的存回去。内容全是编的。
@Suite struct KnowledgeWriteTests {
    typealias Step = Knowledge.Settle.Step

    /// 小树里的头一个主题：「味道」写过一段、没引它那一句，「手法」那一段引着它那一句
    struct Spot: Sendable {
        let topic: String
        let taste: String
        let craft: String
        /// 「味道」里的一句、「手法」里的一句
        let sour: String
        let warm: String
    }

    /// 这会儿：哪几面等着写；那两句写没写进正文（nil 是还没轮到写，空字是写进去了，有字的是没写进去、为什么）
    struct Now: Equatable {
        var waits: Set<String>
        var sour: String?
        var warm: String?
    }

    static func tree() async throws -> (library: Library, spot: Spot) {
        let library = try await KnowledgeTreeTests.tree()
        let spot = try await library.withKnowledge { store in
            func one(_ sql: String, _ values: String...) throws -> String {
                try #require(store.database.rows(sql, values.map(SQLite.Value.text)).first?[0].text)
            }
            let topic = try one("SELECT id FROM kb_nodes WHERE name = '主题0'"), facet = "SELECT id FROM kb_nodes WHERE parent = ? AND name = ?"
            let taste = try one(facet, topic, "味道"), craft = try one(facet, topic, "手法"), claim = "SELECT claim FROM kb_places WHERE facet = ?"
            return Spot(topic: topic, taste: taste, craft: craft, sour: try one(claim, taste), warm: try one(claim, craft))
        }
        return (library, spot)
    }

    static func now(_ library: Library, _ spot: Spot) async throws -> Now {
        try await library.withKnowledge { store in
            func unused(_ claim: String) throws -> String? {
                try store.database.rows("SELECT unused FROM kb_places WHERE claim = ?", [.text(claim)]).first?[0].text
            }
            return Now(waits: try store.unwritten(in: spot.topic), sour: try unused(spot.sour), warm: try unused(spot.warm))
        }
    }

    /// AI 交来一回；没写 entry 的是写正文。after 是过了几分钟
    @discardableResult
    static func settle(_ library: Library, _ ops: [Step], entry: String? = nil, after: Double = 0) async throws -> Knowledge.SettleReply {
        try await library.withKnowledge { try $0.settle(.init(entry: entry, model: "编的模型", ops: ops), at: TestAgent.now.addingTimeInterval(after * 60)) }
    }

    @discardableResult
    static func change(_ library: Library, _ change: Knowledge.Change, after: Double = 0) async throws -> Knowledge.Changed {
        try await library.withKnowledge { try $0.change(change, at: TestAgent.now.addingTimeInterval(after * 60)).reply }
    }

    /// 又收一条、拆出三句，等着归
    static func another(_ library: Library, _ id: String = "401") async throws -> Knowledge.Pending {
        let texts = KnowledgeTreeTests.lines.prefix(3).map { "又一篇 \(id)：\($0)" }
        let key = try await KnowledgeLibraryTests.keep(library, id, texts.joined(separator: "。"))
        let direction = try #require(try await library.knowledgeDirections().directions.first(where: \.settles))
        let entry = Knowledge.Split.Entry(title: "又一篇", summary: "手冲", stake: nil, fields: [], body: "", media: nil, quotes: [],
                                          claims: texts.map { .init(text: $0, kind: .method, from: .author, who: nil, quotes: [$0]) })
        let version = try await library.knowledgeText(of: key).version
        let reply = try await library.storeSplit(.init(item: key, textVersion: version, direction: direction.id, directionVersion: direction.version,
                                                       model: "编的模型", entries: [entry], none: nil))
        return try #require(try await library.knowledgePending(limit: 500).first { $0.entry == reply.entries[0] })
    }

    /// 一面里在着的几段，给用户看的样子
    static func texts(_ library: Library, _ spot: Spot, _ facet: String) async throws -> [String] {
        try await library.knowledgeTopic(spot.topic).paragraphs.filter { $0.facet == facet }.map(\.text)
    }

    // MARK: - 哪几面等着写

    @Test("等着写的：有没写过的说法的、引的话改了字的；用户自己改过那一段的，后来又有新说法才再写；用户把那一段删了，不再写") func waiting() async throws {
        let (library, spot) = try await Self.tree()
        #expect(try await Self.now(library, spot) == Now(waits: [spot.taste], sour: nil, warm: ""), "「手法」那一段引着它那一句，不用写")
        let (all, two) = try await library.withKnowledge { (try $0.unwritten(limit: 50), try $0.unwritten(limit: 2)) }
        #expect(all.count == 6 && all.contains(spot.topic) && two == Array(all.prefix(2)))

        try await Self.settle(library, [.init(op: .write, facet: spot.taste, text: "**先磨细。** 酸味就少了[^\(spot.sour)]。")])
        #expect(try await Self.now(library, spot) == Now(waits: [], sour: "", warm: ""))
        #expect(try await library.withKnowledge { try $0.unwritten(limit: 50) }.contains(spot.topic) == false)

        try await Self.change(library, .init(op: .edit, id: spot.sour, field: "text", text: "磨细一格，酸味就少了"))
        #expect(try await Self.now(library, spot).waits == [spot.taste])
        let paragraph = try #require(try await library.knowledgeTopic(spot.topic).paragraphs.first { $0.facet == spot.taste }?.id)
        try await Self.change(library, .init(op: .edit, id: paragraph, field: "text", text: "我自己写的：磨细就好[^\(spot.sour)]。"))
        #expect(try await Self.now(library, spot).waits == [], "用户自己改过的，AI 不去重写")

        let pending = try await Self.another(library)
        try await Self.settle(library, [.init(op: .claim, facet: spot.taste, said: pending.claims[0].id)], entry: pending.entry)
        #expect(try await Self.now(library, spot).waits == [spot.taste], "接在用户那一段后面写")
        try await Self.change(library, .init(op: .remove, id: paragraph))
        #expect(try await Self.now(library, spot).waits == [], "删掉了的不再写")
    }

    @Test("「从哪开始」排在最前头，再写还是它，用户改了名字的也是它；用户删掉了的不再加，别的照写") func start() async throws {
        let (library, spot) = try await Self.tree()
        let steps: [Step] = [.init(op: .facet, topic: spot.topic, name: "从哪开始", ref: "$1", first: true),
                             .init(op: .write, facet: "$1", text: "先磨细[^\(spot.sour)]。")]
        func names() async throws -> [String] { try await library.knowledgeTopic(spot.topic).facets.map(\.name) }
        let made = try #require(try await Self.settle(library, steps).made["$1"])
        #expect(try await names() == ["从哪开始", "味道", "手法"])
        #expect(try await Self.settle(library, steps).made["$1"] == made)
        try await Self.change(library, .init(op: .edit, id: made, field: "name", text: "先做什么"))
        #expect(try await Self.settle(library, steps).made["$1"] == made)
        #expect(try await names() == ["先做什么", "味道", "手法"])

        try await Self.change(library, .init(op: .remove, id: made))
        let reply = try await Self.settle(library, steps + [.init(op: .line, topic: spot.topic, text: "先磨细一格")])
        #expect(reply.refused.map(\.at) == [0, 1] && reply.refused.first?.why == "「从哪开始」用户已经删除", "\(reply.refused)")
        #expect(try await names() == ["味道", "手法"])
        #expect(try await library.knowledgeTopic(spot.topic).line == "先磨细一格")
    }

    // MARK: - 写没写进正文

    @Test("没写进正文的记着为什么，页上看得到；又多一处这么说的，理由照旧；来了补充、改了字、挪到别的面，重新轮到写") func reasons() async throws {
        let (library, spot) = try await Self.tree()
        let why = "和「水温」说的是一件事", leave = [Step(op: .unused, claim: spot.sour, why: why)]
        try await Self.settle(library, leave)
        #expect(try await Self.now(library, spot) == Now(waits: [], sour: why, warm: ""))
        #expect(try await library.knowledgeTopic(spot.topic).claims.map(\.unused) == [why, nil])

        let pending = try await Self.another(library)
        try await Self.settle(library, [.init(op: .support, claim: spot.sour, said: pending.claims[0].id, relation: .same)], entry: pending.entry)
        #expect(try await Self.now(library, spot) == Now(waits: [], sour: why, warm: ""))
        try await Self.settle(library, [.init(op: .support, claim: spot.sour, said: pending.claims[1].id, relation: .adds)], entry: pending.entry)
        #expect(try await Self.now(library, spot) == Now(waits: [spot.taste], sour: nil, warm: ""))

        try await Self.settle(library, leave)
        try await Self.change(library, .init(op: .edit, id: spot.sour, field: "text", text: "磨细一格，酸味就少了"))
        #expect(try await Self.now(library, spot).sour == nil)
        try await Self.settle(library, leave)
        try await Self.change(library, .init(op: .move, ids: [spot.sour], to: spot.craft))
        #expect(try await Self.now(library, spot) == Now(waits: [spot.craft], sour: nil, warm: ""), "「味道」空了，收掉了")
    }

    @Test("用户自己写的一段里引着的，算写进去了：挪过来不再等着写，AI 说没写进去也不听它的") func cited() async throws {
        let (library, spot) = try await Self.tree(), done = Now(waits: [], sour: "", warm: "")
        try await Self.change(library, .init(op: .create, to: spot.craft, text: "我试过：磨细有用[^\(spot.sour)]。", kind: .paragraph))
        #expect(try await Self.now(library, spot) == done)
        try await Self.settle(library, [.init(op: .unused, claim: spot.sour, why: "说过了")])
        #expect(try await Self.now(library, spot) == done)
        try await Self.change(library, .init(op: .move, ids: [spot.sour], to: spot.craft))
        #expect(try await Self.now(library, spot).sour == "")
    }

    @Test("重写以后哪一段都没引的，重新轮到写；说了为什么的照它记；字没变的只去掉「要重写」，不算一回更新") func rewritten() async throws {
        let (library, spot) = try await Self.tree()
        func write(_ facet: String, _ text: String, _ more: [Step] = []) async throws {
            try await Self.settle(library, [.init(op: .write, facet: facet, text: text)] + more)
        }
        try await write(spot.taste, "先磨细[^\(spot.sour)]。")
        try await write(spot.taste, "先磨细就好。")
        #expect(try await Self.now(library, spot) == Now(waits: [spot.taste], sour: nil, warm: ""))
        try await write(spot.taste, "先磨细就好了。", [.init(op: .unused, claim: spot.sour, why: "正文开头就是它")])
        #expect(try await Self.now(library, spot) == Now(waits: [], sour: "正文开头就是它", warm: ""))

        try await Self.change(library, .init(op: .edit, id: spot.warm, field: "text", text: "水温提高两三度"))
        #expect(try await Self.now(library, spot).waits == [spot.craft])
        let before = try await library.knowledgeTopic(spot.topic).history.count
        try await write(spot.craft, "水温提两三度[^\(spot.warm)]。")
        #expect(try await Self.now(library, spot).waits == [])
        #expect(try await library.knowledgeTopic(spot.topic).history.count == before)
    }

    // MARK: - 更新记录

    @Test("更新记录：整页头一回是「写成正文」，后来添的面是「写成「X」的正文」，写过的是「重写」；这几回只在主题自己的记录里，「最近更新」不列")
    func records() async throws {
        let (library, _) = try await Self.tree()
        let pending = try await Self.another(library), trunk = try #require(try await KnowledgeTreeTests.ids(library)["trunk"]?.first)
        let shown = try await library.withKnowledge { try $0.recent(offset: 0, limit: 1).total }
        let made = try await Self.settle(library, [
            .init(op: .topic, to: trunk, name: "新开的主题", ref: "$t"), .init(op: .facet, topic: "$t", name: "甲", ref: "$a"),
            .init(op: .facet, topic: "$t", name: "乙", ref: "$b"), .init(op: .claim, facet: "$a", said: pending.claims[0].id, ref: "$1"),
            .init(op: .claim, facet: "$b", said: pending.claims[1].id, ref: "$2"),
        ], entry: pending.entry).made
        let topic = try #require(made["$t"]), a = try #require(made["$a"]), b = try #require(made["$b"])
        let first = try #require(made["$1"]), second = try #require(made["$2"]), one = "[^\(first)]。", two = "[^\(second)]。"
        #expect(try await library.withKnowledge { try $0.unwritten(in: topic) } == [a, b])
        try await Self.settle(library, [.init(op: .write, facet: a, text: "甲说了" + one), .init(op: .write, facet: b, text: "乙说了" + two)])
        try await Self.settle(library, [.init(op: .write, facet: a, text: "甲又说了" + one)])
        try await Self.settle(library, [
            .init(op: .facet, topic: topic, name: "从哪开始", ref: "$1", first: true), .init(op: .write, facet: "$1", text: "先看甲。"),
            .init(op: .write, facet: b, text: "乙又说了" + two),
        ])
        #expect(try await library.knowledgeTopic(topic).history.map(\.text) == ["写成「从哪开始」的正文；重写「乙」", "重写「甲」", "写成正文", "新建主题"])
        #expect(try await library.withKnowledge { try $0.recent(offset: 0, limit: 1).total } == shown + 1)
    }

    // MARK: - 退回

    @Test("退一回：照着它写的正文一起退，不用再问一回 AI，那几句不再自己归回来；反悔了，一样不差地回来") func undone() async throws {
        let (library, spot) = try await Self.tree(), old = "先磨细[^\(spot.sour)]"
        try await Self.settle(library, [.init(op: .write, facet: spot.taste, text: old + "。")])
        let pending = try await Self.another(library), before = try await KnowledgeTreeTests.snapshot(library)
        let claiming = Step(op: .claim, facet: spot.taste, said: pending.claims[0].id, ref: "$1")
        let added = try await Self.settle(library, [claiming], entry: pending.entry, after: 1), claim = try #require(added.made["$1"])
        #expect(try await Self.now(library, spot).waits == [spot.taste])
        try await Self.settle(library, [.init(op: .write, facet: spot.taste, text: old + "，又有人这么说[^\(claim)]。")], after: 2)
        let written = try await KnowledgeTreeTests.snapshot(library), history = try await library.knowledgeTopic(spot.topic).history

        let undo = try await Self.change(library, .init(op: .undo, turn: added.turn), after: 3)
        #expect(undo.kept == nil, "\(undo.kept ?? [])")
        let after = try await KnowledgeTreeTests.snapshot(library), changed = after.subtracting(before)
        #expect(changed.count == 1 && before.subtracting(after).count == 1, "\(changed.sorted())")
        #expect(changed.first?.contains("state=text(\"skipped\")") == true && changed.first?.contains("已撤回") == true)
        #expect(try await library.knowledgePending(limit: 50).flatMap(\.claims).map(\.id) == pending.claims.dropFirst().map(\.id))
        #expect(try await Self.now(library, spot) == Now(waits: [], sour: "", warm: ""))
        try await Self.change(library, .init(op: .undo, turn: undo.turn), after: 4)
        let again = try await KnowledgeTreeTests.snapshot(library)
        #expect(again == written, "\(again.symmetricDifference(written).sorted())")
        #expect(try await library.knowledgeTopic(spot.topic).history == history)
    }

    @Test("写好以后那个主题又来过别的：退前面那一回，正文留着现在的，照剩下的说法重写") func undoneLater() async throws {
        let (library, spot) = try await Self.tree(), text = "先磨细[^\(spot.sour)]，又有人这么说"
        let pending = try await Self.another(library), claiming = Step(op: .claim, facet: spot.taste, said: pending.claims[0].id, ref: "$1")
        let added = try await Self.settle(library, [claiming], entry: pending.entry, after: 1), claim = try #require(added.made["$1"])
        try await Self.settle(library, [.init(op: .write, facet: spot.taste, text: text + "[^\(claim)]。")], after: 2)
        try await Self.settle(library, [.init(op: .claim, facet: spot.craft, said: pending.claims[1].id)], entry: pending.entry, after: 3)
        try await Self.change(library, .init(op: .undo, turn: added.turn), after: 4)
        #expect(try await Self.texts(library, spot, spot.taste) == [text + "。"], "那一句没了，它的记号不画")
        #expect(try await Self.now(library, spot) == Now(waits: [spot.taste, spot.craft], sour: "", warm: ""))
        #expect(try await KnowledgeTreeTests.broken(library) == [])
    }

    @Test("只撤回写好的正文：退回原来的字，那几句记成「正文已撤回」，不马上又写；这一面来了新的，再一起写") func undoesWriting() async throws {
        let (library, spot) = try await Self.tree()
        let first = try await Self.settle(library, [.init(op: .write, facet: spot.taste, text: "酸了就磨细[^\(spot.sour)]。")], after: 1)
        try await Self.change(library, .init(op: .undo, turn: first.turn), after: 2)
        #expect(try await Self.texts(library, spot, spot.taste) == ["先磨细。"])
        #expect(try await Self.now(library, spot) == Now(waits: [], sour: "正文已撤回", warm: ""))
        let pending = try await Self.another(library)
        try await Self.settle(library, [.init(op: .claim, facet: spot.taste, said: pending.claims[0].id)], entry: pending.entry, after: 3)
        #expect(try await Self.now(library, spot).waits == [spot.taste])
        let page = try #require(try await library.pageToWrite(spot.topic))
        #expect(page.facets.first?.claims.map(\.unused) == ["正文已撤回", nil])
    }

    @Test("后来又写过一版的，再撤回头一版：现在的字留着，里头引着的照旧算写进去了，不用再写") func undoesOldWriting() async throws {
        let (library, spot) = try await Self.tree()
        let first = try await Self.settle(library, [.init(op: .write, facet: spot.taste, text: "头一版[^\(spot.sour)]。")], after: 1)
        try await Self.settle(library, [.init(op: .write, facet: spot.taste, text: "第二版[^\(spot.sour)]。")], after: 2)
        let reply = try await Self.change(library, .init(op: .undo, turn: first.turn), after: 3)
        #expect(reply.kept?.count == 1)
        #expect(try await Self.texts(library, spot, spot.taste) == ["第二版[^\(spot.sour)]。"])
        #expect(try await Self.now(library, spot) == Now(waits: [], sour: "", warm: ""))
    }

    @Test("说法一句句删光：「从哪开始」跟着收，页上不剩没有依据的正文；倒着退回来一样不差") func emptied() async throws {
        let (library, spot) = try await Self.tree()
        try await Self.settle(library, [.init(op: .facet, topic: spot.topic, name: "从哪开始", ref: "$1", first: true),
                                        .init(op: .write, facet: "$1", text: "先磨细[^\(spot.sour)]。")])
        let before = try await KnowledgeTreeTests.snapshot(library)
        let first = try await Self.change(library, .init(op: .remove, id: spot.sour)), left = try await library.knowledgeTopic(spot.topic).facets
        #expect(left.map(\.name) == ["从哪开始", "手法"])
        #expect(try await Self.now(library, spot).waits == [left[0].id], "引着删掉了的那一句，要重写")
        let second = try await Self.change(library, .init(op: .remove, id: spot.warm)), page = try await library.knowledgeTopic(spot.topic)
        #expect(page.facets.isEmpty && page.paragraphs.isEmpty && page.claims.isEmpty)
        #expect(try await Self.now(library, spot).waits == [])
        #expect(try await KnowledgeTreeTests.broken(library) == [])
        for turn in [second.turn, first.turn] { try await Self.change(library, .init(op: .undo, turn: turn)) }
        #expect(try await KnowledgeTreeTests.snapshot(library) == before)
    }

    // MARK: - 从库里搭一问，写好的存回去

    /// 照一问写出来的一份：要写的每一面都写一句，把让它讲的都引上；「结论」「常见误解」「有争议」让写就写，后两节写过的隔一回收掉
    static func steps(_ page: WriteQuestion.Page) throws -> [Step] {
        let question = WriteQuestion(page, online: true, today: SettleWriteTests.today), all = page.facets.flatMap(\.claims).compactMap { question.code($0.id) }
        var bodies = question.wanted.map { code in "\(code)\n**先这样**\n- **做法**：照着做" + question.asked(code).map { "[^\($0)]" }.joined() }
        let sound = page.facets.flatMap(\.claims).filter { $0.mark != .wrong }.compactMap { question.code($0.id) }
        for (code, _, now) in page.sections {
            let isVerdict = code == WriteQuestion.verdict.code, keeps = isVerdict || now.text.isEmpty || !all.count.isMultiple(of: 2)
            guard keeps, let first = (isVerdict ? sound : all).first, let last = (isVerdict ? sound : all).last else {
                bodies.append("\(code)\n没有")
                continue
            }
            bodies.append("\(code)\n" + (isVerdict ? "| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 头一样 | 先这样[^\(first)] | 要试 |\n| 第二样 | 再那样[^\(last)] | 要试 |"
                : code == WriteQuestion.myths.code ? "- **怎么做都行**[^\(first)]：要一样样试[^\(last)]"
                : "**怎么做才对**（没有定论）[^\(first)][^\(last)]\n- **这样**｜tester\n- **那样**｜另一个人\n\n先照 tester 的来。"))
        }
        let answer = WriteAnswer.read((["一句话：先磨细"] + bodies).joined(separator: "\n"), names: question.names)
        let read = WriteReader(answer, for: question, found: [:])
        try #require(read.must.isEmpty, "\(read.must)")
        return WriteSteps(read, for: question, today: SettleWriteTests.today).steps
    }

    @Test("从库里搭一问：哪几面要写、现在的正文、说法和是谁说的原话都带上；写好存回去就不再等着写；问的这会儿那一页动过的不存")
    func fromLibrary() async throws {
        let (library, spot) = try await Self.tree()
        let page = try #require(try await library.pageToWrite(spot.topic)), title = try #require(page.entries.first?.title)
        #expect(!page.isPrivate)
        #expect(WriteQuestion(page, online: true, today: SettleWriteTests.today).material == """
            今天是 2026-12-23。

            主题：主题0（冲煮 › 分支0）
            几处来源：1
            整页最多 700 个字，现在 11 个
            一句话：酸了先磨细
            G1 还缺水温

            # 来自
            《\(title)》，tester，2026-10-22：手冲的几个做法

            # F1 味道［要写］
            现在的正文：
            先磨细。
            S1 磨细一点酸味就少了［做法，单一来源］仅 tester 一处来源
            　tester，2026-10-22，作者说：「\(title.prefix(3))：磨细一点酸味就少了」

            # F2 手法［要写］
            现在的正文：
            水温提两三度[^S2]。
            S2 水温提两三度味道更厚［数据，单一来源］仅 tester 一处来源
            　tester，2026-10-22，作者说：「\(title.prefix(3))：水温提两三度味道更厚」

            # J0 结论［要写］

            # M0 常见误解［可以写］

            # V0 有争议［可以写］
            """)
        let reply = try #require(try await library.storeWritten(try Self.steps(page), asked: page, model: "编的模型"))
        #expect(reply.refused.isEmpty && reply.turn.hasPrefix("r"))
        #expect(try await library.pageToWrite(spot.topic) == nil)
        #expect(try await Self.texts(library, spot, spot.taste) == ["**先这样**\n- **做法**：照着做[^\(spot.sour)]"])

        try await Self.change(library, .init(op: .edit, id: spot.sour, field: "text", text: "我改的：磨细一格"))
        let own = try #require(try await library.pageToWrite(spot.topic)), before = try await KnowledgeTreeTests.snapshot(library)
        #expect(own.isPrivate, "有用户自己写的字，不给它上网")
        let edit = try await Self.change(library, .init(op: .edit, id: spot.warm, field: "text", text: "我又改了一句"))
        #expect(try await library.storeWritten(try Self.steps(own), asked: own, model: "编的模型") == nil)
        try await Self.change(library, .init(op: .undo, turn: edit.turn))
        #expect(try await KnowledgeTreeTests.snapshot(library) == before)
        #expect(try await library.pageToWrite(spot.topic) == own)
    }

    // MARK: - 随手乱来

    /// 归类、写正文、用户改，掺着来一下；做不成的回 nil
    static func random(_ library: Library, _ step: Int, _ luck: inout KnowledgeTreeTests.Seeded) async throws -> String? {
        let ids = try await KnowledgeTreeTests.ids(library), minutes = Double(step)
        do {
            switch Int.random(in: 0..<6, using: &luck) {
            case 0, 1:
                let waits = Set(try await library.withKnowledge { try $0.unwritten(limit: 200) })
                guard let topic = ids["topic"]?.filter(waits.contains).randomElement(using: &luck), let page = try await library.pageToWrite(topic) else {
                    return nil
                }
                return try await Self.settle(library, try Self.steps(page), after: minutes).turn
            case 2:
                let claim = ids["claim"]?.randomElement(using: &luck)
                return try await Self.settle(library, [.init(op: .unused, claim: claim, why: "随手记的第 \(step) 回")], after: minutes).turn
            case 3:
                guard let entry = ids["entry"]?.randomElement(using: &luck) else { return nil }
                return try await Self.settle(library, [KnowledgeTreeTests.randomStep(ids, step, &luck)], entry: entry, after: minutes).turn
            default: return try await Self.change(library, KnowledgeTreeTests.random(ids, step, &luck), after: minutes).turn
            }
        } catch is Rejection { return nil }
    }

    @Test("归类、写正文、用户改，掺着来几百下：树没断过，等着写的写一回就不再等着（不然会一直问 AI、一直花钱）", arguments: [UInt64(3), 88])
    func neverStuck(seed: UInt64) async throws {
        let (library, _) = try await Self.tree()
        var luck = KnowledgeTreeTests.Seeded(state: seed)
        for step in 0..<250 {
            _ = try await Self.random(library, step, &luck)
            let broken = try await KnowledgeTreeTests.broken(library)
            try #require(broken == [], "第 \(step) 下把树弄断了 \(broken)")
        }
        // 每一面都再来一句，让每个主题都等着写
        let facets = try #require(try await KnowledgeTreeTests.ids(library)["facet"])
        for (number, facet) in facets.enumerated() {
            let pending = try await Self.another(library, "\(500 + number)")
            try await Self.settle(library, [.init(op: .claim, facet: facet, said: pending.claims[0].id)], entry: pending.entry, after: 300)
        }
        let topics = try await library.withKnowledge { try $0.unwritten(limit: 200) }
        #expect(topics.count > 3, "等着写的太少，试不出什么")
        for topic in topics {
            let page = try #require(try await library.pageToWrite(topic))
            let reply = try #require(try await library.storeWritten(try Self.steps(page), asked: page, model: "编的模型"))
            let left = try await library.withKnowledge { try $0.unwritten(in: topic) }
            #expect(left == [], "写过了还等着写；没做的几步 \(reply.refused)")
        }
        #expect(try await library.withKnowledge { try $0.unwritten(limit: 200) } == [])
    }

    @Test("掺着来的几百下倒着一回回退：树没断过，树和正文回到原来的样子") func undoAll() async throws {
        let (library, _) = try await Self.tree()
        /// 只比树和正文。撤回以后那几句不再自己归、正文不再自己写，那几栏本来就不会一样
        func shown() async throws -> Set<String> {
            let rows = try await KnowledgeTreeTests.snapshot(library).filter { !$0.hasPrefix("kb_sayings") && !$0.hasPrefix("kb_waiting") }
            return Set(rows.map { $0.replacing(/\ (?:unused|stale)=(?:text\("[^"]*"\)|integer\([0-9]+\)|null)/, with: "") })
        }
        let before = try await shown()
        var luck = KnowledgeTreeTests.Seeded(state: 19), turns: [String] = []
        for step in 0..<250 { if let turn = try await Self.random(library, step, &luck) { turns.append(turn) } }
        #expect(turns.count > 80, "做成的太少，试不出什么")
        for (index, turn) in turns.reversed().enumerated() {
            try await Self.change(library, .init(op: .undo, turn: turn), after: 400 + Double(index))
            let broken = try await KnowledgeTreeTests.broken(library)
            try #require(broken == [], "退回时把树弄断了 \(broken)：\(turn)")
        }
        let after = try await shown()
        #expect(after == before, "\(after.symmetricDifference(before).sorted().prefix(6))")
    }
}
