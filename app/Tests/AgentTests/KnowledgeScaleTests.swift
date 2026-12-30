import Foundation
import Testing
@testable import Agent

// 三万条收藏、各拆一份、长成八百个主题的假库：开一个主题、列一个方向、左栏和全景的数，各有时限。内容全是编的。
@Suite(.serialized) struct KnowledgeScaleTests {
    static let count = 30_000, topics = 800
    static let trunk = "n0000000001", branch = "n0000000101", topic = "n0000001001", direction = "d0000000001"

    /// 直接写表造出来：走一遍拆和沉淀要造很久
    static func seed(_ database: SQLite) throws {
        let numbered = { (most: Int) in "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < \(most))" }
        let at = "'2026-10-22T08:00:00.000Z'"
        try database.transaction {
            try database.execute("""
                \(numbered(count))
                INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead, needs_completion)
                SELECT i, 'x', 'big-' || i, 'https://x.com/big/status/' || i, 'u' || (i % 500), 'big' || (i % 500), \(at),
                       strftime('%Y-%m-%dT%H:%M:%fZ', 1609430400 + i * 5000, 'unixepoch'), \(at), '收藏/X/规模/' || i, '编造的收藏', 0 FROM n
                """)
            try database.execute("""
                INSERT INTO kb_items (id, item_id, source, source_id, author, title, url, saved_at, checked, filed)
                SELECT id, id, source, source_id, author_handle, lead, url, saved_at, 'v', 1 FROM items
                """)
            try database.execute("""
                INSERT INTO kb_splits (item, direction, direction_version, text_version, model, at)
                SELECT id, '\(direction)', 'v', 'v', '编的', saved_at FROM items
                """)
            try database.execute("""
                INSERT INTO kb_entries (id, item, direction, position, title, summary, fields, body, quotes, direction_version, model, made_at, updated_at)
                SELECT printf('e%010d', id), id, '\(direction)', 0, '第 ' || id || ' 份', '一句摘要', '[]', '', '[]', 'v', '编的', saved_at, saved_at FROM items
                """)
            try database.execute("""
                \(numbered(8)) INSERT INTO kb_nodes (id, kind, position, name, created_at, updated_at)
                SELECT printf('n%010d', i), 'trunk', i, '主干' || i, \(at), \(at) FROM n
                """)
            try database.execute("""
                \(numbered(40)) INSERT INTO kb_nodes (id, kind, parent, position, name, created_at, updated_at)
                SELECT printf('n%010d', 100 + i), 'branch', printf('n%010d', (i - 1) % 8 + 1), i, '分支' || i, \(at), \(at) FROM n
                """)
            try database.execute("""
                \(numbered(topics)) INSERT INTO kb_nodes (id, kind, parent, position, name, line, created_at, updated_at)
                SELECT printf('n%010d', 1000 + i), 'topic', printf('n%010d', 100 + (i - 1) % 40 + 1), i, '主题' || i, '一句话', \(at), \(at) FROM n
                """)
            try database.execute("""
                \(numbered(topics * 2)) INSERT INTO kb_nodes (id, kind, parent, position, name, created_at, updated_at)
                SELECT printf('f%010d', i), 'facet', printf('n%010d', 1000 + (i - 1) % \(topics) + 1), i, '面' || i, \(at), \(at) FROM n
                """)
            try database.execute("""
                \(numbered(topics * 6)) INSERT INTO kb_claims (id, text, kind, mark, why, checked, updated_at)
                SELECT printf('s%010d', i), '一句说法', '做法', 'single', '', '[]', \(at) FROM n
                """)
            try database.execute("""
                \(numbered(topics * 6)) INSERT INTO kb_places (id, claim, facet, position)
                SELECT printf('k%010d', i), printf('s%010d', i), printf('f%010d', (i - 1) % \(topics * 2) + 1), i FROM n
                """)
            try database.execute("""
                INSERT INTO kb_sayings (id, entry, position, text, kind, quotes, state)
                SELECT printf('c%010d', item), id, 0, '他说的一句', '做法', '[]', 'settled' FROM kb_entries
                """)
            try database.execute("""
                INSERT INTO kb_sources (id, claim, item, saying, position, text, quotes, relation, at)
                SELECT printf('q%010d', id), printf('s%010d', (id - 1) % \(topics * 6) + 1), id, printf('c%010d', id), id, '他说的一句', '[]', 'same', \(at)
                FROM items
                """)
            try database.execute("""
                \(numbered(topics * 2)) INSERT INTO kb_paragraphs (id, topic, facet, position, text, stale, updated_at)
                SELECT printf('p%010d', i), printf('n%010d', 1000 + (i - 1) % \(topics) + 1), printf('f%010d', i), i, '一段话。', 0, \(at) FROM n
                """)
            // 十年里天天拆、天天沉淀
            try database.execute("""
                \(numbered(7300)) INSERT INTO kb_spent (day, work, model, asks, sent, got, cost)
                SELECT date('2026-12-24', '-' || (i / 2) || ' days'), CASE i % 2 WHEN 0 THEN 'split' ELSE 'settle' END, '编的', 9, 30000, 2000, 1200 FROM n
                """)
        }
    }

