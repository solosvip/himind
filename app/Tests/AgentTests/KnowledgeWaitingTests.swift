import Foundation
import Shared
import Testing
@testable import Agent

// 待归类的一格写着「像树上哪几处」：可能是主题，也可能是主干、分支。不说清是哪一层，页面就分不出能不能直接归进去，
// 点它也不知道该开哪一页（2026-12-24 拿真模型走一回看出来的：主干当成主题，点开是「找不到这个主题」）。内容全是编的。
@Suite struct KnowledgeWaitingTests {
    @Test("像主题、像分支、像主干的，各写明是哪一层") func layers() async throws {
        let library = try await KnowledgeTreeTests.tree(), ids = try await KnowledgeTreeTests.ids(library)
        let topic = try #require(ids["topic"]?.first), branch = try #require(ids["branch"]?.first), trunk = try #require(ids["trunk"]?.first)
        let cell = try #require(try await library.withKnowledge { try $0.waiting(offset: 0, limit: 1) }.rows.first), said = try #require(cell.claims.first)
        let settle = Knowledge.Settle(entry: said.rest.entry.id, model: "编的模型", ops: [
            .init(op: .wait, claims: [said.first.id], near: [topic, branch, trunk], name: "滤杯怎么选", why: "只有这一句"),
        ])
        _ = try await library.withKnowledge { try $0.settle(settle, at: TestAgent.now) }

        let rows = try await library.withKnowledge { try $0.waiting(offset: 0, limit: 50) }.rows
        let near = try #require(rows.first { $0.name == "滤杯怎么选" }).near
        #expect(near.map(\.first.id) == [topic, branch, trunk])
        #expect(near.map(\.rest.kind) == [.topic, .branch, .trunk])
        #expect(near.map(\.first.path.count) == [2, 1, 0], "上面几层的名字，不含它自己")
    }

    /// 不问 AI，直接开一页没上树的：想归在 wants 下面，上面 count 句
    private static func loose(_ library: Library, _ name: String, what: String, wants: String, _ count: Int = 3) async throws {
        _ = try await library.withKnowledge { store in
            try store.turn(.ai, at: TestAgent.now) { turn in
                let page = try turn.grow(.topic, under: nil, name: name), facet = try turn.grow(.facet, under: page, name: "概况")
                try turn.update(.nodes, page, ["what": .text(what), "wants": .text(wants)])
                for index in 1...count {
                    let claim = KnowledgeID.new(.claim)
                    try turn.insert(.claims, ["id": .text(claim), "text": .text("\(name)的第 \(index) 件事"), "kind": .text(Knowledge.Kind.fact.rawValue),
                                              "mark": .text(Knowledge.Mark.single.rawValue), "why": .text(""), "checked": .text("[]"),
                                              "updated_at": .text(turn.stamp)])
                    _ = try turn.put(claim, in: facet)
                }
            }.id
        }
    }

    @Test("没地方放的一摞，旁边写树上最像的那几个主题在哪；没开语义搜索的不写；只有两句的页不列") func nearest() async throws {
        typealias Meaning = KnowledgeFindMeaningTests
        let ready = try await SemanticSearchTests.Ready.start(concepts: Meaning.concepts)
        defer { ready.stop() }
        let library = ready.agent.agent.library, finder = ready.agent.agent.knowledgeFinder
        let ids = try await KnowledgeFindFixtures.build(library, Meaning.subjects)
        try await Self.loose(library, "两个轮子怎么养", what: "单车平时怎么擦", wants: "家务")
        try await Self.loose(library, "链条油", what: "单车用的油", wants: "家务")
        try await Self.loose(library, "车铃", what: "单车上的铃", wants: "家务", 2)
        await Meaning.filled(finder)
        let stack = try #require(try await finder.waiting(offset: 0, limit: 50).stacks.first)
        #expect(stack.name == "家务" && Set(stack.pages.map(\.name)) == ["两个轮子怎么养", "链条油"], "\(stack)")
        let path = try await library.withKnowledge { try $0.shape.path(to: ids[1]) }
        #expect(stack.near?.id == (path.count > 1 && path[1].kind == .branch ? path[1].id : path[0].id), "\(String(describing: stack.near))")
        #expect(try await library.withKnowledge { try $0.waiting(offset: 0, limit: 50) }.stacks.first?.near == nil)
        #expect(try await finder.waiting(offset: 1, limit: 50).stacks.isEmpty, "只在头一截里给")
    }
}
