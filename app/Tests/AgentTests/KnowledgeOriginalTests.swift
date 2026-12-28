import Foundation
import Testing
@testable import Agent

// 一条收藏的原文，长在树上的几句标在字上（知识库第 13 张）：标在哪几个字上、他那句站不站得住、原文改了删了怎么办。内容全是编的。
@Suite struct KnowledgeOriginalTests {
    typealias Write = KnowledgeWriteTests

    // MARK: - 分段、标在哪

    /// 标出来的几处各是哪几个字：照网页里数字的法子（UTF-16）取
    private static func words(_ blocks: [String], _ places: [Knowledge.Original.Place]) -> [String] {
        places.map { String(decoding: Array(blocks[$0.block].utf16)[$0.from..<$0.to], as: UTF16.self) }
    }

    @Test("分段：标题自己一段，空行隔开的各一段；代码块里的空行不分段，一行里开了又关的不吞掉后面的") func blocks() {
        let body = "第一段\n还是第一段\n\n\n```\npip install\n\nrun\n```\n后一段\n```一句命令```\n\n最后"
        let blocks = ["第一段\n还是第一段", "```\npip install\n\nrun\n```", "后一段", "```一句命令```", "最后"]
        #expect(OriginalText(title: "", quotable: body).blocks == blocks)
        #expect(OriginalText(title: "先磨细", quotable: "先磨细\n" + body).blocks == ["# 先磨细"] + blocks)
        #expect(OriginalText(title: "只有标题", quotable: "只有标题\n").blocks == ["# 只有标题"])
    }

    @Test("标在哪几个字上：表情算两个、标题前面添的「# 」算进去；一句跨两段的各段一处，叠着的几句合成一处；改过的找现在那句，没了的不标") func places() {
        let text = OriginalText(title: "🔥手冲发酸", quotable: "🔥手冲发酸\n💥先磨细一格，别的先别动。\n\n水温也要够：\n九十二度。")
        func found(_ quotes: Knowledge.Quote...) -> [String] { Self.words(text.blocks, text.places(quotes)) }
        func said(_ text: String) -> Knowledge.Quote { .init(text: text, state: .found) }
        #expect(found(said("手冲发酸")) == ["手冲发酸"])
        #expect(found(said("先磨细一格")) == ["先磨细一格"])
        #expect(found(said("九十二度"), said("先磨细一格")) == ["先磨细一格", "九十二度"], "照原文里的先后")
        #expect(found(said("别的先别动。水温也要够")) == ["别的先别动。", "水温也要够"])
        #expect(found(said("先磨细一格，别的"), said("别的先别动")) == ["先磨细一格，别的先别动"])
        #expect(found(.init(text: "九十度", state: .changed, now: "九十二度")) == ["九十二度"])
        #expect(found(.init(text: "先磨细一格", state: .missing), said("冷水泡一夜")) == [])
    }

    @Test("他那句站不站得住：查出来差在哪的照那个；没差的照树上那一句；说得相反的反过来看") func standing() {
        func seen(_ mark: Knowledge.Mark, _ relation: Knowledge.Relation, _ fault: Knowledge.Fault? = nil) -> Knowledge.Standing {
            .init(fault: fault, mark: mark, relation: relation)
        }
        #expect(Knowledge.Mark.allCases.map { seen($0, .same) } == [.confirmed, .single, .disputed, .wrong, .opinion])
        #expect(Knowledge.Mark.allCases.map { seen($0, .against) } == [.wrong, .disputed, .disputed, .confirmed, .disputed])
        #expect(Knowledge.Fault.allCases.map { seen(.confirmed, .adds, $0) } == [.missing, .wrong, .outdated])
    }

    // MARK: - 从库里拿

    private static func original(_ library: Library, _ id: String) async throws -> Knowledge.Original {
        try await library.knowledgeOriginal(source: "x", sourceId: id)
    }

    /// 小树、它的头一个主题，和撑着「手法」那一句的收藏：它拆成两份，各有两句长到树上、一句在待归类
    private static func tree() async throws -> (library: Library, spot: Write.Spot, id: String, warm: Knowledge.Support) {
        let (library, spot) = try await Write.tree()
        let warm = try #require(try await library.knowledgeTopic(spot.topic).claims.first { $0.id == spot.warm }?.supports.first)
        return (library, spot, String(warm.item.dropFirst(2)), warm)
    }

    @Test("只标长到树上的几句，待归类的不标；写着进了哪个主题的哪一面、为什么，和当时的原话；移出去的那一份不算") func grown() async throws {
        let (library, spot, id, warm) = try await Self.tree(), page = try await Self.original(library, id), blocks = try #require(page.text)
        #expect(page.item.key == warm.item && page.entries.count == 2 && page.entries.allSatisfy { $0.verdict == nil })
        #expect(page.notes.count == 4 && Set(page.notes.map(\.topic.id)).count == 2)
        #expect(page.notes.allSatisfy { Self.words(blocks, $0.at) == $0.quotes }, "\(page.notes.map { Self.words(blocks, $0.at) })")
        let note = try #require(page.notes.first { $0.claim == spot.warm })
        #expect(note.entry == warm.entry && note.facet == "手法" && note.topic == .init(id: spot.topic, name: "主题0"))
        #expect(note.mark == .single && note.quotes == warm.quotes.map(\.text) && note.text == warm.text)

        try await Write.change(library, .init(op: .remove, id: warm.entry))
        let left = try await Self.original(library, id)
        #expect(left.entries.count == 1 && left.notes.count == 2 && !left.notes.contains { $0.entry == warm.entry })
    }

