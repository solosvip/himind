import Foundation
import Testing
@testable import Agent

// 「结论」「常见误解」「有争议」三节在库里怎么样（知识库第 12、32 张）：不算一个方面，AI 写的换得了、收得掉，用户改过、删过的不再写。内容全是编的。
@Suite struct KnowledgeSectionTests {
    typealias Step = Knowledge.Settle.Step
    typealias Write = KnowledgeWriteTests

    static let head = "| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n"

    /// 小树里的头一个主题，写上两节：「结论」引着「手法」那一句，「有争议」引着「味道」那一句
    static func tree() async throws -> (library: Library, spot: Write.Spot, verdict: String, clashes: String) {
        let (library, spot) = try await Write.tree()
        let made = try await Write.settle(library, [
            .init(op: .facet, topic: spot.topic, name: "结论", ref: "$1", first: true), .init(op: .facet, topic: spot.topic, name: "有争议", ref: "$2"),
            .init(op: .write, facet: spot.taste, text: "**先磨细。** 酸味就少了[^\(spot.sour)]。"),
            .init(op: .write, facet: "$1", text: head + "| 冲出来是酸的 | 水温提两三度[^\(spot.warm)] | 要一杯杯试 |"),
            .init(op: .write, facet: "$2", text: "**先调哪样**（没有定论）[^\(spot.sour)]\n- **磨细**｜甲\n- **水温**｜乙\n\n先磨细。"),
        ]).made
        return (library, spot, try #require(made["$1"]), try #require(made["$2"]))
    }

    static func names(_ library: Library, _ spot: Write.Spot) async throws -> [String] { try await library.knowledgeTopic(spot.topic).facets.map(\.name) }

    static func leaves(_ node: Knowledge.Node) -> [Knowledge.Leaf] { (node.list ?? []) + (node.children ?? []).flatMap(leaves) }

    /// 又收一条，「味道」里添一句：这一页又等着写
    static func grow(_ library: Library, _ spot: Write.Spot, _ id: String = "401") async throws {
        let pending = try await Write.another(library, id)
        try await Write.settle(library, [.init(op: .claim, facet: spot.taste, said: pending.claims[0].id)], entry: pending.entry)
    }

    @Test("两节在页上，可是不算一个方面：树上数几面、列表里列几面、挑哪一面放说法，都不算它们") func apart() async throws {
        let (library, spot, verdict, clashes) = try await Self.tree()
        #expect(try await Self.names(library, spot) == ["结论", "味道", "手法", "有争议"])
        let (ground, tree, sections) = try await library.withKnowledge { store in
            (try store.ground(), try store.tree(.gmt, now: TestAgent.now), try store.sections(of: spot.topic))
        }
        #expect(ground.topics.first { $0.id == spot.topic }?.facets.map(\.name) == ["味道", "手法"] && sections == [verdict: "结论", clashes: "有争议"])
        #expect(tree.trunks.flatMap(Self.leaves).first { $0.id == spot.topic }?.facets == 2)
        try await Self.grow(library, spot)
        let page = try #require(try await library.pageToWrite(spot.topic))
        #expect(page.facets.map(\.name) == ["味道", "手法"] && page.verdict?.id == verdict && page.clashes?.id == clashes && page.myths == .init())
        #expect(page.verdict?.state == .may && page.verdict?.text.hasPrefix(Self.head) == true && page.own.isEmpty && !page.isPrivate)
    }

    @Test("引着的一句改了字，那一节跟着等着写、让它重写；别的节，还有头一个方面，只是可以改；头一个方面里有用户自己写的，不让改") func waits() async throws {
        let (library, spot, verdict, _) = try await Self.tree()
        #expect(try await library.pageToWrite(spot.topic) == nil)
        try await Write.change(library, .init(op: .edit, id: spot.warm, field: "text", text: "水温提高两三度"))
        let page = try #require(try await library.pageToWrite(spot.topic)), question = WriteQuestion(page, online: true, today: SettleWriteTests.today)
        #expect(try await Write.now(library, spot).waits == [verdict, spot.craft])
        #expect(question.wanted == ["F2"] && question.open == ["F1", "F2"] && page.verdict?.state == .must && page.clashes?.state == .may)
        #expect(page.facets[0].claims.first?.sources.isEmpty == false, "能改的一节，是谁说的也给它看")
        try await Write.change(library, .init(op: .create, to: spot.taste, text: "我一般冲 15 克。", kind: .paragraph))
        #expect(try await library.pageToWrite(spot.topic)?.facets.map(\.isOpen) == [false, true])
    }

    @Test("用不上了收掉：字没了、面还在，以后再有接着写进那一面；倒着退回来一样不差") func cleared() async throws {
        let (library, spot, _, clashes) = try await Self.tree(), before = try await KnowledgeTreeTests.snapshot(library)
        let turn = try await Write.settle(library, [.init(op: .clear, facet: clashes)], after: 1).turn
        let after = try await library.knowledgeTopic(spot.topic)
        #expect(!after.paragraphs.contains { $0.facet == clashes } && after.history.first?.text == "移除「有争议」一节")
        #expect(try await Write.now(library, spot).waits == [], "「味道」那一段还引着那一句，不用重写")
        #expect(try await library.withKnowledge { try $0.section("有争议", in: after, [:]) } == .init(id: clashes))
        #expect(try await Write.settle(library, [.init(op: .clear, facet: clashes)]).refused.isEmpty, "已经收掉的再收一回，什么都不变")
        try await Write.change(library, .init(op: .undo, turn: turn), after: 2)
        #expect(try await KnowledgeTreeTests.snapshot(library) == before)

        try await Write.settle(library, [.init(op: .clear, facet: clashes)], after: 3)
        let again: [Step] = [.init(op: .facet, topic: spot.topic, name: "有争议", ref: "$1"), .init(op: .write, facet: "$1", text: "又有一件[^\(spot.sour)]。")]
        #expect(try await Write.settle(library, again, after: 4).made["$1"] == clashes)
        #expect(try await Write.texts(library, spot, clashes) == ["又有一件[^\(spot.sour)]。"])
        let refused = try await Write.settle(library, [.init(op: .clear, facet: spot.taste)]).refused
        #expect(refused.first?.why == "这一面里还有说法", "装着说法的一面不能这么收")
    }

    @Test("只有「有争议」引着的一句，收掉以后重新轮到写；说了为什么不写的照它记") func uncited() async throws {
        let (library, spot, _, clashes) = try await Self.tree()
        try await Write.settle(library, [.init(op: .write, facet: spot.taste, text: "**先磨细。** 就这样。")])
        #expect(try await Write.now(library, spot).sour == "", "「有争议」还引着它")
        try await Write.settle(library, [.init(op: .clear, facet: clashes), .init(op: .unused, claim: spot.sour, why: "写清了")])
        #expect(try await Write.now(library, spot) == .init(waits: [], sour: "写清了", warm: ""))
    }

    @Test("用户删掉的一节不再写；用户改过的也不动，改过的「有争议」里引着的几句不用再讲") func owned() async throws {
        let (library, spot, verdict, clashes) = try await Self.tree()
        try await Write.change(library, .init(op: .remove, id: verdict))
        let paragraph = try #require(try await library.knowledgeTopic(spot.topic).paragraphs.first { $0.facet == clashes }?.id), mine = "我看先磨细[^\(spot.sour)]。"
        try await Write.change(library, .init(op: .edit, id: paragraph, field: "text", text: mine))
        try await Self.grow(library, spot)
        let page = try #require(try await library.pageToWrite(spot.topic))
        #expect(page.verdict == nil && page.clashes == nil && page.own == [mine] && page.facets.map(\.name) == ["味道", "手法"] && page.isPrivate)
        #expect(WriteQuestion(page, online: true, today: SettleWriteTests.today).asked("F1") == ["S2"], "用户那一段里引着的不用再讲")
        let refused = try await Write.settle(library, [.init(op: .facet, topic: spot.topic, name: "结论", ref: "$1", first: true)]).refused
        #expect(refused.first?.why == "「结论」用户已经删除")
    }

    @Test("用户把一节改了名，还是那一节；用户自己把一面叫成这个名字、里头装着说法的，就是普通的一面") func renamed() async throws {
        let (library, spot, verdict, _) = try await Self.tree()
        try await Write.change(library, .init(op: .edit, id: verdict, field: "name", text: "先看这几条"))
        try await Self.grow(library, spot)
        #expect(try await library.pageToWrite(spot.topic)?.verdict?.id == verdict)

        let (other, there) = try await Write.tree()
        try await Write.change(other, .init(op: .edit, id: there.craft, field: "name", text: "结论"))
        let page = try #require(try await other.pageToWrite(there.topic))
        #expect(page.facets.map(\.name) == ["味道", "结论"] && page.verdict == nil && page.clashes == .init())
        try await Write.change(library, .init(op: .move, ids: [spot.warm], to: verdict))
        #expect(try await library.withKnowledge { try $0.sections(of: spot.topic) }.values.sorted() == ["有争议"])
    }

    @Test("几面换先后：写到的在它们原来占的位置上换着坐，两节留在头尾；退得回来；不是这个主题里的不收") func order() async throws {
        let (library, spot, _, _) = try await Self.tree(), before = try await KnowledgeTreeTests.snapshot(library)
        let turn = try await Write.settle(library, [.init(op: .order, topic: spot.topic, facets: [spot.craft, spot.taste])], after: 1).turn
        #expect(try await Self.names(library, spot) == ["结论", "手法", "味道", "有争议"])
        try await Write.change(library, .init(op: .undo, turn: turn), after: 2)
        #expect(try await KnowledgeTreeTests.snapshot(library) == before)
        await #expect(throws: Rejection.self) {
            try await Write.settle(library, [.init(op: .order, topic: spot.topic, facets: [spot.taste, spot.taste])])
        }
    }

