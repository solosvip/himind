import Foundation
import Testing
@testable import Agent

// 知识库里照一个号找东西的几句：得从那个号找起，不能把整张表翻一遍（系统自带的数据库会挑错索引）。
// 防：几万条时点开一个条目、一个主题要等好几秒
@Suite struct KnowledgeIndexTests {
    static let queries = [
        KnowledgeStore.uncheckedSQL(Library.entrySources),
        KnowledgeStore.uncheckedSQL(Library.topicSources),
        "SELECT id FROM kb_entries WHERE item = ? AND direction = ? ORDER BY aside_at IS NOT NULL, position, id",
        "SELECT id, text, quotes, state FROM kb_sayings WHERE entry = ? ORDER BY position, id",
        "SELECT id, text, kind, origin, who, quotes FROM kb_sayings WHERE entry = ? AND state = 'pending' ORDER BY position",
        "SELECT s.id FROM kb_sayings s JOIN kb_entries e ON e.id = s.entry WHERE e.item = ? ORDER BY s.entry, s.position, s.id",
        "SELECT id FROM kb_items WHERE item_id = ?",
        "SELECT i.folder FROM kb_items k JOIN items i ON i.id = k.item_id WHERE k.filed IS NULL AND k.item_id IS NOT NULL",
    ]

    @Test("一句句问数据库打算怎么找：都照索引找，没有一句从头翻", arguments: queries) func byKey(sql: String) async throws {
        let library = try KnowledgeLibraryTests.library()
        let plan = try await library.withKnowledge { store in
            try store.database.rows("EXPLAIN QUERY PLAN " + sql, sql.filter { $0 == "?" }.map { _ in .text("x") }).compactMap { $0.last?.text }
        }
        // 「SCAN … USING INDEX」是照一个只装着要找的那几行的索引走（还没写进文件夹的那几条），可以
        #expect(!plan.isEmpty && plan.allSatisfy { !$0.hasPrefix("SCAN") || $0.contains("USING") }, "\(sql)：\(plan)")
    }
}
