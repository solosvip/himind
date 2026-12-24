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
        #expect(try await library.knowledgeDirections().directions.count == 5)
        let stats = try await library.stats()
        #expect(stats.knowledge == nil && stats.saved.all == 1)
    }
}
