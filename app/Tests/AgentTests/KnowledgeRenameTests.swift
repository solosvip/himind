import Foundation
import Testing
@testable import Agent

// 用户给主干、分支改名：树上、分支页、交给 AI 归类的那棵树都是新名字，AI 再来不改回去，撤得回来。内容全是编的。
@Suite struct KnowledgeRenameTests {
    /// 三处各写着什么名字：整棵树上、它那一页上、交给 AI 归类的树里
    private static func names(_ library: Library, _ id: String) async throws -> [String] {
        try await library.withKnowledge { store in
            let trunks = try store.tree(.gmt, now: TestAgent.now).trunks, given = try store.ground().trunks
            let shown = (trunks + trunks.flatMap { $0.children ?? [] }).first { $0.id == id }?.name
            let told = (given + given.flatMap(\.below)).first { $0.id == id }?.name
            return [shown ?? "", try store.branch(id, rows: 1).node.name, told ?? ""]
        }
    }

    @Test("主干、分支改了名：三处一起换，别的分支不动；撤回换回原来的（防：模型起错的名字没地方改；改了 AI 还照旧名字归）") func renames() async throws {
        let library = try await KnowledgeTreeTests.tree()
        let (trunk, branch) = try await library.withKnowledge { store in
            let trunk = try #require(try store.ground().trunks.first), branch = try #require(trunk.below.first)
            return (trunk, branch)
        }
        for (id, was) in [(trunk.id, trunk.name), (branch.id, branch.name)] {
            #expect(try await Self.names(library, id) == [was, was, was])
            let done = try await KnowledgeTreeTests.change(library, .init(op: .edit, id: id, field: "name", text: "  换个名字 "))
            #expect(try await Self.names(library, id) == Array(repeating: "换个名字", count: 3))
            _ = try await KnowledgeTreeTests.change(library, .init(op: .undo, turn: done.turn))
            #expect(try await Self.names(library, id) == [was, was, was])
        }
        await #expect(throws: Rejection.self, "名字不能空着") {
            _ = try await KnowledgeTreeTests.change(library, .init(op: .edit, id: trunk.id, field: "name", text: " "))
        }
    }
}
