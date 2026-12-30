import Foundation
import Shared
import Testing
@testable import Agent

// 「知识点」不单独列一页（知识库第 23 张）：拆出来的话都长在知识树上。窗口照这里带的记号决定列不列、点了去哪；
// 一条收藏拆出的每一句都从收藏那头找得到，没上树的写着为什么。内容全是编的。
@Suite struct KnowledgeOnTreeTests {
    typealias Write = KnowledgeWriteTests

    private static let points = "d0000000001"

    private static func grown(_ library: Library, _ key: String) async throws -> Knowledge.ItemEntries {
        try await library.withKnowledge { try $0.grown(source: "x", sourceId: String(key.dropFirst(2))) }
    }

    // MARK: - 列不列、叫什么

    /// 同一份知识点从各处取出来，带不带「长在树上」：方向名单、它的列表、它自己、那条收藏、主题里的来源、原文、搜到的
    private static func told(_ agent: TestAgent, _ topic: String) async throws -> [Bool] {
        let library = agent.agent.library
        let support = try #require(try await library.knowledgeTopic(topic).claims.first?.supports.first)
        let listed = try await library.withKnowledge { try $0.entries(direction: Self.points, offset: 0, limit: 5) }
        let found = try #require(try await KnowledgeFindTests.find(agent, "咖啡豆磨细").entries.first { $0.id == support.entry })
        let source = String(support.item.dropFirst(2))
        return [
            try #require(try await library.knowledgeDirections().directions.first { $0.id == Self.points }).onTree, listed.direction.onTree,
            try await library.knowledgeEntry(support.entry).direction.onTree, try await grown(library, support.item).entries.first?.direction.onTree,
            support.onTree, try await library.knowledgeOriginal(source: "x", sourceId: source).entries.first?.onTree, found.direction.onTree,
        ].map { $0 == true }
    }

    @Test("自带的知识点：从哪一处取都带着「长在知识树上」，窗口里叫「长到知识树」；别的方向不带。沉淀关了就都不带，照旧单独列") func marked() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let library = agent.agent.library, topic = try await KnowledgeFindFixtures.build(library, [KnowledgeFindFixtures.subjects[0]])[0]
        #expect(try await Self.told(agent, topic) == Array(repeating: true, count: 7))
        let all = try await library.knowledgeDirections().directions
        #expect(all.filter { $0.onTree == true }.map(\.id) == [Self.points] && all.compactMap(\.label) == ["长到知识树"], "写作方法也沉淀，它有自己的一页")
        #expect(all.first?.name == "知识点", "拼给 AI 的说明里还是原来的名字")

        try await Write.change(library, .init(op: .edit, id: Self.points, field: "name", text: "笔记"))
        #expect(try await library.knowledgeDirections().directions.compactMap(\.label).isEmpty, "用户自己起了名字的照他的")
        #expect(try await Self.told(agent, topic) == Array(repeating: true, count: 7))

