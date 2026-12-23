import Foundation
import Shared
import Testing
@testable import Agent

// 旧 Mac 不用了，把它多存的收藏并入这台（备份整理第 11 张）：点「已不用」先问多存了哪几条，答并入就照「从备份恢复」那条路取回。
// restic 是真的，备份到临时文件夹；两台 Mac 是两个临时资料库（BackupMacsTests.mac），新的那台当作从旧的备份还原来的。
// 收藏是照 X 的结构编的推文真收进来的，列表、搜索照原始数据现算，并入以后才比得出和旧 Mac 上一不一样。
@Suite struct MergeOldMacTests: TidyTesting {
    typealias M = BackupMacsTests

    @Test("旧 Mac 还原以后又存的：说多存了几条、是什么；并入以后已读、星标、分类（没有的新建，上一层这台有的放进去）、收藏原因、搜索和旧 Mac 上一样，文件逐字节一样，没见过的作者头像排队下载；旧 Mac 废纸篓里的、这台删掉的、两台都有的不动")
    func merges() async throws {
        let disk = try BackupTests.temporary("T7")
        let (pro, mini) = try await twoMacs(disk)
        let animals = try await mini.library.createCategory("动物").value.id

        // 旧的那台接着用：又存了几条
        let (whale, folder) = try await collect(pro, "500", "鲸鱼座的独角兽", handle: "whale", photos: 2)
        let sea = try await pro.library.createCategory("海洋", under: try await pro.library.createCategory("动物").value.id).value.id
        let night = try await pro.library.createCategory("夜读").value.id
        for category in [sea, night] { _ = try await pro.library.file(CategoryAPI.Filing(ids: [whale], category: category, add: true)) }
        let reason = try await pro.library.createReason("给 AI 学").value.id
        _ = try await pro.library.markReason(ReasonAPI.Marking(id: whale, reason: reason, add: true))
        _ = try await pro.library.mark(MarkAPI.Mark(ids: [whale], read: true, starred: true))
        let (thrown, _) = try await collect(pro, "501", "旧 Mac 扔进废纸篓的")
        _ = try await pro.library.trash(TrashAPI.Trash(ids: [thrown], trashed: true))
        pro.clock.pass(days: 0.0001)
        _ = try await collect(pro, "502", "也是多存的")
        try await pro.backUp()
        try await mini.backUp()
        try #require(try await M.row(mini).other?.name == "MacBook Pro", "（检查自己的准备：新的这台看到旧的在写）")

        let extra = try await mini.backups.macsExtra()
        #expect(extra == BackupAPI.Extra(name: "MacBook Pro", count: 2, items: [.init(source: "x", title: "也是多存的"), .init(source: "x", title: "鲸鱼座的独角兽")]),
                "新存的在前；防：把这台删掉的、旧 Mac 扔掉的、两台都有的也算进去 \(extra)")
        #expect(scratch(mini).isEmpty, "取出来读的那份数据库读完就删")