    @Test("更新记录：「结论」跟着别的面一起换的不另说，单独换的、头一回写出来的说一句") func records() async throws {
        let (library, spot, verdict, _) = try await Self.tree()
        func write(_ facet: String, _ text: String) -> Step { .init(op: .write, facet: facet, text: text) }
        let row = Self.head + "| 冲出来是酸的 | 水温提三度[^\(spot.warm)] | 要一杯杯试 |"
        try await Write.settle(library, [write(spot.taste, "先磨细一格[^\(spot.sour)]。"), write(verdict, row)], after: 1)
        try await Write.settle(library, [write(verdict, row.swapping("三度", "两度"))], after: 2)
        #expect(try await library.knowledgeTopic(spot.topic).history.prefix(2).map(\.text) == ["重写「结论」", "重写「味道」"])

        let (other, there) = try await Write.tree()
        try await Write.settle(other, [write(there.taste, "先磨细一格[^\(there.sour)]。"), .init(op: .facet, topic: there.topic, name: "结论", ref: "$1", first: true),
                                       write("$1", Self.head + "| 酸 | 磨细[^\(there.sour)] | 要试 |")], after: 1)
        #expect(try await other.knowledgeTopic(there.topic).history.first?.text == "写成「结论」的正文；重写「味道」")
    }

