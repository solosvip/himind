import Foundation
import Shared
import Testing
@testable import Agent

// 「整理备份」里彻底删除的收藏（备份整理第 07 张）：整条恢复、整条从备份删除。restic 是真的，备份到临时文件夹；
// 收藏是照 X 的结构编的推文真收进来的，列表、详情、搜索都照原始数据现算，恢复以后才比得出和删之前一不一样。
@Suite struct TidyWholeTests: TidyTesting {
    @Test("整条恢复：列表、详情、分类、搜索、语义搜索都和删之前一样，文件逐字节一样；不再是差异，做完接着备份一回")
    func restores() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        let destination = try await mac.add(disk)
        try await mac.library.setStoredModel(.semantic, Library.StoredModel(on: true))
        let (item, folder) = try await collect(mac, "500", "鲸鱼座的独角兽", photos: 2)
        let category = try await mac.library.createCategory("海洋").value.id
        _ = try await mac.library.file(CategoryAPI.Filing(ids: [item], category: category, add: true))
        _ = try await mac.library.markReason(ReasonAPI.Marking(id: item, reason: 3, add: true))
        _ = try await mac.library.mark(MarkAPI.Mark(ids: [item], read: true, starred: true))
        let files = try inside(mac, folder)
        let row = try #require(try await listed(mac, item)), detail = try #require(try await mac.library.detail(item))
        try await mac.backUp()
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [item], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [item]))
        try await mac.backUp()
        let whole = try #require(try await mac.library.tidyList(.only).first)
        #expect(whole.whole && whole.folder == folder && whole.title == "鲸鱼座的独角兽" && whole.images == 2, "\(whole)")
        let versions = try await mac.backups.history(id: destination).versions.count

        try await decide(mac, [(.only, folder, .restore)])
        let back = try #require(try mac.database.rows("SELECT id FROM items WHERE folder = ?", [.text(folder)]).first?[0].integer, "收藏回来了")
        #expect(try inside(mac, folder) == files, "文件夹里的逐字节一样")
        var expected = row
        expected.id = back
        #expect(try await listed(mac, back) == expected, "列表里那一行一样：已读、标星、分类、收藏原因、作者、配图、互动数")
        #expect(try mac.database.rows("SELECT item_id FROM reason_touches") == [[.integer(back)]], "原因是用户动过的，AI 照旧不改")
        var shown = detail
        shown.id = back
        #expect(try await mac.library.detail(back) == shown, "详情一样")
        #expect(try await ids(mac, ItemPages.Scope(source: nil, category: category)) == [back], "在原来的分类里")
        #expect(try await ids(mac, ItemPages.Scope(source: nil, search: .init(words: ["独角兽"]))) == [back], "搜得到")
        #expect(try await ids(mac, ItemPages.Scope(source: nil, trash: true)).isEmpty, "不在废纸篓里")
        let index = try SemanticIndex(folder: mac.library.folder(.database).appending(path: SemanticIndex.folderName))
        #expect(try index.queuedItems() == [back], "排进语义搜索马上算")
        #expect(try await counts(mac) == nil, "不再是差异")
        #expect(try await mac.backups.history(id: destination).versions.count == versions + 1, "恢复完接着备份一回")
        #expect(leftovers(mac).isEmpty)

        // 硬记成「整条定了删除」也不删：这条收藏又在资料库里了
        let having = try await mine(disk, folder)
        let last = try #require(having.keys.filter { !$0.hasSuffix(" 留存") }.max())
        try mac.database.execute("""
            INSERT INTO backup_differences (folder, file, url, kind, at, decision, due) VALUES (?, '', '', 'purged', '2020-01-01T00:00:00Z', 'delete', '2020-01-01T00:00:00Z')
            """, [.text(folder)])
        try mac.database.execute("INSERT INTO backup_places (difference, destination, time) SELECT id, ?, ? FROM backup_differences WHERE folder = ? AND file = ''",
                                 [.text(destination), .text(last), .text(folder)])
        try await mac.backUp()
        let after = try await mine(disk, folder)
        #expect(having.allSatisfy { after[$0.key] == $0.value }, "防：收藏回来了，备份里的跟着删了")
    }

    @Test("早先另存的只记了分类编号：那个分类删除以前就有才放回去，编号后来给了新分类的不放")
    func olderRecord() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let (item, folder) = try await collect(mac, "520", "早先删的", photos: 1)
        let kept = try await mac.library.createCategory("留着的").value.id, removed = try await mac.library.createCategory("删掉的").value.id
        for category in [kept, removed] { _ = try await mac.library.file(CategoryAPI.Filing(ids: [item], category: category, add: true)) }
        try await mac.backUp()
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [item], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [item]))
        try mac.database.execute("UPDATE backup_differences SET record = json_remove(record, '$.categories') WHERE folder = ?", [.text(folder)])
        _ = try await mac.library.removeCategory(removed)
        mac.clock.pass(days: 0.0001)
        let reused = try await mac.library.createCategory("新的").value.id
        try #require(reused == removed, "（检查自己的准备：编号给了新分类）")
        try await mac.backUp()

        try await decide(mac, [(.only, folder, .restore)])
        let back = try #require(try mac.database.rows("SELECT id FROM items WHERE folder = ?", [.text(folder)]).first?[0].integer)
        #expect(try await ids(mac, ItemPages.Scope(source: nil, category: kept)) == [back])
        #expect(try await ids(mac, ItemPages.Scope(source: nil, category: reused)).isEmpty)
    }

    @Test("删之前单独删过的图，选了整条恢复也回来；备份以后才下好的备份里没有，改成从原网站看；删了没备份过就彻底删的，不留一个看不见的文件；回来的算单独下载")
    func restoresEarlierRemovals() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let (item, folder) = try await collect(mac, "510", "四张图", photos: 4, done: 3)
        let before = try inside(mac, folder)
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "2.webp"))
        try await mac.backUp()
        try await download(mac, item, folder, "4.webp")
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "1.webp"))
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [item], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [item]))
        try await mac.backUp()
        #expect(try await mac.library.tidyList(.only).map(\.whole) == [true], "一条收藏一行")

        try await decide(mac, [(.only, folder, .restore)])
        let back = try #require(try mac.database.rows("SELECT id FROM items WHERE folder = ?", [.text(folder)]).first?[0].integer)
        #expect(try states(mac, back) == ["1.webp remote 0", "2.webp done 1", "3.webp done 1", "4.webp remote 0"])
        for name in ["2.webp", "3.webp"] { #expect(try mac.data("\(folder)/图片/\(name)") == before["图片/\(name)"], "\(name)") }
        for name in ["1.webp", "4.webp"] { #expect(!FileManager.default.fileExists(atPath: mac.root.appending(path: "\(folder)/图片/\(name)").path), "\(name)") }
        let text = try String(contentsOf: mac.root.appending(path: "\(folder)/内容.md"), encoding: .utf8)
        #expect(text.contains("](图片/2.webp)") && text.contains("](图片/3.webp)") && text.contains("fake-510-1.jpg") && text.contains("fake-510-4.jpg"), "\(text)")
        #expect(try await counts(mac) == nil)
    }

    @Test("编号已给了新存的那条：恢复的另用一个编号，两条各是各的；又收藏过同一条的不重复恢复，写明已有")
    func reused() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let (again, againFolder) = try await collect(mac, "700", "又收藏过", photos: 1)
        let (first, firstFolder) = try await collect(mac, "600", "第一条", photos: 1)
        let category = try await mac.library.createCategory("旧的").value.id
        _ = try await mac.library.file(CategoryAPI.Filing(ids: [first], category: category, add: true))
        try await mac.backUp()
        // 编号是现有最大的加一：先删最后存的那条，新存的就用上它的编号
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [first, again], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [first]))
        let (taken, _) = try await collect(mac, "800", "新的一条", photos: 1)
        try #require(taken == first, "（检查自己的准备：编号又给了新存的那条）")
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [again]))
        let (recollected, recollectedFolder) = try await collect(mac, "700", "又收藏过", photos: 1)
        try #require(recollectedFolder != againFolder, "（检查自己的准备：又收藏的那条另用一个文件夹）")
        let takenFiles = try states(mac, taken)
        try await mac.backUp()

        _ = try await mac.backups.decide([(.only, againFolder, .restore)])
        #expect(try await mac.library.tidyList(.only).first { $0.folder == againFolder }?.problem == "此收藏已重新收藏，资料库中已有", "定的时候就写明，不白取一回")
        #expect(try await mac.backups.state().running == nil)
        try await decide(mac, [(.only, firstFolder, .restore), (.only, againFolder, .restore)])
        let back = try #require(try mac.database.rows("SELECT id FROM items WHERE folder = ?", [.text(firstFolder)]).first?[0].integer)
        #expect(back != taken)
        #expect(try members(mac, back) == ["600"] && members(mac, taken) == ["800"])
        #expect(try await ids(mac, ItemPages.Scope(source: nil, category: category)) == [back], "新存的那条没被放进旧分类")
        #expect(try states(mac, taken) == takenFiles, "新存的那条的图片记录没被动")
        #expect(try await listed(mac, taken)?.lead == "新的一条")
        #expect(try await listed(mac, back)?.lead == "第一条")
        #expect(try mac.database.rows("SELECT id FROM items WHERE source_id = '700'").compactMap { $0[0].integer } == [recollected], "又收藏过的不重复恢复")
        #expect(!FileManager.default.fileExists(atPath: mac.root.appending(path: againFolder).path))
        let left = try #require(try await mac.library.tidyList(.only).first { $0.folder == againFolder })
        #expect(left.problem == "此收藏已重新收藏，资料库中已有", "\(left)")
        #expect(leftovers(mac).isEmpty)
    }

    @Test("整条从备份删除：每一份里都没有这个文件夹，连删之前单独删的图、本机异常的图；核心库、语义索引、撤销记录里都没有它；别的收藏不动")
    func erases() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        try await mac.library.setStoredModel(.semantic, Library.StoredModel(on: true))
        let (item, folder) = try await collect(mac, "900", "要彻底清掉的鲸鱼", photos: 2)
        let (_, otherFolder) = try await collect(mac, "901", "留着的", photos: 1)
        let category = try await mac.library.createCategory("鲸鱼").value.id
        _ = try await mac.library.file(CategoryAPI.Filing(ids: [item], category: category, add: true))
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "1.webp"))
        try mac.delete("\(folder)/图片/2.webp")
        try await mac.backUp()
        #expect(try await counts(mac) == TidyAPI.Counts(only: 1, broken: 1), "（检查自己的准备：删之前还有一处本机异常）")
        let undo = try #require(try await mac.library.trash(TrashAPI.Trash(ids: [item], trashed: true)).undo)
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [item]))
        #expect(try await counts(mac) == TidyAPI.Counts(only: 1), "收藏都没了，本机异常不再单列，跟着整条一起处理")
        try await mac.backUp()
        #expect(try await D.versions(disk).contains { $0.files.contains("\(folder)/图片/1.webp") }, "（检查自己的准备：删之前单独删的图还在备份里）")
        let others = try await mine(disk, otherFolder)

        try await decide(mac, [(.only, folder, .delete)])
        #expect(try await counts(mac)?.deleting == 1)
        try await mac.backUp()
        #expect(try await D.versions(disk).contains { $0.files.contains("\(folder)/内容.md") }, "反悔期内备份照做，不删")
        _ = try await mac.backups.eraseNow([folder])
        await mac.backups.finish()
        #expect(try await D.versions(disk).allSatisfy { !$0.files.contains { $0.hasPrefix(folder + "/") } }, "每一份里都没有它")
        let after = try await mine(disk, otherFolder)
        #expect(others.allSatisfy { after[$0.key] == $0.value }, "别的收藏：原来有它的那几份里一个不少")
        try await intact(disk)
        #expect(try await counts(mac) == nil)
        let 提到 = try mentions(mac, [folder, "要彻底清掉的鲸鱼"])
        #expect(提到.isEmpty, "核心库里没有它：\(提到)")
        let index = try SemanticIndex(folder: mac.library.folder(.database).appending(path: SemanticIndex.folderName))
        #expect(try index.known(item...item).isEmpty && !index.queuedItems().contains(item), "语义索引里没有它")
        await #expect(throws: Rejection.self, "撤销记录里没有它") { _ = try await mac.library.undo(TrashAPI.Undo(undo: undo)) }
    }

    @Test("整条从备份删除，restic 说改好了、其实没改：核对得出来，账不改；能删了接着删掉")
    func verified() async throws {
        let tool = try Tool()
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac(program: tool.program)
        _ = try await mac.add(disk)
        let (item, folder) = try await collect(mac, "910", "核对", photos: 1)
        try await mac.backUp()
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [item], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [item]))
        try await mac.backUp()
        let inside = { try await D.versions(disk).contains { $0.files.contains { $0.hasPrefix(folder + "/") } } }
        try await decide(mac, [(.only, folder, .delete)])
        try tool.set(tool.idle, "rewrite")
        _ = try await mac.backups.eraseNow([folder])
        await mac.backups.finish()
        let message = try await counts(mac)?.eraseMessage
        #expect(message?.hasPrefix("「T7」：核对未通过，仍有") == true, "\(message ?? "没写")")
        #expect(try await counts(mac)?.deleting == 1)
        #expect(try await inside())
        try tool.set(tool.idle, nil)
        _ = try await mac.backups.eraseNow([folder])
        await mac.backups.finish()
        #expect(try await !inside())
        #expect(try await counts(mac) == nil)
    }

    // MARK: - 帮手

    /// 真收一条：配图前 done 张当作下好了（写上编造的内容），回编号和文件夹
    private func collect(_ mac: D.Mac, _ id: String, _ text: String, photos: Int = 0, done: Int? = nil) async throws -> (item: Int64, folder: String) {
        let tweet = FakeTweets.tweet(id, text: text, media: photos > 0 ? .photos(photos) : .none)
        _ = try await mac.library.collect(FakeTweets.capture(FakeTweets.collect(root: id, [tweet])))
        let row = try #require(try mac.database.rows("SELECT id, folder FROM items WHERE source_id = ? ORDER BY id DESC", [.text(id)]).first)
        let item = try #require(row[0].integer), folder = try #require(row[1].text)
        let names = try mac.database.rows("SELECT name FROM files WHERE item_id = ? AND kind = 'image' ORDER BY name", [.integer(item)]).compactMap { $0[0].text }
        for name in names.prefix(done ?? names.count) { try await download(mac, item, folder, name) }
        return (item, folder)
    }

    /// 当作这张图下好了
    private func download(_ mac: D.Mac, _ item: Int64, _ folder: String, _ name: String) async throws {
        try mac.write("\(folder)/图片/\(name)", 3000)
        try mac.database.execute("UPDATE files SET state = 'done', updated_at = ? WHERE item_id = ? AND name = ?",
                                 [.text(CoreDatabase.timestamp(mac.clock.now)), .integer(item), .text(name)])
        await mac.library.relinkContents(item: item)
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

    private func listed(_ mac: D.Mac, _ item: Int64) async throws -> WindowAPI.Item? {
        try await mac.library.page(ItemPages.Scope(source: nil), at: .newest, limit: 50)?.items.first { $0.id == item }
    }

    private func ids(_ mac: D.Mac, _ scope: ItemPages.Scope) async throws -> [Int64] {
        try await mac.library.page(scope, at: .newest, limit: 50)?.items.map(\.id) ?? []
    }

    /// 那里每一份（照时间）里，这个文件夹里有哪些文件；一个都没有的那几份不列
    private func mine(_ disk: URL, _ folder: String) async throws -> [String: Set<String>] {
        var found: [String: Set<String>] = [:]
        for version in try await D.versions(disk) {
            let files = version.files.filter { $0.hasPrefix(folder + "/") }
            if !files.isEmpty { found[version.time + (version.kept ? " 留存" : ""), default: []].formUnion(files) }
        }
        return found
    }

    private func members(_ mac: D.Mac, _ item: Int64) throws -> [String] {
        try mac.database.rows("SELECT member_id FROM item_members WHERE item_id = ? ORDER BY member_id", [.integer(item)]).compactMap { $0[0].text }
    }

    /// 核心库每张表里写着这几段字的：表名
    private func mentions(_ mac: D.Mac, _ words: [String]) throws -> [String] {
        let database = try mac.database
        let tables = try database.rows("SELECT name FROM sqlite_master WHERE type = 'table' AND sql NOT LIKE 'CREATE VIRTUAL%'").compactMap { $0[0].text }
        return try tables.filter { table in
            try database.rows("SELECT * FROM \"\(table)\"").contains { row in row.contains { value in words.contains { value.text?.contains($0) == true } } }
        }
    }
}
