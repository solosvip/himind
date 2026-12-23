import Foundation
import Shared
import Testing
@testable import Agent

// 不同的上一层下面可以有同名的子分类（待定第 150 张，2026-12-15 用户定）：「提示词 › 写作」「Skill › 写作」两个都能有，
// 同一层里照旧不重名（最上层也算一层）。新建、改名、挪到别的上一层、删上一层留着子分类、撤销删除都照同一层判；
// 撞了说清在哪一层。彻底删除的收藏整条恢复时，照名字和上一层的名字放回原来那个分类，不放进另一个同名的。
// 防：在「提示词」下面建「写作」被拦下，只因为「Skill」下面已经有一个。
@Suite struct CategorySameNameTests {
    typealias T = FakeTweets

    private func post(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    /// 新建一个；建成回编号，没建成回 nil（错在 problem 里）
    private func create(_ agent: TestAgent, _ name: String, under parent: Int64? = nil) async throws -> (id: Int64?, problem: String?) {
        let under = parent.map { #","parent":\#($0)"# } ?? ""
        let reply = try await post(agent, CategoryAPI.categories, #"{"name":"\#(name)"\#(under)}"#)
        return (reply.status == 200 ? reply.body["id"].int : nil, reply.body["error"].string)
    }

    /// 侧栏从上往下的样子：子分类前面带「› 」
    private func tree(_ agent: TestAgent) async throws -> [String] {
        try await agent.get(CategoryAPI.categories).body["categories"].array?.map {
            ($0["parent"].int == nil ? "" : "› ") + ($0["name"].string ?? "")
        } ?? []
    }

    @Test("新建：不同的上一层下面可以同名，同一层不行，撞了说清在哪一层；最上层和子分类同名也行")
    func create() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let prompts = try #require(try await create(agent, "提示词").id)
        let skill = try #require(try await create(agent, "Skill").id)
        #expect(try await create(agent, "写作", under: skill).id != nil)
        #expect(try await create(agent, "写作", under: prompts).id != nil, "防：Skill 下面有了，提示词下面就建不了")
        #expect(try await create(agent, "写作").id != nil, "最上层和子分类不在一层")
        #expect(try await tree(agent) == ["提示词", "› 写作", "Skill", "› 写作", "写作"])

        let again = try await create(agent, "写作", under: skill)
        #expect(again.id == nil && again.problem == "「Skill」下已有名为「写作」的分类")
        let top = try await create(agent, "提示词")
        #expect(top.id == nil && top.problem == "已有名为「提示词」的分类")
        #expect(try agent.rows("SELECT COUNT(*) FROM categories") == [[.integer(5)]])
    }

    @Test("改名、挪到别的上一层照同一层判：撞了不改，说清在哪一层")
    func renameAndMove() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let prompts = try #require(try await create(agent, "提示词").id)
        let skill = try #require(try await create(agent, "Skill").id)
        let skillWriting = try #require(try await create(agent, "写作", under: skill).id)
        let design = try #require(try await create(agent, "设计", under: skill).id)
        let promptWriting = try #require(try await create(agent, "写作", under: prompts).id)

        let renamed = try await post(agent, CategoryAPI.rename, #"{"id":\#(design),"name":"写作"}"#)
        #expect(renamed.status == 409 && renamed.body["error"].string == "「Skill」下已有名为「写作」的分类")
        #expect(try await post(agent, CategoryAPI.rename, #"{"id":\#(promptWriting),"name":"写作"}"#).status == 200, "改回自己原来的名字不算撞")
        #expect(try await post(agent, CategoryAPI.rename, #"{"id":\#(design),"name":"设计稿"}"#).status == 200)

        let moved = try await post(agent, CategoryAPI.move, #"{"id":\#(promptWriting),"parent":\#(skill)}"#)
        #expect(moved.status == 409 && moved.body["error"].string == "「Skill」下已有名为「写作」的分类")
        _ = try #require(try await create(agent, "写作").id)
        let lifted = try await post(agent, CategoryAPI.move, #"{"id":\#(skillWriting),"parent":null}"#)
        #expect(lifted.status == 409 && lifted.body["error"].string == "已有名为「写作」的分类")
        #expect(try await tree(agent) == ["提示词", "› 写作", "Skill", "› 写作", "› 设计稿", "写作"], "撞了的都没动")
    }

    @Test("删上一层、留着子分类：子分类挪到最上层会撞名就不删，说清怎么办；连子分类一起删照删，撤销照样回来")
    func removeParent() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let prompts = try #require(try await create(agent, "提示词").id)
        _ = try #require(try await create(agent, "写作", under: prompts).id)
        _ = try #require(try await create(agent, "写作").id)

        let kept = try await post(agent, CategoryAPI.remove, #"{"id":\#(prompts)}"#)
        #expect(kept.status == 409)
        #expect(kept.body["error"].string == "删除后「写作」会移到最上层，与已有的「写作」重名。请先改名，或选择连同子分类一起删除")
        #expect(try await tree(agent) == ["提示词", "› 写作", "写作"], "防：删了一半，或者核心库报一句看不懂的错")

        // 和要删的上一层自己同名的子分类不算撞：上一层删掉了，最上层就没有那个名字了
        let writing = try #require(try await create(agent, "写作方法").id)
        _ = try #require(try await create(agent, "写作方法", under: writing).id)
        #expect(try await post(agent, CategoryAPI.remove, #"{"id":\#(writing)}"#).status == 200, "防：和自己比，说会撞名")
        #expect(try await tree(agent) == ["提示词", "› 写作", "写作", "写作方法"])

        let removed = try await post(agent, CategoryAPI.remove, #"{"id":\#(prompts),"children":true}"#)
        #expect(removed.status == 200)
        #expect(try await tree(agent) == ["写作", "写作方法"])
        let undone = try await post(agent, TrashAPI.undo, #"{"undo": \#(removed.body["undo"].int ?? 0)}"#)
        #expect(undone.status == 200, "\(undone.body)")
        #expect(try await tree(agent) == ["提示词", "› 写作", "写作", "写作方法"])
    }

    @Test("升级到第 41 步（重建分类表）：分类、上一层、放进分类的记录、找一遍的记录一条不少；外键照旧管用，删分类跟着删放进去的记录")
    func upgrade() async throws {
        let root = TestTemp.root.appending(path: "himind-upgrade-test-\(UUID().uuidString)")
        let folder = root.appending(path: "数据库")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let old = try SQLite(path: folder.appending(path: CoreDatabase.fileName).path)
            for migration in CoreDatabase.migrations.prefix(40) { try old.script(migration) }
            try old.script("""
                PRAGMA user_version = 40;
                INSERT INTO items (source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                VALUES ('x', '100', 'https://x.com/tester/status/100', 'u-tester', 'tester',
                        '2026-10-22T08:00:00Z', '2026-11-10T01:00:00Z', '2026-11-10T01:00:00Z', '收藏/X/@tester/旧收藏', 'read', '原来的正文');
                INSERT INTO categories (id, name, position, created_at, icon, parent_id, note) VALUES
                  (1, '提示词', 0, '2026-12-01T00:00:00Z', 'note', NULL, '生图和写作的提示词'), (2, '写作', 1, '2026-12-01T00:00:01Z', NULL, 1, NULL);
                INSERT INTO item_categories (category_id, item_id, added_at) VALUES (2, 1, '2026-12-02T00:00:00Z');
                INSERT INTO category_finds (category_id, state, offered_at) VALUES (2, 'offered', '2026-12-02T00:00:00Z');
                """)
            try FileManager.default.createDirectory(at: root.appending(path: "收藏/X/@tester/旧收藏"), withIntermediateDirectories: true)
        }
        let agent = try await TestAgent.start(library: root)
        defer { agent.stop() }
        #expect(try agent.rows("PRAGMA user_version") == [[.integer(Int64(CoreDatabase.migrations.count))]])
        #expect(try agent.rows("SELECT id, name, position, icon, parent_id, note FROM categories ORDER BY id") == [
            [.integer(1), .text("提示词"), .integer(0), .text("note"), .null, .text("生图和写作的提示词")],
            [.integer(2), .text("写作"), .integer(1), .null, .integer(1), .null],
        ])
        #expect(try agent.rows("SELECT category_id, item_id FROM item_categories") == [[.integer(2), .integer(1)]], "防：删旧表时连带删掉了")
        #expect(try agent.rows("SELECT category_id FROM category_finds") == [[.integer(2)]])
        #expect(try await create(agent, "写作").id != nil, "升级以后最上层也能有一个「写作」")
        #expect(try await post(agent, CategoryAPI.remove, #"{"id":2}"#).status == 200)
        #expect(try agent.rows("SELECT COUNT(*) FROM item_categories") == [[.integer(0)]], "外键照旧连着新表：删分类跟着删放进去的记录")
        #expect(try agent.rows("SELECT COUNT(*) FROM category_finds") == [[.integer(0)]])
    }

    @Test("库里本来就有连不上的记录（别处的老毛病）：照样升级，不算这一步弄断的")
    func upgradeWithOldBreak() async throws {
        let root = TestTemp.root.appending(path: "himind-upgrade-test-\(UUID().uuidString)")
        let folder = root.appending(path: "数据库")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let old = try SQLite(path: folder.appending(path: CoreDatabase.fileName).path)
            for migration in CoreDatabase.migrations.prefix(40) { try old.script(migration) }
            try old.script("""
                PRAGMA user_version = 40;
                INSERT INTO categories (id, name, position, created_at) VALUES (1, '提示词', 0, '2026-12-01T00:00:00Z');
                INSERT INTO item_members (item_id, member_id) VALUES (77, '没有这一条');
                """)
        }
        let agent = try await TestAgent.start(library: root)
        defer { agent.stop() }
        #expect(try agent.rows("PRAGMA user_version") == [[.integer(Int64(CoreDatabase.migrations.count))]], "防：升级每回都没做成，himind 打不开")
        #expect(try agent.rows("SELECT name FROM categories") == [[.text("提示词")]])
    }

    @Test("彻底删除再整条恢复：放回原来那个上一层下面的「写作」，不放进另一个同名的")
    func purgedComesBackToItsOwn() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "一条")]))
        let item = try #require(try agent.rows("SELECT id FROM items").first?[0].integer)
        let prompts = try #require(try await create(agent, "提示词").id)
        let skill = try #require(try await create(agent, "Skill").id)
        let promptWriting = try #require(try await create(agent, "写作", under: prompts).id)
        let skillWriting = try #require(try await create(agent, "写作", under: skill).id)
        _ = try await post(agent, CategoryAPI.file, #"{"ids":[\#(item)],"category":\#(skillWriting),"add":true}"#)

        // 有一个备份位置，彻底删除时才另存一份（PurgedRecords.note）
        let database = try SQLite(path: agent.library.appending(path: "数据库/核心库.sqlite").path)
        try database.execute("PRAGMA foreign_keys = ON")
        try database.execute("INSERT INTO backup_destinations (id, kind, name, location, added_at) VALUES ('d', 'folder', '硬盘', '/备份', '2026-12-15T00:00:00Z')")
        _ = try await agent.agent.library.trash(TrashAPI.Trash(ids: [item], trashed: true))
        _ = try await agent.agent.library.purge(TrashAPI.Purge(ids: [item]))
        let record = try #require(try database.rows("SELECT record FROM backup_differences WHERE kind = 'purged'").first?[0].text)
        #expect(try database.rows("SELECT COUNT(*) FROM items") == [[.integer(0)]])
        let back = try PurgedRecords(database).revive(record, at: CoreDatabase.timestamp(Date()), present: [])
        #expect(try database.rows("SELECT category_id FROM item_categories WHERE item_id = ?", [.integer(back)]) == [[.integer(skillWriting)]],
                "放回 Skill › 写作（\(skillWriting)），不是提示词 › 写作（\(promptWriting)）")
    }
}
