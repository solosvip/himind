import Foundation
import Shared
import Testing
@testable import Agent

/// 第五段加的查询索引不能丢收藏或改变窗口拿到的资料；旧库升上来与原先的查询结果逐项相同。
@Suite struct ListScaleMigrationTests {
    private struct Snapshot: Equatable {
        let pages: [[WindowAPI.Page?]]
        let lookup: [WindowAPI.Item]
        let counts: [WindowAPI.Counts]
        let records: [[[SQLite.Value]]]
    }

    @Test("第五步起的旧库升到现在（列表索引、标星和只收未读、标星的索引、每 15 分钟几条的小表）：所有收藏、阅读状态、配图与时间轴结果和新建的库一样，再打开也一样")
    func upgrade() throws {
        let root = TestTemp.root.appending(path: "himind-scale-migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appending(path: CoreDatabase.fileName).path
        let old = try SQLite(path: path)
        for step in CoreDatabase.migrations.prefix(5) { try old.script(step) }
        try old.script("PRAGMA user_version = 5")
        try fill(old)
        // 原来该是什么样：同样的数据装进新建的库（新代码读不了旧库，旧库少了后面几步加的栏）
        let freshPath = root.appending(path: "新建的.sqlite").path
        let freshDatabase = try CoreDatabase(path: freshPath)
        let fresh = try SQLite(path: freshPath)
        try fill(fresh)
        let before = try snapshot(freshDatabase.pages, fresh)
        #expect(before.pages[0][0]?.total == 20)
        #expect(before.pages[1][0]?.total == 15)
        #expect(before.pages[2][0]?.total == 5)
        #expect(before.pages[3][0]?.total == 0)
        let upgraded = try CoreDatabase(path: path)
        #expect(try snapshot(upgraded.pages, old) == before)
        // 第 22 步（第 1 段第 42 张）：每 15 分钟几条的小表照以前存的算出来，和新建的库一样
        let slots = "SELECT slot, source, count FROM item_slots ORDER BY slot, source"
        #expect(try old.rows(slots) == (try fresh.rows(slots)) && (try old.rows(slots)).count == 4)
        #expect(try old.rows("PRAGMA foreign_key_check").isEmpty)
        #expect(try old.rows("PRAGMA user_version")[0][0].integer == Int64(CoreDatabase.migrations.count))
        // 索引存在也是需求：只比较数据没变，漏掉整个迁移也会误过。
        for index in ["items_by_source_saved", "items_unread", "items_starred"] {
            #expect(try old.rows("SELECT name FROM sqlite_master WHERE type = 'index' AND name = ?", [.text(index)]).count == 1, "\(index)")
        }
        // 防：升级把读过的改回未读，或者给旧收藏都标上星
        #expect(try old.rows("SELECT COUNT(*) FROM items WHERE read_state = 'read'")[0][0].integer == 6)
        #expect(try old.rows("SELECT COUNT(*) FROM items WHERE starred = 1")[0][0].integer == 0)
        let reopened = try CoreDatabase(path: path)
        #expect(try snapshot(reopened.pages, old) == before)
    }

    /// 20 条编的旧收藏：一共 15 条 X、5 条别的；每三条读过一条。
    /// 待补全的两条（8、16）在别的来源：X 的半截推文第 40 步搬进收件箱（公众号这条线第 17 张，CoreDatabaseTests 管），这里只看列表索引不丢收藏
    private func fill(_ database: SQLite) throws {
        try database.execute("""
            WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 20)
            INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at,
                               folder, read_state, lead, needs_completion)
            SELECT i, CASE WHEN i % 4 = 0 THEN 'web' ELSE 'x' END, 'old-' || i, 'https://example.invalid/' || i,
                   'author', 'handle', '2025-01-01T00:00:00.000Z',
                   CASE WHEN i <= 10 THEN '2025-01-01T00:00:00.000Z' ELSE '2025-01-02T00:00:00.000Z' END,
                   '2025-02-01T00:00:00.000Z', '收藏/旧收藏/' || i, CASE WHEN i % 3 = 0 THEN 'read' ELSE 'unread' END,
                   '保留的正文' || i, i % 8 = 0 FROM n
            """)
        try database.execute("INSERT INTO item_members SELECT id, source_id FROM items")
        try database.execute("INSERT INTO item_previews (item_id, author_name, replies, reposts, likes, views) SELECT id, '显示名' || id, id, id * 2, id * 3, id * 4 FROM items")
        try database.execute("INSERT INTO preview_media SELECT id, 0, '1.webp', 'image', 640, 480 FROM items")
        try database.execute("""
            INSERT INTO files (item_id, name, url, kind, listed, thumbnail, state, updated_at, thumbnail_version)
            SELECT id, '1.webp', 'https://example.invalid/image', 'image', 1, 1, 'done', saved_at, 'old-thumb' FROM items
            """)
        try database.execute("INSERT INTO settings VALUES ('image_quality', '90')")
        try database.execute("""
            INSERT INTO avatars (source, author_id, url, state, updated_at, version)
            VALUES ('x', 'author', 'https://example.invalid/avatar', 'done', '2025-01-01T00:00:00.000Z', 'old-avatar')
            """)
    }

    private func snapshot(_ pages: ItemPages, _ database: SQLite) throws -> Snapshot {
        let sources: [String?] = [nil, "x", "web", "missing"]
        let edges: [Int64] = [1_735_689_600_000, 1_735_776_000_000, 1_735_862_400_000]
        let queries = [
            "SELECT id, source_id, folder, read_state, needs_completion FROM items ORDER BY id",
            "SELECT item_id, member_id FROM item_members ORDER BY item_id, member_id",
            "SELECT item_id, name, state, thumbnail, thumbnail_version FROM files ORDER BY item_id, name",
            "SELECT key, value FROM settings ORDER BY key",
        ]
        return try Snapshot(
            pages: sources.map { source in
                try [ItemPages.Position.newest, .around(3), .before(11), .after(10), .until(edges[1])].map {
                    try pages.page(ItemPages.Scope(source: source), at: $0, limit: 8)
                }
            },
            lookup: pages.lookup([1, 7, 16, 20, 999]),
            counts: sources.map { try pages.counts(ItemPages.Scope(source: $0), edges: edges) },
            records: queries.map { try database.rows($0) }
        )
    }
}