    /// 连量五回取中间那回，照这台机器的快慢折算上限
    private static func within(_ library: Library, _ ruler: MachineRuler, _ limit: Double, _ name: String,
                               _ work: @escaping @Sendable (KnowledgeStore) throws -> Void) async throws {
        var took: [Double] = []
        for _ in 0..<5 {
            let start = ContinuousClock.now
            try await library.withKnowledge(work)
            took.append(Double((ContinuousClock.now - start) / .milliseconds(1)))
        }
        let median = took.sorted()[2]
        print("KNOWLEDGE_SCALE \(name) \(median) ms")
        if case .slow(let allowed) = MachineRuler.judge(median, limit: limit, ruler: try ruler.measure()) {
            Issue.record("\(name) 要 \(median) ms，照这台机器的快慢折算后上限 \(allowed) ms")
        }
    }

    @Test("五千个主题、十万条说法时：开一个主题、一个主干的页、归类时看整棵树，都不让人等") func manyClaims() async throws {
        let library = try KnowledgeLibraryTests.library(), ruler = try MachineRuler()
        _ = try await library.knowledgeDirections()
        try await library.withKnowledge { try Self.grow($0.database) }
        try await Self.within(library, ruler, 3000, "十万条时头一回看树") { store in
            store.shape.reset()
            _ = try store.shape[Self.topic]
        }
        // 和三万条收藏、八百个主题时一个上限
        try await Self.within(library, ruler, 300, "十万条时开一个主题") { _ = try $0.topic(Self.topic) }
        let claims = try await library.withKnowledge { try $0.topic(Self.topic).claims }
        #expect(claims.count == 40, "二十条自己的，二十条也放在别的页上的：\(claims.count)")
        try await Self.within(library, ruler, 400, "十万条时一个主干的页") { _ = try $0.branch(Self.trunk, rows: 6) }
        try await Self.within(library, ruler, 400, "十万条时列等着写的主题") { _ = try $0.unwritten(limit: 20) }
        try await Self.within(library, ruler, 3000, "十万条时归类看整棵树") { _ = try $0.ground() }
    }

