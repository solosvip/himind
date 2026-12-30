import Foundation
import Testing
@testable import Agent

// 还没有知识库时建的资料库，升级上来：原来的一样没少，新的能用。内容是编的。
@Suite struct KnowledgeUpgradeTests {
    @Test("知识库之前的资料库升级上来：收藏原样还在，自带的拆解方向放得进去，统计里没有知识库那一组") func upgrade() async throws {
        let root = TestTemp.root.appending(path: "himind-knowledge-upgrade-\(UUID().uuidString)")
        let folder = root.appending(path: "数据库")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let before = try #require(CoreDatabase.migrations.firstIndex { $0.contains("CREATE TABLE kb_items") })
        do {
            let old = try SQLite(path: folder.appending(path: CoreDatabase.fileName).path)
            for migration in CoreDatabase.migrations.prefix(before) { try old.script(migration) }
            try old.script("PRAGMA user_version = \(before)")
            try old.execute("""
                INSERT INTO items (source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                VALUES ('x', '100', 'https://x.com/tester/status/100', 'u-tester', 'tester',
                        '2026-10-22T08:00:00Z', '2026-11-10T01:00:00Z', '2026-11-10T01:00:00Z', '收藏/X/@tester/旧收藏', 'read', '原来的正文')
                """)
        }
        let library = try Library(root: root)
        let kept = try await library.withKnowledge {
            try $0.database.rows("SELECT url, lead, read_state, saved_at FROM items").map { $0.map { $0.text ?? "" } }
        }
        #expect(kept == [["https://x.com/tester/status/100", "原来的正文", "read", "2026-11-10T01:00:00Z"]])
        #expect(try await library.knowledgeDirections().directions.count == 4)
        let stats = try await library.stats()
        #expect(stats.knowledge == nil && stats.saved.all == 1)
    }

    @Test("名字里多出来半个括号的主干，开资料库时修好：AI 写的、用户点「添加」建的、还等着点头的都算；用户自己写的一对括号不动") func strayMarks() throws {
        let database = try SQLite(path: ":memory:")
        for migration in CoreDatabase.migrations { try database.script(migration) }
        let time = "2026-11-10T01:00:00Z"
        for (id, name, excludes, mine) in [
            ("n1", "写作〕", "〔怎么涨粉", nil),
            ("n2", "", nil, #"{"excludes":"〔怎么涨粉","name":"做饭〕","takes":"菜"}"#),
            ("n3", "", nil, #"{"name":"〔草稿〕箱","takes":"〔随手〕记的"}"#),
        ] as [(String, String, String?, String?)] {
            try database.execute("""
                INSERT INTO kb_nodes (id, kind, position, name, excludes, mine, created_at, updated_at) VALUES (?, 'trunk', 0, ?, ?, ?, ?, ?)
                """, [.text(id), .text(name), excludes.map(SQLite.Value.text) ?? .null, mine.map(SQLite.Value.text) ?? .null, .text(time), .text(time)])
        }
        try database.execute("""
            INSERT INTO kb_waiting (id, kind, name, why, near, takes, excludes, added_at) VALUES ('w1', 'trunk', '种花〕', '', '[]', '土', '〔做菜', ?)
            """, [.text(time)])
        try KnowledgeStore.dropStrayMarks(database)
        let nodes = try database.rows("SELECT name, excludes, mine FROM kb_nodes ORDER BY id").map { $0.map { $0.text ?? "" } }
        #expect(nodes == [["写作", "怎么涨粉", ""], ["", "", #"{"excludes":"怎么涨粉","name":"做饭","takes":"菜"}"#],
                          ["", "", #"{"name":"〔草稿〕箱","takes":"〔随手〕记的"}"#]])
        #expect(try database.rows("SELECT name, takes, excludes FROM kb_waiting").map { $0.map { $0.text ?? "" } } == [["种花", "土", "做菜"]])
    }

    @Test("修过名字的主干照样撤得回「添加」；后来用户自己又改过的才留着（防：修名字被当成用户改过，撤回时留下不退）") func strayMarksUndo() async throws {
        for renamed in [false, true] {
            let library = try await KnowledgeTreeTests.tree()
            let added = try await library.withKnowledge { store in
                let turn = try store.turn(.user, at: TestAgent.now) { turn in
                    try turn.insert(.nodes, ["id": .text("n0000000001"), "kind": .text("trunk"), "position": .integer(99), "name": .text(""),
                                             "mine": .text(#"{"name":"做饭〕","takes":"菜"}"#), "created_at": .text(turn.stamp), "updated_at": .text(turn.stamp)])
                }
                try KnowledgeStore.dropStrayMarks(store.database)
                return turn.id
            }
            #expect(try await library.withKnowledge { try $0.branch("n0000000001", rows: 1).node.name } == "做饭")
            if renamed { _ = try await KnowledgeTreeTests.change(library, .init(op: .edit, id: "n0000000001", field: "name", text: "下厨")) }
            _ = try await KnowledgeTreeTests.change(library, .init(op: .undo, turn: added))
            let left = try await library.withKnowledge { try $0.database.rows("SELECT id FROM kb_nodes WHERE id = 'n0000000001' AND gone_at IS NULL").count }
            #expect(left == (renamed ? 1 : 0))
        }
    }

    @Test("转述的看法以前记在发帖人头上，升级上来改成原来那个人；本人说的只把英文名空开，AI 写的不动；改过的那一回照样撤得掉") func speakers() async throws {
        let library = try await KnowledgeTreeTests.tree()
        let split = try await KnowledgeWriteTests.another(library)
        // 照以前的写法放上树：头一句转述老周、又有发帖人自己说的一句撑着别的一句
        let old = ["tester的个人观点", "tester的个人观点", "作者自己量的，没找到别人量过"]
        let turn = try await library.withKnowledge { store in
            let facet = try #require(try store.database.rows("SELECT id FROM kb_nodes WHERE kind = 'facet' AND gone_at IS NULL ORDER BY id").first?[0].text)
            try store.database.execute("UPDATE kb_sayings SET kind = 'opinion', origin = 'relayed', who = '老周' WHERE id = ?", [.text(split.claims[0].id)])
            return try store.turn(.user, at: TestAgent.now) { turn in
                for (at, why) in old.enumerated() {
                    try turn.insert(.claims, ["id": .text("s000000000\(at)"),
                                              "text": .text("第 \(at) 句"), "kind": .text("opinion"), "mark": .text("opinion"), "why": .text(why),
                                              "checked": .text("[]"), "updated_at": .text(turn.stamp)])
                    try turn.put("s000000000\(at)", in: facet)
                    try turn.hold("s000000000\(at)", by: split.claims[at].id, .same)
                }
            }.id
        }
        func whys(_ library: Library) async throws -> [String] {
            try await library.withKnowledge { store in
                try store.database.rows("SELECT why FROM kb_claims WHERE id LIKE 's000000000_' AND gone_at IS NULL ORDER BY id").map { $0[0].text ?? "" }
            }
        }
        #expect(try await whys(library) == old)
        try await library.withKnowledge { try $0.database.execute("DELETE FROM settings WHERE key = ?", [.text(CoreDatabase.speakersKey)]) }
        let upgraded = try Library(root: await library.root)
        #expect(try await whys(upgraded) == ["个人观点，出自老周，tester 转述", "tester 的个人观点", old[2]])
        _ = try await KnowledgeTreeTests.change(upgraded, .init(op: .undo, turn: turn))
        #expect(try await whys(upgraded) == [], "写法是 himind 自己换的，不算后来又改过")
    }
}