    @Test("查出来差在哪的照那个写、理由用那一句；用户自己改了标记的写「手动标记」；总评写过的那份排头，收藏那头也看得到") func judged() async throws {
        let (library, spot, id, warm) = try await Self.tree()
        let other = try #require(try await Self.original(library, id).entries.first { $0.id != warm.entry })
        func grown() async throws -> String? { try await library.withKnowledge { try $0.grown(source: "x", sourceId: id).verdict } }
        #expect(try await grown() == nil)

        try await Write.settle(library, [.init(op: .remark, said: warm.claim, fault: .missing, why: "没说是浅烘的豆子")], entry: warm.entry)
        try await Write.settle(library, [.init(op: .review, text: "大体可信", why: "照着做没问题")], entry: other.id)
        try await Write.change(library, .init(op: .edit, id: spot.sour, field: "mark", text: "disputed"))

        let page = try await Self.original(library, id)
        #expect(page.entries.map(\.id) == [other.id, warm.entry] && page.entries.map(\.verdict) == ["大体可信", nil] && page.entries[0].why == "照着做没问题")
        #expect(try await grown() == "大体可信")
        func note(_ claim: String) throws -> [String] { try #require(page.notes.first { $0.claim == claim }.map { [$0.mark.rawValue, $0.why] }) }
        #expect(try note(spot.warm) == ["missing", "没说是浅烘的豆子"])
        #expect(try note(spot.sour) == ["disputed", "手动标记"])
    }

    @Test("同一条收藏拆出来的两份说的是同一回事：只标一处") func once() async throws {
        let (library, spot) = try await Write.tree(), pending = try await Write.another(library)
        try await Write.settle(library, [.init(op: .support, claim: spot.warm, said: pending.claims[1].id, relation: .same),
                                         .init(op: .support, claim: spot.warm, said: pending.claims[0].id, relation: .same)], entry: pending.entry)
        let page = try await Self.original(library, "401"), blocks = try #require(page.text)
        #expect(page.notes.map(\.claim) == [spot.warm])
        #expect(Self.words(blocks, page.notes[0].at) == ["又一篇 401：磨细一点酸味就少了", "又一篇 401：水温提两三度味道更厚"])
    }

    @Test("原文改了：改过几个字的标现在那句，没了的列在最后、留着当时的原话；彻底删掉的没有原文，几句都还在") func gone() async throws {
        let (library, _, id, warm) = try await Self.tree(), number = id.suffix(1)
        try await KnowledgeLibraryTests.keep(library, id, "先说水。第\(number)篇：水温提个两三度味道更厚。别的都不写了。", again: true)
        let page = try await Self.original(library, id), blocks = try #require(page.text)
        let words = page.notes.map { Self.words(blocks, $0.at) }
        #expect(words.map(\.count) == [1, 1, 0, 0] && words.prefix(2).allSatisfy { $0[0].hasPrefix("第\(number)篇：水温提个两三度") }, "\(words)")
        #expect(page.notes.map(\.quotes) == [1, 1, 0, 0].map { ["第\(number)篇：" + KnowledgeTreeTests.lines[$0]] })

        let item = try #require(page.item.id)
        _ = try await library.trash(.init(ids: [item], trashed: true))
        #expect(try await Self.original(library, id).text == blocks, "在废纸篓里的照样看得到")
        _ = try await library.purge(.init(ids: [item]))
        let left = try await Self.original(library, id)
        #expect(left.item.key == warm.item && left.item.state == .deleted && left.text == nil && left.notes.count == 4)
        #expect(left.notes.allSatisfy { $0.at.isEmpty && $0.quotes.count == 1 })
    }

    @Test("还没拆过的给得出原文；没有这条收藏的报清楚；带 Origin 的不收") func routes() async throws {
        let library = try KnowledgeLibraryTests.library()
        try await KnowledgeLibraryTests.keep(library, "501", "没拆过的一条。")
        let page = try await Self.original(library, "501")
        #expect(page.text?.contains { $0.contains("没拆过的一条。") } == true && page.entries.isEmpty && page.notes.isEmpty)
        await #expect(throws: Rejection.self) { try await Self.original(library, "999") }

        let agent = try await TestAgent.start()
        #expect(try await agent.get("/v1/knowledge/original?key=x/999").status == 404)
        #expect(try await agent.get("/v1/knowledge/original?key=x").status == 400)
        #expect(try await agent.get("/v1/knowledge/original?key=x/999", origin: TestAgent.pluginOrigin).status == 403)
        agent.stop()
    }
}