    /// 一次动几千份：撤回一回小的、删掉一个有五千份条目的方向、再撤回它，都不让人等（收藏文件夹里那些文件后面慢慢写，不算）
    private func bulk(_ library: Library, _ ruler: MachineRuler) async throws {
        try await library.withKnowledge { store in
            try store.database.execute("UPDATE kb_entries SET direction = '\(TopicUsesTests.tools)' WHERE id <= 'e0000005000'")
            try store.database.execute("UPDATE kb_splits SET direction = '\(TopicUsesTests.tools)' WHERE item <= 5000")
        }
        var took: [String: [Double]] = [:]
        func once(_ name: String, _ change: Knowledge.Change) async throws -> String {
            let start = ContinuousClock.now
            let turn = try await library.withKnowledge { try $0.change(change, at: TestAgent.now).reply.turn }
            took[name, default: []].append(Double((ContinuousClock.now - start) / .milliseconds(1)))
            return turn
        }
        let renaming = Knowledge.Change(op: .edit, id: Self.topic, field: "name", text: "改个名")
        // 各做三回取中间那回：只量一回的话，机器一时忙不过来就超了
        for _ in 0..<3 {
            let small = try await library.withKnowledge { try $0.change(renaming, at: TestAgent.now).reply.turn }
            _ = try await once("撤回一回小的", .init(op: .undo, turn: small))
            let gone = try await once("删掉有五千份条目的方向", .init(op: .remove, id: TopicUsesTests.tools))
            _ = try await once("撤回删方向", .init(op: .undo, turn: gone))
        }
        for (name, limit) in [("撤回一回小的", 500.0), ("删掉有五千份条目的方向", 2000), ("撤回删方向", 2000)] {
            let median = try #require(took[name]?.sorted()[1])
            print("KNOWLEDGE_SCALE \(name) \(median) ms")
            if case .slow(let allowed) = MachineRuler.judge(median, limit: limit, ruler: try ruler.measure()) {
                Issue.record("\(name) 要 \(median) ms，照这台机器的快慢折算后上限 \(allowed) ms")
            }
        }
    }

    /// 树大到五千个主题、十万条说法（一条收藏拆出二十句，十句里有一句放在两页上）
    static func grow(_ database: SQLite) throws {
        let at = "'2026-10-22T08:00:00.000Z'", much = 5000, claims = 100_000
        let numbered = { (most: Int) in "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < \(most))" }
        try database.transaction {
            for sql in [
                """
                INSERT INTO kb_items (id, source, source_id, author, title, url, saved_at, checked, filed)
                SELECT i, 'x', 'big-' || i, 'big' || (i % 500), '编造的收藏', 'https://x.com/big/status/' || i, \(at), 'v', 1 FROM n
                """,
                """
                INSERT INTO kb_entries (id, item, direction, position, title, summary, fields, body, quotes, direction_version, model, made_at, updated_at)
                SELECT printf('e%010d', i), i, '\(direction)', 0, '第 ' || i || ' 份', '一句摘要', '[]', '', '[]', 'v', '编的', \(at), \(at) FROM n
                """,
            ] { try database.execute(numbered(much) + " " + sql) }
            try database.execute("""
                \(numbered(8)) INSERT INTO kb_nodes (id, kind, position, name, created_at, updated_at)
                SELECT printf('n%010d', i), 'trunk', i, '主干' || i, \(at), \(at) FROM n
                """)
            try database.execute("""
                \(numbered(40)) INSERT INTO kb_nodes (id, kind, parent, position, name, created_at, updated_at)
                SELECT printf('n%010d', 100 + i), 'branch', printf('n%010d', (i - 1) % 8 + 1), i, '分支' || i, \(at), \(at) FROM n
                """)
            try database.execute("""
                \(numbered(much)) INSERT INTO kb_nodes (id, kind, parent, position, name, created_at, updated_at)
                SELECT printf('n%010d', 1000 + i), 'topic', printf('n%010d', 100 + (i - 1) % 40 + 1), i, '主题' || i, \(at), \(at) FROM n
                """)
            try database.execute("""
                \(numbered(much * 4)) INSERT INTO kb_nodes (id, kind, parent, position, name, created_at, updated_at)
                SELECT printf('f%010d', i), 'facet', printf('n%010d', 1000 + (i - 1) % \(much) + 1), i, '面' || i, \(at), \(at) FROM n
                """)
            for sql in [
                """
                INSERT INTO kb_claims (id, text, kind, mark, why, checked, updated_at)
                SELECT printf('s%010d', i), '第 ' || i || ' 句说法', '做法', 'single', '', '[]', \(at) FROM n
                """,
                """
                INSERT INTO kb_places (id, claim, facet, position)
                SELECT printf('k%010d', i), printf('s%010d', i), printf('f%010d', (i - 1) % \(much * 4) + 1), i FROM n
                """,
                """
                INSERT INTO kb_places (id, claim, facet, position)
                SELECT printf('k%010d', 1000000 + i), printf('s%010d', i), printf('f%010d', i % \(much * 4) + 1), i FROM n WHERE i % 10 = 0
                """,
                """
                INSERT INTO kb_sayings (id, entry, position, text, kind, quotes, state)
                SELECT printf('c%010d', i), printf('e%010d', (i - 1) / 20 + 1), i % 20, '他说的一句', '做法', '[]', 'settled' FROM n
                """,
                """
                INSERT INTO kb_sources (id, claim, item, saying, position, text, quotes, relation, at)
                SELECT printf('q%010d', i), printf('s%010d', i), (i - 1) / 20 + 1, printf('c%010d', i), 0, '他说的一句', '[]', 'same', \(at) FROM n
                """,
            ] { try database.execute(numbered(claims) + " " + sql) }
        }
    }