        try await Write.change(library, .init(op: .edit, id: Self.points, field: "settles", on: false))
        #expect(try await Self.told(agent, topic) == Array(repeating: false, count: 7), "不往树上长了，拆出来的得有地方看")
    }

    // MARK: - 每一句都在

    @Test("一条收藏拆出的每一句都在：长上去的写着哪个主题、站不站得住；待归类的写着哪一格；没上树的写着为什么，自己移除的不写；等着归的也在")
    func everySaying() async throws {
        let (library, spot) = try await Write.tree(), pending = try await Write.another(library), said = pending.claims.map(\.id)
        func says() async throws -> [Knowledge.ItemEntries.Say] { try #require(try await Self.grown(library, pending.item.key).says) }
        let fresh = try await says()
        #expect(fresh.map(\.id) == said && fresh.allSatisfy { $0.state == .pending && $0.topic == nil && $0.why == nil })

        try await Write.settle(library, [.init(op: .support, claim: spot.warm, said: said[0], relation: .same),
                                         .init(op: .remark, said: said[0], fault: .missing, why: "没说是浅烘的豆子"),
                                         .init(op: .wait, claims: [said[1]], name: "滤纸要不要冲", why: "放不准"),
                                         .init(op: .skip, claims: [said[2]], why: "谁都知道")], entry: pending.entry)
        let page = try await Self.grown(library, pending.item.key), now = try await says()
        #expect(now.map(\.id) == said && now.map(\.state) == [.settled, .waiting, .skipped], "\(now)")
        #expect(now[0].topic == spot.topic && now[0].mark == .missing && now.dropFirst().allSatisfy { $0.topic == nil && $0.mark == nil })
        #expect(now[1].waiting != nil && now[2].why == "谁都知道" && now.prefix(2).allSatisfy { $0.why == nil })
        #expect(page.topics.map(\.id) == [spot.topic] && page.topics[0].claims == 1 && page.waiting == 1)

        // 用户在主题页上删了那一句、在待归类里点了「不归类」：都还在，没有写谁的理由
        try await Write.change(library, .init(op: .remove, id: spot.warm))
        try await Write.change(library, .init(op: .remove, id: said[1]))
        let left = try await says()
        #expect(left.map(\.id) == said && left.map(\.state) == [.skipped, .skipped, .skipped] && left.map(\.why) == [nil, nil, "谁都知道"], "\(left)")

        try await Write.change(library, .init(op: .remove, id: pending.entry))
        #expect(try await Self.grown(library, pending.item.key).says == nil, "整份移出知识库了")
    }

    @Test("没上树的一句放回去：放进一个主题，没起过名字的进「基本情况」；AI 说不要的、自己移除的都行，撤得回来；还在树上的不放两回") func putBack() async throws {
        let (library, spot) = try await Write.tree(), pending = try await Write.another(library), said = pending.claims.map(\.id)
        func says() async throws -> [Knowledge.ItemEntries.Say] { try #require(try await Self.grown(library, pending.item.key).says) }
        try await Write.settle(library, [.init(op: .support, claim: spot.warm, said: said[0], relation: .same),
                                         .init(op: .wait, claims: [said[1]], name: "滤纸要不要冲", why: "放不准"),
                                         .init(op: .skip, claims: [said[2]], why: "谁都知道")], entry: pending.entry)
        try await Write.change(library, .init(op: .remove, id: spot.warm))
        try await Write.change(library, .init(op: .remove, id: said[1]))
        let before = try await KnowledgeTreeTests.snapshot(library), old = Set(try await library.knowledgeTopic(spot.topic).claims.map(\.id))
        var turns: [String] = []
        for one in said { turns.append(try await KnowledgeTreeTests.change(library, .init(op: .place, id: one, to: spot.topic)).turn) }
        let page = try await library.knowledgeTopic(spot.topic), back = page.claims.filter { !old.contains($0.id) }
        #expect(try await says().allSatisfy { $0.state == .settled && $0.topic == spot.topic })
        #expect(back.count == 3 && Set(back.map(\.facet)) == Set(page.facets.filter { $0.name == "基本情况" }.map(\.id)), "\(page.facets)")
        await #expect(performing: { try await Write.change(library, .init(op: .place, id: said[0], to: spot.topic)) },
                      throws: { ($0 as? Rejection)?.status == 409 })
        for turn in turns.reversed() { try await Write.change(library, .init(op: .undo, turn: turn)) }
        #expect(try await KnowledgeTreeTests.snapshot(library) == before)
        #expect(try await KnowledgeTreeTests.broken(library).isEmpty)
    }

    @Test("整棵小树：每条收藏那里数得到的句子，和存进去的一句不差；长在哪个主题、几句，和主题那头对得上") func nothingLost() async throws {
        let library = try await KnowledgeTreeTests.tree()
        for item in 1...3 {
            let page = try await Self.grown(library, "x/20\(item)"), says = try #require(page.says)
            #expect(says.count == 6 && says.count { $0.state == .settled } == 4 && says.count { $0.state == .waiting } == 2)
            let grown = Dictionary(grouping: says.compactMap(\.topic)) { $0 }.mapValues(\.count)
            #expect(grown == Dictionary(uniqueKeysWithValues: page.topics.map { ($0.id, $0.claims) }))
            for topic in page.topics {
                let there = try await library.knowledgeTopic(topic.id).claims.flatMap(\.supports).filter { $0.item == "x/20\(item)" }.map(\.claim)
                #expect(Set(there) == Set(says.filter { $0.topic == topic.id }.map(\.id)), "从收藏这头点过去，那一页上得有这一句")
            }
        }
    }

    @Test("不沉淀的方向拆出的话不算没上树：它们不等着长上去，在自己那一页") func settlesOff() async throws {
        let library = try KnowledgeLibraryTests.library(), key = try await KnowledgeLibraryTests.keep(library, "101", KnowledgeLibraryTests.text)
        try await Write.change(library, .init(op: .edit, id: Self.points, field: "settles", on: false))
        _ = try await library.storeSplit(try await KnowledgeLibraryTests.split(library, key))
        let page = try await Self.grown(library, key)
        #expect(page.entries.count == 1 && page.entries[0].direction.onTree == nil && page.says == nil)
    }
}
