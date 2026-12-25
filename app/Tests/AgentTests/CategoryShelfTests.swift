import Foundation
import Shared
import Testing
@testable import Agent

/// 停用分类（GitHub这条线第 17 张）：里面的搬到别的分类，名单里没有它、AI 不往里放；能启用、能撤销。项目、分类都是编的。
@Suite struct CategoryShelfTests {
    typealias Archive = GitHubArchiveTests

    private struct Desk {
        let agent: TestAgent
        let items: [Int64]
        /// 灯具（下面有台灯）、厨房
        let lamps: Int64, desk: Int64, kitchen: Int64
        var library: Library { agent.agent.library }

        func post(_ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply { try await agent.post(path, .object(body), origin: nil) }

        func names() async throws -> [String] { try await library.categories().categories.filter { $0.source == "github" }.map(\.name) }

        /// 每个分类里有哪几条
        func filed() throws -> [String: [Int64]] {
            try agent.rows("SELECT name, item_id FROM item_categories JOIN categories ON id = category_id ORDER BY item_id")
                .reduce(into: [:]) { all, row in all[row[0].text ?? "", default: []].append(row[1].integer ?? 0) }
        }

        func shelf() async throws -> [CategoryAPI.Shelved] {
            try WindowAPI.decoder.decode(CategoryAPI.Shelf.self, from: try await agent.get(CategoryAPI.shelf).data).shelved
        }
    }

    private func start() async throws -> Desk {
        let agent = try await TestAgent.start()
        let items = try await Archive.save(agent, 1...4), library = agent.agent.library
        let lamps = try await library.createCategory("灯具", for: "github").value.id
        let desk = try await library.createCategory("台灯", under: lamps).value.id
        let kitchen = try await library.createCategory("厨房", for: "github").value.id
        _ = try await library.setCategoryNote(lamps, to: "会亮的都算")
        for (ids, to) in [([items[0], items[1]], lamps), ([items[2]], desk), ([items[1]], kitchen)] {
            _ = try await library.file(.init(ids: ids, category: to, add: true))
        }
        return Desk(agent: agent, items: items, lamps: lamps, desk: desk, kitchen: kitchen)
    }

    @Test("停用：里面的一个不少搬到选的分类，子分类一起停；撤销照原样；启用放回原来的位置、说明还在，搬走的不回来") func shelves() async throws {
        let one = try await start(), items = one.items
        defer { one.agent.stop() }
        let names = try await one.names(), filed = try one.filed()
        #expect(names.suffix(3) == ["灯具", "台灯", "厨房"])

        let gone = try await one.post(CategoryAPI.shelve, ["id": .int(one.lamps), "to": .int(one.kitchen)])
        #expect(gone.status == 200 && Set(gone.body["items"].array?.compactMap(\.int) ?? []) == Set(items.prefix(3)), "\(gone.body)")
        #expect(try one.filed() == ["厨房": Array(items.prefix(3))], "防：停用一个分类，里面的项目丢了")
        #expect(try await one.names() == names.filter { $0 != "灯具" && $0 != "台灯" })
        let shelved = try #require(try await one.shelf().first)
        #expect(shelved.name == "灯具" && shelved.note == "会亮的都算" && shelved.children == ["台灯"] && shelved.source == "github")

        try await Archive.undo(one.agent, gone)
        #expect(try one.filed() == filed, "防：撤销以后厨房里多出原来没有的")
        #expect(try await one.names() == names)
        #expect(try await one.shelf().isEmpty)

        _ = try await one.post(CategoryAPI.shelve, ["id": .int(one.lamps), "to": .int(one.kitchen)])
        let again = try #require(try await one.shelf().first)
        let back = try await one.post(CategoryAPI.shelf, ["id": .int(again.id)])
        #expect(back.status == 200 && back.body["name"].string == "灯具" && back.body["note"].string == "会亮的都算", "\(back.body)")
        #expect(try await one.names() == names, "放回原来的位置，子分类也跟着")
        #expect(try one.filed() == ["厨房": Array(items.prefix(3))])
        #expect(try await one.shelf().isEmpty)
    }

    @Test("不选搬到哪就是尚未归类；AI 又提停用着的名字不再问；重名时启用不了、说清楚；搬到自己、别的来源的分类都不收") func refuses() async throws {
        let one = try await start()
        defer { one.agent.stop() }
        let shared = try await one.library.createCategory("旅行").value.id
        #expect(try await one.post(CategoryAPI.shelve, ["id": .int(one.lamps), "to": .int(one.desk)]).status == 404, "防：搬进跟着一起停的子分类，项目就没了")
        #expect(try await one.post(CategoryAPI.shelve, ["id": .int(one.lamps), "to": .int(shared)]).status == 409)
        #expect(try await one.shelf().isEmpty, "防：没停成却记了一份")

        #expect(try await one.post(CategoryAPI.shelve, ["id": .int(one.lamps)]).status == 200)
        #expect(try one.filed() == ["厨房": [one.items[1]]])
        try await one.library.noteProposals([], category: "灯具", item: one.items[3])
        #expect(try await one.library.tagProposals().isEmpty, "防：刚停用，AI 又来问要不要新建它")

        _ = try await one.library.createCategory("灯具", for: "github")
        let shelved = try #require(try await one.shelf().first)
        let clash = try await one.post(CategoryAPI.shelf, ["id": .int(shelved.id)])
        #expect(clash.status == 409 && clash.body["error"].string == "已有名为「灯具」的分类")
        #expect(try await one.shelf().count == 1, "没启用成，还在停用着的里")
        #expect(try await one.agent.post(CategoryAPI.shelve, .object(["id": .int(one.kitchen)]), origin: "chrome-extension://abc").status == 403)
    }
}
