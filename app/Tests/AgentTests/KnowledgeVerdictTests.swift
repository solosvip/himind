import Foundation
import Testing
@testable import Agent

// 查证以后多记的两样（知识库第 11 张）：收藏里原来那句差在哪、这条收藏能信多少。记得进、页上看得到、撤得掉；以前自己给自己作证的几句改回「单一来源」。内容全是编的。
@Suite struct KnowledgeVerdictTests {
    typealias Step = Knowledge.Settle.Step
    typealias Write = KnowledgeWriteTests

    /// 撑着这一句的头一处
    private static func support(_ library: Library, _ topic: String, _ claim: String) async throws -> Knowledge.Support {
        try #require(try await library.knowledgeTopic(topic).claims.first { $0.id == claim }?.supports.first)
    }

    private static func waiting(_ library: Library) async throws -> [String] { try await library.withKnowledge { try $0.unwritten(limit: 50) } }

    @Test("原来那句差在哪、整条的总评：记在那一处、那条收藏上，主题页看得到；不算动了正文；又查一回照新的；一回回撤回去") func kept() async throws {
        let (library, spot) = try await Write.tree()
        let one = try await Self.support(library, spot.topic, spot.warm)
        let before = try await KnowledgeTreeTests.snapshot(library), waits = try await Self.waiting(library)
        #expect(one.fault == nil && one.note == nil)
        #expect(try await library.knowledgeTopic(spot.topic).verdicts == nil, "没查证过的不写")

        func settle(_ steps: [Step]) async throws -> String {
            let reply = try await Write.settle(library, steps, entry: one.entry)
            #expect(reply.refused.isEmpty, "\(reply.refused)")
            return reply.turn
        }
        let first = try await settle([.init(op: .remark, said: one.claim, fault: .missing, why: "没说是浅烘的豆子"),
                                      .init(op: .review, text: "大体可信", why: "水温那句照着做没问题")])
        let shown = try await Self.support(library, spot.topic, spot.warm), page = try await library.knowledgeTopic(spot.topic)
        #expect(shown.fault == .missing && shown.note == "没说是浅烘的豆子")
        #expect(page.verdicts == [.init(item: one.item, entry: one.entry, text: "大体可信", why: "水温那句照着做没问题")], "\(page.verdicts ?? [])")
        #expect(try await Self.waiting(library) == waits, "只多了两笔记录，正文不用重写")

        let second = try await settle([.init(op: .remark, said: one.claim, why: "对得上了"), .init(op: .review, text: "可信")])
        let cleared = try await Self.support(library, spot.topic, spot.warm)
        #expect(cleared.fault == nil && cleared.note == nil)
        #expect(try await library.knowledgeTopic(spot.topic).verdicts?.map { [$0.text, $0.why] } == [["可信", ""]])

        for turn in [second, first] { try await Write.change(library, .init(op: .undo, turn: turn)) }
        #expect(try await KnowledgeTreeTests.snapshot(library) == before)
    }

    @Test("先撤早的那一回：后来又查过的不拦着，也不丢；说法没长到树上的那一步不做，别的照做；写正文的一回里不收总评") func corners() async throws {
        let (library, spot) = try await Write.tree()
        let one = try await Self.support(library, spot.topic, spot.warm)
        let first = try await Write.settle(library, [.init(op: .remark, said: one.claim, fault: .wrong, why: "说反了"), .init(op: .review, text: "别照做")],
                                           entry: one.entry)
        try await Write.settle(library, [.init(op: .remark, said: one.claim, fault: .outdated, why: "新的说明书改了"), .init(op: .review, text: "旧了")],
                               entry: one.entry)
        try await Write.change(library, .init(op: .undo, turn: first.turn))
        let left = try await Self.support(library, spot.topic, spot.warm)
        #expect(left.fault == .outdated && left.note == "新的说明书改了")
        #expect(try await library.knowledgeTopic(spot.topic).verdicts?.map(\.text) == ["旧了"])

        let pending = try await Write.another(library)
        let reply = try await Write.settle(library, [.init(op: .remark, said: pending.claims[0].id, fault: .wrong, why: "说反了"),
                                                     .init(op: .line, topic: spot.topic, text: "先磨细一格")], entry: pending.entry)
        #expect(reply.refused.map(\.at) == [0] && reply.refused.first?.why == "这句说法没有归入知识树")
        await #expect(throws: Rejection.self) { try await Write.settle(library, [.init(op: .review, text: "可信")]) }
    }