    // MARK: - 换成新写法

    @Test("从没定过结论的一页，写过的几面一起重写，早先的「要点」收掉；没什么可选的也开一面空的，下回只写动过的那一面") func whole() async throws {
        let (library, spot) = try await Write.tree()
        let old = try #require(try await Write.settle(library, [
            .init(op: .facet, topic: spot.topic, name: "要点", ref: "$1", first: true),
            .init(op: .write, facet: "$1", text: "- **两三度**｜水温提这么多[^\(spot.warm)]\n- **先磨细**｜酸的时候[^\(spot.warm)]"),
        ]).made["$1"])
        let page = try #require(try await library.pageToWrite(spot.topic)), question = WriteQuestion(page, online: false, today: SettleWriteTests.today)
        #expect(page.facets.map(\.name) == ["味道", "手法"] && question.wanted == ["F1", "F2"] && page.verdict == .init(state: .must) && page.old == old)
        #expect(!question.material.contains("要点"))

        let answer = "一句话：先磨细\n\nJ0\n没有\n\nF1\n**先磨细**\n- **磨细**：酸味就少了[^S1]\n\nF2\n**再提水温**\n- **水温**：提两三度[^S2]"
        let read = WriteReader(.read(answer, names: question.names), for: question, found: [:])
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        let steps = WriteSteps(read, for: question, today: SettleWriteTests.today).steps
        let reply = try #require(try await library.storeWritten(steps, asked: page, model: "编的模型"))
        #expect(reply.refused.isEmpty, "\(reply.refused)")
        let after = try await library.knowledgeTopic(spot.topic), verdict = try #require(after.facets.first { $0.name == "结论" }?.id)
        #expect(!after.paragraphs.contains { [old, verdict].contains($0.facet) } && after.paragraphs.count == 2)
        #expect(try await KnowledgeTreeTests.broken(library) == [])

        try await Self.grow(library, spot)
        let next = try #require(try await library.pageToWrite(spot.topic))
        #expect(next.facets.map(\.writes) == [true, false] && next.verdict == .init(id: verdict) && next.old == nil)
    }

    @Test("整页重写时，用户删掉的那一段不叫它再写") func dropped() async throws {
        let (library, spot) = try await Write.tree()
        let paragraph = try #require(try await library.knowledgeTopic(spot.topic).paragraphs.first { $0.facet == spot.craft }?.id)
        try await Write.change(library, .init(op: .remove, id: paragraph))
        let page = try #require(try await library.pageToWrite(spot.topic))
        #expect(page.facets.map(\.writes) == [true, false] && page.verdict?.state == .must)
    }
}
