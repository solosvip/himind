import Foundation
import Shared
import Testing
@testable import Agent

/// 「前端」那一类（提示词第 15 张）：让 AI 写代码做出一样看得见的东西的。内容全是编的。
@Suite struct PromptWebTests {
    typealias G = PromptGatherTests
    typealias L = ListFixtures
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    static let harbor = "用 Three.js 做一个能拖着转的纸船港口，滚轮缩放"

    @Test("圈出来的归前端：带着演示视频，那句说明、分类都在；换图时视频也列；说「前端提示词」只找它们") func gathers() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let open = try await PromptReadingTests.start(Model(
            .init(Self.harbor, kind: "web", category: "三维", title: "纸船港口", more: ["line": .string("能拖着转的纸船港口"), "videos": Model.numbers(1)]),
            .init(G.boat, category: "插画", title: "木桌上的纸船")))
        let agent = open.agent
        defer { agent.stop() }
        let film = images.url("/scene/640x360/a.mp4"), poster = images.url("/photo/640x360.jpg")
        let tweet = L.tweet("100", media: [L.video(poster: poster, variants: [(film, 900_000)], milliseconds: 6000)])
        let item = try await G.save(agent, [tweet.setting(["legacy", "full_text"], .string("\(Self.harbor)\n\n\(G.boat)"))])
        #expect(try await G.gather(agent, item).made == 2)
        await agent.downloaded()
        await agent.agent.promptGatherer.wake()
        await agent.agent.promptGatherer.idle()

        let reply = try await PromptPageTests.reply(agent), one = try #require(reply.prompts.first { $0.kind == .web })
        #expect(one.line == "能拖着转的纸船港口。" && one.segments.isEmpty && one.media.map(\.role) == [.video, .cover], "\(one)")
        #expect(reply.categories.first { $0.id == one.category }?.name == "三维")
        #expect(reply.categories.filter { $0.kind == .web }.map(\.name) == ["网页", "三维", "动效", "游戏", "界面", "其他"])
        let written = try G.page(agent, one)
        #expect(written.contains("前端 / 三维") && written.contains("能拖着转的纸船港口。"), "\(written)")
        let choices = try await PromptSwapTests.choices(agent, one.id).choices
        #expect(choices.map(\.url) == [film] && choices.first?.film == true && choices.first?.current == true, "\(choices)")