    @Test("几条收藏的总评：照头一回用到它的先后；移出知识库的不列") func order() async throws {
        let (library, spot) = try await Write.tree()
        let one = try await Self.support(library, spot.topic, spot.warm), other = try await Write.another(library)
        try await Write.settle(library, [.init(op: .support, claim: spot.warm, said: other.claims[1].id, relation: .same), .init(op: .review, text: "单一来源")],
                               entry: other.entry, after: 1)
        try await Write.settle(library, [.init(op: .review, text: "可信")], entry: one.entry, after: 2)
        #expect(try await library.knowledgeTopic(spot.topic).verdicts?.map(\.entry) == [one.entry, other.entry])
        try await Write.change(library, .init(op: .remove, id: one.entry))
        #expect(try await library.knowledgeTopic(spot.topic).verdicts?.map(\.text) == ["单一来源"])
    }

    @Test("没说凭什么的，「为什么」写是谁说的：转述来的写原来说的那位，不写转述的人；没写清转述谁的，写这条收藏的作者") func teller() async throws {
        let (library, spot) = try await Write.tree(), pending = try await Write.another(library), said = pending.claims.map(\.id)
        try await library.withKnowledge { store in
            for (id, who) in zip(said, ["老周", "Zhou", nil]) {
                try store.database.execute("UPDATE kb_sayings SET origin = 'relayed', who = ? WHERE id = ?", [who.map(SQLite.Value.text) ?? .null, .text(id)])
            }
        }
        let steps = said.enumerated().map { Step(op: .claim, facet: spot.taste, said: $1, kind: $0 == 1 ? .opinion : .method, ref: "$\($0)") }
        let made = try await Write.settle(library, steps, entry: pending.entry).made, claims = try await library.knowledgeTopic(spot.topic).claims
        let why = said.indices.map { index in claims.first { $0.id == made["$\(index)"] }?.why }
        #expect(why == ["仅老周一处来源", "个人观点，出自 Zhou，tester 转述", "仅 tester 一处来源"], "\(why)")
    }

    // MARK: - 以前自己给自己作证的