        let files = try inside(pro, folder)
        _ = try await mini.backups.decideMacs(.retired, merge: true)
        await mini.backups.finish()
        let back = try #require(try mini.database.rows("SELECT id FROM items WHERE folder = ?", [.text(folder)]).first?[0].integer, "并进来了")
        #expect(try inside(mini, folder) == files, "文件夹里的逐字节一样")
        #expect(try mini.database.rows("SELECT read_state, starred FROM items WHERE id = ?", [.integer(back)]) == [[.text("read"), .integer(1)]], "已读、星标带着")
        #expect(try mini.database.rows("""
            SELECT categories.name, COALESCE(above.name, '') FROM item_categories JOIN categories ON categories.id = category_id
            LEFT JOIN categories AS above ON above.id = categories.parent_id WHERE item_id = ? ORDER BY categories.name
            """, [.integer(back)]) == [[.text("夜读"), .text("")], [.text("海洋"), .text("动物")]], "分类带着：这台没有的新建")
        #expect(try mini.database.rows("SELECT parent_id FROM categories WHERE name = '海洋'") == [[.integer(animals)]], "上一层这台有：建在这台的那个下面")
        #expect(try mini.database.rows("SELECT COUNT(*) FROM categories WHERE name = '动物'") == [[.integer(1)]], "防：另建一个同名的上一层")
        #expect(try mini.database.rows("SELECT name FROM item_reasons JOIN reasons ON reasons.id = reason_id WHERE item_id = ?", [.integer(back)])
            == [[.text("给 AI 学")]], "收藏原因带着：这台没有的新建")
        #expect(try await ids(mini, ItemPages.Scope(source: nil, search: .init(words: ["独角兽"]))) == [back], "搜得到")
        #expect(try mini.database.rows("SELECT state FROM avatars WHERE author_id = 'u-whale'") == [[.text("pending")]], "没见过的作者：头像排队下载")
        #expect(try mini.database.rows("SELECT source_id FROM items ORDER BY source_id") == [[.text("400")], [.text("500")], [.text("502")]],
                "两台都有的不重复，这台删掉的、旧 Mac 扔掉的不带回来")
        #expect(try left(mini) == ["这台还原以后删掉的"], "并进来的做完不再是差异；只剩这台删掉的那条照旧在整理备份里等你定")
        #expect(try await M.row(mini).other == nil, "那一行没了")
        #expect(leftovers(mini).isEmpty && scratch(mini).isEmpty)
        await refused("没有别的 Mac 在备份到这里") { _ = try await mini.backups.macsExtra() }
    }

    @Test("没有多存的：说 0 条，答已不用并入也照常清理、什么都不取；旧 Mac 又写了、再点也不重复并入已经并进来的")
    func nothing() async throws {
        let disk = try BackupTests.temporary("T7")
        let (pro, mini) = try await twoMacs(disk)
        try await pro.backUp()
        try await mini.backUp()
        #expect(try await mini.backups.macsExtra() == BackupAPI.Extra(name: "MacBook Pro", count: 0, items: []))
        _ = try await mini.backups.decideMacs(.retired, merge: true)
        await mini.backups.finish()
        #expect(try left(mini) == ["这台还原以后删掉的"], "什么都不取")
        #expect(try await M.row(mini).other == nil)

        _ = try await collect(pro, "600", "后来又存的")
        try await pro.backUp()
        try await mini.backUp()
        _ = try await mini.backups.decideMacs(.retired, merge: true)
        await mini.backups.finish()
        _ = try await collect(pro, "601", "再后来又存的")
        try await pro.backUp()
        try await mini.backUp()
        let extra = try await mini.backups.macsExtra()
        #expect(extra.count == 1 && extra.items.map(\.title) == ["再后来又存的"], "防：上回并进来的又算一遍 \(extra)")
    }

    @Test("读不到旧 Mac 的备份（硬盘没连上）：说哪个没连上，答并入的不改、照旧问；连上以后照常并入")
    func unreachable() async throws {
        let disk = try BackupTests.temporary("T7")
        let (pro, mini) = try await twoMacs(disk)
        _ = try await collect(pro, "500", "鲸鱼座的独角兽")
        try await pro.backUp()
        try await mini.backUp()
        let away = disk.deletingLastPathComponent().appending(path: "拔下来的")
        try FileManager.default.moveItem(at: disk, to: away)
        await refused("「T7」未连接") { _ = try await mini.backups.macsExtra() }
        await refused("「T7」未连接") { _ = try await mini.backups.decideMacs(.retired, merge: true) }
        #expect(try await M.row(mini).other?.name == "MacBook Pro", "防：没并成却当作答过了，那几条跟着旧版本清掉")
        #expect(scratch(mini).isEmpty)

        try FileManager.default.moveItem(at: away, to: disk)
        _ = try await mini.backups.decideMacs(.retired, merge: true)
        await mini.backups.finish()
        #expect(try mini.database.rows("SELECT source_id FROM items WHERE source_id = '500'").count == 1, "连上以后并进来了")
    }

    @Test("后台读答已不用的正文：merge 只收 true、false，只能跟着 retired（防：网页写错了一样照办）；没有别的 Mac 在写时问多存了哪几条说清楚")
    func routes() async throws {
        let disk = try BackupTests.temporary("T7")
        let mini = try await M.mac(M.mini, disk)
        let routes = BackupRoutes(backups: mini.backups)
        func ask(_ method: String, _ path: String, _ body: String = "") async -> (status: Int, text: String) {
            let answer = await routes.handle(Request(head: RequestHead(method: method, path: path, headers: [:], bodyStart: 0), body: Data(body.utf8)))
            return (answer.status, String(decoding: answer.body, as: UTF8.self))
        }
        for (body, why) in [(#"{"choice":"retired","merge":"yes"}"#, "merge 要写成 true 或者 false"), (#"{"choice":"separate","merge":true}"#, "merge 只能跟着 retired"),
                            (#"{"choice":"retired","merge":true,"more":1}"#, "more")] {
            let answer = await ask("POST", BackupAPI.macs, body)
            #expect(answer.status == 400 && answer.text.contains(why), "\(answer)")
        }
        let none = await ask("GET", BackupAPI.macsExtra)
        #expect(none.status == 404 && none.text.contains("没有别的 Mac 在备份到这里"), "没有别的 Mac 在写：说清楚，不报内部错 \(none)")
        #expect(await ask("POST", BackupAPI.macs, #"{"choice":"retired","merge":false}"#).status == 200)
    }

    // MARK: 帮手

    /// 旧的那台（MacBook Pro）一天前存了两条、备份过；新的那台（Mac mini）从那一份还原（这里照样收一遍，当作还原来的），
    /// 还原以后删了其中一条（从备份删除过，另存的那份也没了：只靠「还原以前就有」认出是这台删的）
    private func twoMacs(_ disk: URL) async throws -> (pro: D.Mac, mini: D.Mac) {
        let pro = try await M.mac(M.pro, disk)
        pro.clock.pass(days: -1)
        _ = try await collect(pro, "400", "两台都有的")
        _ = try await collect(pro, "401", "这台还原以后删掉的")
        pro.clock.pass(days: 1)
        try await pro.backUp()
        let mini = try await M.mac(M.mini, disk, sharing: pro)
        mini.clock.pass(days: -1)
        _ = try await collect(mini, "400", "两台都有的")
        let (deleted, _) = try await collect(mini, "401", "这台还原以后删掉的")
        mini.clock.pass(days: 1)
        _ = try await mini.library.trash(TrashAPI.Trash(ids: [deleted], trashed: true))
        _ = try await mini.library.purge(TrashAPI.Purge(ids: [deleted]))
        try mini.database.execute("DELETE FROM backup_differences")
        try await mini.backUp()
        return (pro, mini)
    }

    /// 收一条照 X 的结构编的推文，图片都当作下好了；whale 这样的新作者带头像地址
    private func collect(_ mac: D.Mac, _ id: String, _ text: String, handle: String = "tester", photos: Int = 0) async throws -> (item: Int64, folder: String) {
        let tweet = FakeTweets.tweet(id, handle: handle, text: text, media: photos > 0 ? .photos(photos) : .none)
            .setting(["core", "user_results", "result", "avatar", "image_url"], .string("https://pbs.twimg.com/profile_images/\(handle).jpg"))
        _ = try await mac.library.collect(FakeTweets.capture(FakeTweets.collect(root: id, [tweet])))
        let row = try #require(try mac.database.rows("SELECT id, folder FROM items WHERE source_id = ?", [.text(id)]).first)
        let item = try #require(row[0].integer), folder = try #require(row[1].text)
        for name in try mac.database.rows("SELECT name FROM files WHERE item_id = ? AND kind = 'image'", [.integer(item)]).compactMap({ $0[0].text }) {
            try mac.write("\(folder)/图片/\(name)", 3000)
            try mac.database.execute("UPDATE files SET state = 'done' WHERE item_id = ? AND name = ?", [.integer(item), .text(name)])
        }
        await mac.library.relinkContents(item: item)
        return (item, folder)
    }

    /// 文件夹里的每个文件：相对路径 → 内容
    private func inside(_ mac: D.Mac, _ folder: String) throws -> [String: Data] {
        let base = mac.root.appending(path: folder)
        var found: [String: Data] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: base.path) {
            var directory: ObjCBool = false
            if FileManager.default.fileExists(atPath: base.appending(path: path).path, isDirectory: &directory), !directory.boolValue {
                found[path] = try Data(contentsOf: base.appending(path: path))
            }
        }
        return found
    }

    private func ids(_ mac: D.Mac, _ scope: ItemPages.Scope) async throws -> [Int64] {
        try await mac.library.page(scope, at: .newest, limit: 50)?.items.map(\.id) ?? []
    }

    /// 还是差异的：收藏文件夹的最后一段去掉日期
    private func left(_ mac: D.Mac) throws -> [String] {
        try mac.database.rows("SELECT DISTINCT folder FROM backup_differences ORDER BY folder")
            .compactMap { $0[0].text?.split(separator: " ", maxSplits: 1).last.map(String.init) }
    }

    /// 取出来读的那份数据库还剩没剩
    private func scratch(_ mac: D.Mac) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: mac.library.folder(.cache).path)) ?? []).filter { $0.hasPrefix("并入-") }
    }
}