        typealias R = PromptReadingTests
        #expect(R.listed(try await R.search(open, "前端提示词")) == ["p\(one.id)"])
        #expect(R.listed(try await R.search(open, "前端提示词 木桌")).isEmpty)
        let page = try await open.use("read", ["id": .string("p\(one.id)")]).text
        #expect(page.hasPrefix("# 纸船港口\n\n前端 · 三维"), "\(page)")
    }

    @Test("没有「前端」那会儿整理的，升级上来一样不少：图、标星、换过的分类、合集、废纸篓都在，编号接着往后数，收藏删了、又收进来照样认得") func upgrade() async throws {
        let root = TestTemp.root.appending(path: "himind-prompt-upgrade-\(UUID().uuidString)"), folder = root.appending(path: "数据库")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let before = try #require(CoreDatabase.migrations.firstIndex { $0.contains("CREATE TABLE prompts_rebuilt") })
        let columns = """
            id, kind, category_id, title, line, text, translation, model, refs, slots, segments, folder, item_id, position, source, source_id, author, url,
              made_at, made_by, starred_at, edited, trashed_at, collection, chinese
            """
        let kept: [[SQLite.Value]]
        do {
            let old = try SQLite(path: folder.appending(path: CoreDatabase.fileName).path)
            for migration in CoreDatabase.migrations.prefix(before) { try old.script(migration) }
            try old.script("PRAGMA user_version = \(before)")
            try old.script("""
                INSERT INTO items (source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                  VALUES ('x', '100', 'https://x.com/tester/status/100', 'u-tester', 'tester',
                          '2026-10-22T08:00:00Z', '2026-11-10T01:00:00Z', '2026-11-10T01:00:00Z', '收藏/X/@tester/旧收藏', 'read', '原来的正文');
                INSERT INTO prompt_categories (kind, name, position) VALUES ('image', '水彩', 11), ('image', '删掉的', 12);
                DELETE FROM prompt_categories WHERE name = '删掉的';
                INSERT INTO prompts (\(columns)) VALUES
                  (1, 'image', 26, '船', NULL, '一只[纸船]', 'A boat', 'GPT Image', -1, '[{"at":2,"length":4}]', '[]', '船', 1, 0, 'x', '100', '甲', 'https://x.com/1',
                   '2026-11-10T01:00:00Z', '编的模型', '2026-11-11T01:00:00Z', '["category"]', NULL, '十二只船', NULL),
                  (2, 'video', 12, '片子', NULL, '0-3s: 出港', NULL, NULL, 0, '[]', '[]', '片子', 1, 1, 'x', '100', '甲', 'https://x.com/1',
                   '2026-11-10T01:00:00Z', '编的模型', NULL, NULL, '2026-11-12T01:00:00Z', NULL, NULL),
                  (3, 'text', 24, '删掉的', NULL, '以前删掉的', NULL, NULL, 0, '[]', '[]', '删掉的', 1, 2, 'x', '100', '甲', 'https://x.com/1',
                   '2026-11-10T01:00:00Z', '编的模型', NULL, NULL, NULL, NULL, NULL);
                INSERT INTO prompt_media (prompt_id, position, role, url, file, width, height) VALUES
                  (1, 0, 'image', 'https://example.com/1.jpg', '图 1.jpg', 640, 480), (2, 0, 'cover', 'https://example.com/2.jpg', NULL, NULL, NULL);
                DELETE FROM prompts WHERE id = 3;
                """)
            kept = try old.rows("SELECT \(columns) FROM prompts ORDER BY id")
        }
        let agent = try await TestAgent.start(library: root, downloadMedia: false)
        defer { agent.stop() }
        #expect(try agent.rows("SELECT \(columns) FROM prompts ORDER BY id") == kept && kept.count == 2)
        #expect(try agent.rows("SELECT prompt_id, url, file FROM prompt_media ORDER BY prompt_id") == [
            [.integer(1), .text("https://example.com/1.jpg"), .text("图 1.jpg")], [.integer(2), .text("https://example.com/2.jpg"), .null],
        ], "防：删旧表时图跟着一起没了")
        #expect(try agent.rows("PRAGMA foreign_key_check").isEmpty)
        let note = try agent.rows("SELECT note FROM prompt_categories WHERE name = '编程与设计'").first?.first?.text
        #expect(note?.contains("做网页") == false && note?.contains("审代码") == true, "\(note ?? "")")

        // 编号只增不重用：删掉过的那两个号不再给别人
        let web = try agent.rows("SELECT MIN(id), COUNT(*) FROM prompt_categories WHERE kind = 'web'").first
        #expect(web == [.integer(28), .integer(6)], "\(String(describing: web))")
        try agent.sql("""
            INSERT INTO prompts (kind, category_id, title, text, slots, segments, folder, item_id, position, source, source_id, author, url, made_at, made_by)
              VALUES ('web', 28, '港口', '做一个港口', '[]', '[]', '港口', 1, 3, 'x', '100', '甲', 'https://x.com/1', '2026-11-10T01:00:00Z', '编的模型')
            """)
        #expect(try agent.rows("SELECT MAX(id) FROM prompts") == [[.integer(4)]])

        // 收藏那边的三个触发器照旧管用：标了不给别的 AI 看，提示词跟着；删了留着，又收进来连回去
        try agent.sql("UPDATE items SET withheld = 1 WHERE id = 1")
        #expect(try agent.rows("SELECT SUM(withheld) FROM prompts") == [[.integer(3)]])
        let library = try SQLite(path: folder.appending(path: CoreDatabase.fileName).path)
        try library.execute("PRAGMA foreign_keys = ON")  // 和 himind 自己打开时一样
        try library.execute("DELETE FROM items WHERE id = 1")
        #expect(try agent.rows("SELECT COUNT(*), COUNT(item_id) FROM prompts") == [[.integer(3), .integer(0)]])
        try agent.sql("""
            INSERT INTO items (source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
              VALUES ('x', '100', 'https://x.com/tester/status/100', 'u-tester', 'tester',
                      '2026-10-22T08:00:00Z', '2026-11-12T01:00:00Z', '2026-11-12T01:00:00Z', '收藏/X/@tester/又收进来', 'read', '原来的正文')
            """)
        #expect(try agent.rows("SELECT COUNT(item_id) FROM prompts") == [[.integer(3)]])
        #expect(try agent.rows("SELECT withheld FROM items") == [[.integer(1)]], "防：重新收进来的又给别的 AI 看了")
    }
}