    /// 几句 AI 都标着已证实：只有一个人、两个人、查过网页、用户改成了有争议
    private static func proved() async throws -> (library: Library, claims: [String: String], topic: String) {
        let library = try await KnowledgeTreeTests.tree(), pending = try await Write.another(library)
        let trunk = try #require(try await KnowledgeTreeTests.ids(library)["trunk"]?.first)
        let checked = [Knowledge.Check(url: "https://example.org/manual", says: "说明书也这么写", on: "2026-11-10")]
        var ops: [Step] = [.init(op: .topic, to: trunk, name: "以前查过的", ref: "$t"), .init(op: .facet, topic: "$t", name: "几句", ref: "$f")]
        for (name, page) in [("一个人", nil), ("两个人", nil), ("查过网页", checked), ("自己标的", nil)] as [(String, [Knowledge.Check]?)] {
            ops.append(.init(op: .claim, facet: "$f", text: name, kind: .method, mark: .confirmed, why: "它就是原始出处", checked: page ?? checked, ref: "$" + name))
        }
        ops += [.init(op: .support, claim: "$一个人", said: pending.claims[0].id, relation: .same),
                .init(op: .support, claim: "$两个人", said: pending.claims[1].id, relation: .same)]
        let made = try await Write.settle(library, ops, entry: pending.entry).made
        var claims: [String: String] = [:]
        for name in ["一个人", "两个人", "查过网页", "自己标的"] { claims[name] = try #require(made["$" + name]) }
        let more = try await Write.another(library, "402")
        try await Write.settle(library, [.init(op: .support, claim: claims["两个人"], said: more.claims[1].id, relation: .same),
                                         .init(op: .support, claim: claims["自己标的"], said: more.claims[0].id, relation: .same)], entry: more.entry)
        try await Write.change(library, .init(op: .edit, id: claims["自己标的"], field: "mark", text: "disputed"))
        let topic = try #require(made["$t"]), both = more.claims[1].id
        try await library.withKnowledge { [claims] store in
            // 那时候没有「得有一处网页」这条规矩，记下的就是空的；另一处写成转述别人的，凑成两个人
            for name in ["一个人", "两个人", "自己标的"] {
                try store.database.execute("UPDATE kb_claims SET checked = '[]' WHERE id = ?", [claims[name].map(SQLite.Value.text) ?? .null])
            }
            try store.database.execute("UPDATE kb_sayings SET origin = 'relayed', who = '老周' WHERE id = ?", [.text(both)])
            try store.database.execute("UPDATE kb_sources SET origin = 'relayed', who = '老周' WHERE saying = ?", [.text(both)])
        }
        return (library, claims, topic)
    }

    private static func marks(_ library: Library, _ topic: String) async throws -> [String: Knowledge.Mark] {
        Dictionary(uniqueKeysWithValues: try await library.knowledgeTopic(topic).claims.map { ($0.text, $0.mark) })
    }

    @Test("升级上来：一处网页没查过、又只有一个人说的「已证实」改成单一来源，记成一回、撤得掉；两个人的、查过的、用户自己标的不动；只做一回") func ownWord() async throws {
        let (library, claims, topic) = try await Self.proved()
        let all = ["一个人": Knowledge.Mark.confirmed, "两个人": .confirmed, "查过网页": .confirmed, "自己标的": .disputed]
        #expect(try await Self.marks(library, topic) == all)
        func look() async throws { try await library.withKnowledge { try $0.unproveOwnWord(at: TestAgent.now.addingTimeInterval(600)) } }
        try await look()
        #expect(try await Self.marks(library, topic) == all, "没有升级留下的那一笔，不动")

        try await library.withKnowledge { try $0.database.execute("INSERT INTO settings (key, value) VALUES (?, 'waiting')", [.text(KnowledgeStore.ownWord)]) }
        let waits = try await Self.waiting(library)
        try await look()
        var fixed = all
        fixed["一个人"] = .single
        #expect(try await Self.marks(library, topic) == fixed)
        #expect(try await Self.waiting(library) == waits, "不为它重写正文")
        let row = try #require(try await library.withKnowledge { try $0.recent(offset: 0, limit: 1).rows.first })
        #expect(row.canUndo && row.entry == nil)
        #expect(try await library.knowledgeTopic(topic).history.first?.text == "「一个人」改为单一来源")

        try await library.withKnowledge { try $0.database.execute("UPDATE kb_claims SET mark = 'confirmed' WHERE id = ?", [.text(claims["一个人"] ?? "")]) }
        try await look()
        #expect(try await Self.marks(library, topic) == all, "改过一回就不再看")
    }

    @Test("旧资料库升到这一步：树上有说法的留一笔，等开库时改；新装的、还没有知识树的不留") func step() throws {
        for grown in [true, false] {
            let database = try SQLite(path: ":memory:")
            for migration in CoreDatabase.migrations.prefix(64) { try database.script(migration) }
            if grown {
                try database.execute("""
                    INSERT INTO kb_claims (id, facet, position, text, kind, mark, why, checked, updated_at)
                    VALUES ('s1', 'f1', 0, '先磨细一格', '做法', 'confirmed', '', '[]', '2026-11-10T01:00:00Z')
                    """)
            }
            for migration in CoreDatabase.migrations.dropFirst(64) { try database.script(migration) }
            let left = try database.rows("SELECT value FROM settings WHERE key = ?", [.text(KnowledgeStore.ownWord)])
            #expect(left.count == (grown ? 1 : 0))
        }
    }
}