    @Test("三万条时：开一个主题、列一个方向、一个主干的页、左栏和全景，都不让人等") func limits() async throws {
        let library = try KnowledgeLibraryTests.library()
        _ = try await library.knowledgeDirections()
        try await library.withKnowledge { try Self.seed($0.database) }
        let zone = try #require(TimeZone(identifier: "Asia/Shanghai"))
        let ruler = try MachineRuler()
        func within(_ limit: Double, _ name: String, _ work: @escaping @Sendable (KnowledgeStore) throws -> Void) async throws {
            try await Self.within(library, ruler, limit, name, work)
        }
        // 开库后头一回要把树数一遍
        try await within(3000, "头一回看树") { store in
            store.shape.reset()
            _ = try store.tree(zone, now: TestAgent.now)
        }
        try await within(500, "左栏和全景") { _ = try $0.tree(zone, now: TestAgent.now) }
        try await within(300, "开一个主题") { _ = try $0.topic(Self.topic) }
        try await within(300, "列一个方向") { _ = try $0.entries(direction: Self.direction, offset: 0, limit: 50) }
        try await within(400, "列到很后面") { _ = try $0.entries(direction: Self.direction, offset: 25_000, limit: 50) }
        try await within(400, "一个主干的页") { _ = try $0.branch(Self.trunk, rows: 6) }
        try await within(400, "各方向几条") { _ = try $0.directionList() }
        // 三千条选题都写着日子，一条条认完再排
        try await library.withKnowledge { store in
            let due = #"[{"name":"目标读者","text":"周末自己修车的人"},{"name":"时效","text":"要赶在 9 月 20 日的发布会以前"}]"#
            try store.database.execute("UPDATE kb_entries SET direction = '\(TopicUsesTests.ideas)', fields = ? WHERE id > 'e0000027000'", [.text(due)])
        }
        try await within(300, "列三千条写着日子的选题") { store in
            let listed = try store.entries(direction: TopicUsesTests.ideas, state: .unwritten, offset: 0, limit: 50)
            #expect(listed.total == 3000 && listed.rows.first?.first.idea?.due != nil)
        }
        // 沉淀每归一份、每写一页都要问一回；这里八百个主题全等着写，是最多的时候
        try await within(400, "列等着写的主题") { _ = try $0.unwritten(limit: 20) }
        try await within(1000, "归类时看整棵树") { _ = try $0.ground() }
        try await within(300, "统计里的知识库") { store in
            let entries = try store.stats(since: "2026-11-25")?.entries
            #expect(entries == Self.count)
        }
        try await bulk(library, ruler)
    }
}
