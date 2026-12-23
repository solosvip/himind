import Foundation
import Testing
@testable import Agent

@Suite struct ListMigrationTests {
    @Test("补旧收藏中途失败整条回滚，下次启动还能把配图补齐")
    func interrupted() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100", media: .photos(2))]))
        await agent.downloaded()
        agent.stop(keepLibrary: true)
        let database = try SQLite(path: agent.library.appending(path: "数据库/核心库.sqlite").path)
        try database.script("""
            DELETE FROM preview_media;
            DELETE FROM item_previews;
            CREATE TRIGGER interrupt_preview BEFORE INSERT ON preview_media WHEN NEW.position = 1
            BEGIN SELECT RAISE(ABORT, '模拟补图信息时失败'); END;
            """)
        _ = try Library(root: agent.library)
        #expect(try database.rows("SELECT COUNT(*) FROM item_previews") == [[.integer(0)]], "半条派生信息不能冒充已经补好")
        try database.script("DROP TRIGGER interrupt_preview")
        let reopened = try Library(root: agent.library)
        #expect(try await reopened.lookup([1]).first?.media.count == 2)
    }

    @Test("旧收藏启动时补作者和配图信息，读列表不再打开原文，用户备注和阅读状态不动")
    func legacy() async throws {
        let root = TestTemp.root.appending(path: "himind-list-migrate-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = "收藏/X/@tester/旧收藏"
        let itemFolder = root.appending(path: folder)
        try FileManager.default.createDirectory(at: itemFolder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appending(path: "数据库"), withIntermediateDirectories: true)
        let database = try SQLite(path: root.appending(path: "数据库/核心库.sqlite").path)
        for step in CoreDatabase.migrations.prefix(3) { try database.script(step) }
        try database.script("PRAGMA user_version = 3")
        try database.execute("""
            INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead, read_state)
            VALUES (1, 'x', '100', 'https://x.com/tester/status/100', 'u-tester', 'tester', '2026-10-22T08:00:00Z',
                    '2026-11-10T01:00:00Z', '2026-11-10T01:00:00Z', ?, '旧收藏', 'read')
            """, [.text(folder)])
        try database.execute("""
            INSERT INTO files (item_id, name, url, kind, listed, thumbnail, state, updated_at)
            VALUES (1, '1.mp4', 'https://images.example/clip.mp4', 'clip', 1, 1, 'done', '2026-11-10T01:00:00Z')
            """)
        try database.execute("""
            INSERT INTO avatars (source, author_id, url, state, updated_at)
            VALUES ('x', 'u-tester', 'https://images.example/avatar.jpg', 'done', '2026-11-10T01:00:00Z')
            """)
        let tweet = ListFixtures.tweet("100", avatar: "https://images.example/avatar.jpg", media: [
            ListFixtures.gif("https://images.example/clip.mp4", width: 720, height: 480),
        ])
        let raw: JSONValue = .object(["version": .int(1), "source": .string("x"), "id": .string("100"), "tweets": .array([tweet])])
        let data = try raw.encoded()
        let rawFile = itemFolder.appending(path: Library.rawDataFile)
        try data.write(to: rawFile)
        let note = itemFolder.appending(path: "我的备注.md")
        try Data("用户自己的备注".utf8).write(to: note)
        let library = try Library(root: root)
        let item = try #require(try await library.lookup([1]).first)
        #expect(item.authorName == "列表样例作者")
        #expect(item.media.first?.kind == .clip && item.media.first?.width == 720 && item.media.first?.height == 480)
        #expect(item.media.first?.thumb?.hasPrefix("himind://files/thumb/1/1.webp?v=") == true)
        #expect(item.avatar?.hasPrefix("himind://files/avatar/x/u-tester?v=") == true)
        #expect(try Data(contentsOf: rawFile) == data && String(contentsOf: note, encoding: .utf8) == "用户自己的备注")
        #expect(try database.rows("SELECT read_state FROM items") == [[.text("read")]])
        try FileManager.default.removeItem(at: rawFile)
        #expect(try await library.lookup([1]).first == item, "列表只读核心库，原文件临时不在也能读")
        let reopened = try Library(root: root)
        #expect(try await reopened.lookup([1]).first == item, "已补好的信息和版本不会在重启时再变")
    }
}
