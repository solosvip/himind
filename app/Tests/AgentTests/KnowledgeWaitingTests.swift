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
}
