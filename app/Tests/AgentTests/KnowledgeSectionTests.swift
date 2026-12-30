import Foundation
import Testing
@testable import Agent

// 「要点」「有争议」两节在库里怎么样（知识库第 12 张）：不算一个方面，AI 写的换得了、收得掉，用户改过、删过的不再写。内容全是编的。
@Suite struct KnowledgeSectionTests {
    typealias Step = Knowledge.Settle.Step
    typealias Write = KnowledgeWriteTests

    /// 小树里的头一个主题，写上两节：「要点」引着「手法」那一句，「有争议」引着「味道」那一句
    static func tree() async throws -> (library: Library, spot: Write.Spot, points: String, clashes: String) {
        let (library, spot) = try await Write.tree()
        let made = try await Write.settle(library, [
            .init(op: .facet, topic: spot.topic, name: "要点", ref: "$1", first: true), .init(op: .facet, topic: spot.topic, name: "有争议", ref: "$2"),
            .init(op: .write, facet: spot.taste, text: "**先磨细。** 酸味就少了[^\(spot.sour)]。"),
            .init(op: .write, facet: "$1", text: "- **两三度**｜水温提这么多[^\(spot.warm)]\n- **先磨细**｜酸的时候[^\(spot.warm)]"),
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
        let (library, spot, points, clashes) = try await Self.tree()
        #expect(try await Self.names(library, spot) == ["要点", "味道", "手法", "有争议"])
        let (ground, tree, sections) = try await library.withKnowledge { store in
            (try store.ground(), try store.tree(.gmt, now: TestAgent.now), try store.sections(of: spot.topic))
        }
        #expect(ground.topics.first { $0.id == spot.topic }?.facets.map(\.name) == ["味道", "手法"] && sections == [points: "要点", clashes: "有争议"])
        #expect(tree.trunks.flatMap(Self.leaves).first { $0.id == spot.topic }?.facets == 2)
        try await Self.grow(library, spot)
        let page = try #require(try await library.pageToWrite(spot.topic))
        #expect(page.facets.map(\.name) == ["味道", "手法"] && page.points?.id == points && page.clashes?.id == clashes)
        #expect(page.points?.state == .may && page.points?.text.hasPrefix("- **两三度**") == true && page.own.isEmpty && !page.isPrivate)
    }

    @Test("引着的一句改了字，那一节跟着等着写、让它重写；别的节，还有头一个方面，只是可以改；头一个方面里有用户自己写的，不让改") func waits() async throws {
        let (library, spot, points, _) = try await Self.tree()
        #expect(try await library.pageToWrite(spot.topic) == nil)
        try await Write.change(library, .init(op: .edit, id: spot.warm, field: "text", text: "水温提高两三度"))
        let page = try #require(try await library.pageToWrite(spot.topic)), question = WriteQuestion(page, online: true, today: SettleWriteTests.today)
        #expect(try await Write.now(library, spot).waits == [points, spot.craft])
        #expect(question.wanted == ["F2"] && question.open == ["F1", "F2"] && page.points?.state == .must && page.clashes?.state == .may)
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
        let (library, spot, points, clashes) = try await Self.tree()
        try await Write.change(library, .init(op: .remove, id: points))
        let paragraph = try #require(try await library.knowledgeTopic(spot.topic).paragraphs.first { $0.facet == clashes }?.id), mine = "我看先磨细[^\(spot.sour)]。"
        try await Write.change(library, .init(op: .edit, id: paragraph, field: "text", text: mine))
        try await Self.grow(library, spot)
        let page = try #require(try await library.pageToWrite(spot.topic))
        #expect(page.points == nil && page.clashes == nil && page.own == [mine] && page.facets.map(\.name) == ["味道", "手法"] && page.isPrivate)
        #expect(WriteQuestion(page, online: true, today: SettleWriteTests.today).asked("F1") == ["S2"], "用户那一段里引着的不用再讲")
        let refused = try await Write.settle(library, [.init(op: .facet, topic: spot.topic, name: "要点", ref: "$1", first: true)]).refused
        #expect(refused.first?.why == "「要点」用户已经删除")
    }

    @Test("用户把一节改了名，还是那一节；用户自己把一面叫成这个名字、里头装着说法的，就是普通的一面") func renamed() async throws {
        let (library, spot, points, _) = try await Self.tree()
        try await Write.change(library, .init(op: .edit, id: points, field: "name", text: "先看这几个数"))
        try await Self.grow(library, spot)
        #expect(try await library.pageToWrite(spot.topic)?.points?.id == points)

        let (other, there) = try await Write.tree()
        try await Write.change(other, .init(op: .edit, id: there.craft, field: "name", text: "要点"))
        let page = try #require(try await other.pageToWrite(there.topic))
        #expect(page.facets.map(\.name) == ["味道", "要点"] && page.points == nil && page.clashes == .init())
        try await Write.change(library, .init(op: .move, ids: [spot.warm], to: points))
        #expect(try await library.withKnowledge { try $0.sections(of: spot.topic) }.values.sorted() == ["有争议"])
    }

    @Test("几面换先后：写到的在它们原来占的位置上换着坐，两节留在头尾；退得回来；不是这个主题里的不收") func order() async throws {
        let (library, spot, _, _) = try await Self.tree(), before = try await KnowledgeTreeTests.snapshot(library)
        let turn = try await Write.settle(library, [.init(op: .order, topic: spot.topic, facets: [spot.craft, spot.taste])], after: 1).turn
        #expect(try await Self.names(library, spot) == ["要点", "手法", "味道", "有争议"])
        try await Write.change(library, .init(op: .undo, turn: turn), after: 2)
        #expect(try await KnowledgeTreeTests.snapshot(library) == before)
        await #expect(throws: Rejection.self) {
            try await Write.settle(library, [.init(op: .order, topic: spot.topic, facets: [spot.taste, spot.taste])])
        }
    }

    @Test("更新记录：「要点」跟着别的面一起换的不另说，单独换的说一句") func records() async throws {
        let (library, spot, points, _) = try await Self.tree()
        func write(_ facet: String, _ text: String) -> Step { .init(op: .write, facet: facet, text: text) }
        let cell = "- **三度**｜水温提这么多[^\(spot.warm)]\n- **磨细**｜酸的时候[^\(spot.warm)]"
        try await Write.settle(library, [write(spot.taste, "先磨细一格[^\(spot.sour)]。"), write(points, cell)], after: 1)
        try await Write.settle(library, [write(points, cell.swapping("三度", "两度"))], after: 2)
        #expect(try await library.knowledgeTopic(spot.topic).history.prefix(2).map(\.text) == ["重写「要点」", "重写「味道」"])
    }
}
