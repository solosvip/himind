import Foundation
import Shared
import Testing
@testable import Agent

// 拖进来的文件夹叫「日期 文件名」，只在一台 Mac 上避重名：并入旧 Mac 时认「是不是同一个」看内容、不看文件夹名（电脑上的文件第 07 张）。
// restic 是真的。防：两台同一天各拖进一个同名的不同文件，旧 Mac 那个被当成重复悄悄跳过。
@Suite struct MergeLocalFileTests: TidyTesting {
    typealias M = BackupMacsTests

    @Test("两台同一天各拖进同名、内容不同的图和笔记：并入后两份都在，后来的那份文件夹名加序号；内容一样的不多出一条")
    func sameName() async throws {
        let disk = try BackupTests.temporary("T7")
        let (pro, mini) = try await twoMacs(disk)
        let photo = try await drag(mini, "照片.jpg", try #require(FakeImageServer.image(64, 48, .jpeg)))
        let note = try await drag(mini, "笔记.md", Data("# 这台的\n".utf8))
        let shared = try await drag(mini, "一样.md", Data("# 两台都拖过\n".utf8))
        let theirPhoto = try await drag(pro, "照片.jpg", try #require(FakeImageServer.image(96, 48, .jpeg)))
        let theirNote = try await drag(pro, "笔记.md", Data("# 那台的，长一些\n".utf8))
        _ = try await drag(pro, "一样.md", shared.data)
        try #require(theirPhoto.folder == photo.folder && theirNote.folder == note.folder, "（检查自己的准备：两台起的文件夹名一样）")

        try await merge(pro, into: mini)
        let got = try originals(mini)
        #expect(Set(got.map(\.data)) == [photo.data, note.data, shared.data, theirPhoto.data, theirNote.data], "\(got.map(\.folder))")
        #expect(got.count == 5, "防：内容一样的又多出一条 \(got.map(\.folder))")
        #expect(got.contains { $0.folder == photo.folder + " 2" && $0.data == theirPhoto.data })
        #expect(got.contains { $0.folder == note.folder + " 2" && $0.data == theirNote.data })
        #expect(try await mini.backups.tidyList(.only).items.isEmpty)
        try await mini.backUp()
        let left = try await mini.differences()
        #expect(left.isEmpty, "\(left)")
    }

    @Test("旧 Mac 上放进图片分类的图片：并过来放进这台图片那一套里同名的，没有的建在那一套里；共用的分类里同名的不沾")
    func imageCategories() async throws {
        let disk = try BackupTests.temporary("T7")
        let (pro, mini) = try await twoMacs(disk)
        for name in ["海报", "表情"] { _ = try await mini.library.createCategory(name) }
        let photo = try await drag(pro, "一张.jpg", try #require(FakeImageServer.image(80, 48, .jpeg)))
        let poster = try #require(try await pro.library.categories().categories.first { $0.source == "image" && $0.name == "海报" }).id
        let face = try await pro.library.createCategory("表情", for: "image").value.id
        for category in [poster, face] { _ = try await pro.library.file(CategoryAPI.Filing(ids: [photo.id], category: category, add: true)) }
        try await merge(pro, into: mini)
        let inside = try mini.database.rows("SELECT c.source, c.name FROM item_categories JOIN categories c ON c.id = category_id ORDER BY c.position")
        #expect(inside == [[.text("image"), .text("海报")], [.text("image"), .text("表情")]])
        let shared = try await mini.library.categories().categories.filter { $0.source == nil }.map(\.name)
        #expect(shared == ["海报", "表情"], "防：在共用的那一套里又建一个 \(shared)")
    }

    @Test("这台彻底删除过的：旧 Mac 上同名的另一个文件照常并过来；就是删掉的那个文件的，不带回来")
    func purgedHere() async throws {
        let disk = try BackupTests.temporary("T7")
        let (pro, mini) = try await twoMacs(disk)
        let other = try await drag(mini, "删过同名的.md", Data("# 这台删掉的\n".utf8))
        let same = try await drag(mini, "就是它.jpg", try #require(FakeImageServer.image(80, 48, .jpeg)))
        try await mini.backUp()
        try await purge(mini, [other, same])
        let theirs = try await drag(pro, "删过同名的.md", Data("# 旧 Mac 上另一份，内容不同\n".utf8))
        _ = try await drag(pro, "就是它.jpg", same.data)

        try await merge(pro, into: mini)
        let got = try originals(mini)
        #expect(got.map(\.data) == [theirs.data], "\(got.map(\.folder))")
        let waiting = try await mini.backups.tidyList(.only).items
        #expect(waiting.map(\.folder).sorted() == [other.folder, same.folder].sorted() && waiting.allSatisfy { $0.problem == nil },
                "这台删掉的两条还在备份里，原样列着：\(waiting)")
    }

    @Test("并过来时改了名、还没取回的，和这台跟它同名的：不能从备份删除；绕过界面改成删除、到了期也不删，旧 Mac 那两个在备份里都还在")
    func renamedNotErased() async throws {
        let disk = try BackupTests.temporary("T7")
        let (pro, mini) = try await twoMacs(disk)
        let own = try await drag(mini, "照片.jpg", try #require(FakeImageServer.image(64, 48, .jpeg)))
        // 旧 Mac 先拖进叫「照片 2」的、再拖「照片」：并过来新的在前，「照片」先占走「照片 2」这个名字
        let second = try await drag(pro, "照片 2.jpg", try #require(FakeImageServer.image(96, 48, .jpeg)))
        let first = try await drag(pro, "照片.jpg", try #require(FakeImageServer.image(112, 48, .jpeg)))
        // 对照：这台自己删掉、选了从备份删除的另一个，该删干净（证明这一回真的删过东西）
        let gone = try await drag(mini, "删掉的.md", Data("# 这台不要了\n".utf8))
        try await mini.backUp()
        try await purge(mini, [own, gone])
        try await pro.backUp()
        try await mini.backUp()
        // 旧 Mac 答了「已不用、并入」，只记下、没取回：和硬盘拔了、空间不够没放成一样
        _ = try await mini.backups.merge()
        try await mini.library.retireBackupOthers()
        // 另一台还在写的时候不比对；已不用以后再备份一回，比出删掉的那两条在备份里的哪一份（删除只认记下了位置的）
        try await mini.backUp()
        let names = "SELECT folder || ' ← ' || json_extract(record, '$.from_folder') FROM backup_differences ORDER BY folder"
        let queued = try mini.database.rows(names).compactMap { $0[0].text }
        try #require(first.folder == own.folder && queued == ["\(second.folder) ← \(first.folder)", "\(second.folder) 2 ← \(second.folder)"],
                     "（检查自己的准备）\(queued)")

        for (folder, name) in [(second.folder, first.name), (second.folder + " 2", second.name)] {
            await refused("「\(name)」来自另一台 Mac，无法单独从备份删除") { _ = try await mini.backups.decide([(.only, folder, .delete)]) }
        }
        await refused("另一台 Mac 的同名文件尚未取回，取回后才能从备份删除「\(own.name)」") {
            _ = try await mini.backups.decide([(.only, own.folder, .delete)])
        }

        // 绕过上面那一道：直接把记录改成删除、已经到期（没改名的那条留在备份，免得「先恢复完再删」替它挡住）
        try mini.database.execute("UPDATE backup_differences SET decision = CASE folder WHEN ? THEN 'keep' ELSE 'delete' END, problem = NULL, due = ?",
                                  [.text(second.folder + " 2"), .text(CoreDatabase.timestamp(mini.clock.now.addingTimeInterval(-60)))])
        _ = try await mini.backups.eraseNow([own.folder, second.folder, gone.folder])
        await mini.backups.finish()
        let versions = try await D.versions(disk)
        #expect(!versions.contains { $0.files.contains(gone.path) }, "对照那一个没删掉，这一回根本没删东西")
        let theirs = Set(versions.filter { $0.tags.contains(M.pro.tag) }.flatMap(\.files))
        #expect(theirs.contains(first.path) && theirs.contains(second.path), "\(theirs.sorted())")
    }

    @Test("整条恢复时同名文件夹里是别的东西：换个文件夹名放回去，原来那个文件夹不动（图片、文件各一条）")
    func restoreBesideLeftover() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let photo = try await drag(mac, "撞名.jpg", try #require(FakeImageServer.image(72, 48, .jpeg)))
        let note = try await drag(mac, "撞名.md", Data("# 要找回来的\n".utf8))
        try await mac.backUp()
        try await purge(mac, [photo, note])
        try await mac.backUp()
        for one in [photo, note] {
            let folder = mac.root.appending(path: one.folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("自己放的".utf8).write(to: folder.appending(path: "别的.txt"))
        }

        try await decide(mac, [photo, note].map { (.only, $0.folder, .restore) })
        let got = try originals(mac)
        #expect(Set(got.map(\.folder)) == [photo.folder + " 2", note.folder + " 2"], "\(got.map(\.folder))")
        #expect(Set(got.map(\.data)) == [photo.data, note.data])
        for one in [photo, note] {
            #expect(try mac.data(one.folder + "/别的.txt") == Data("自己放的".utf8))
        }
        #expect(try await mac.backups.tidyList(.only).items.isEmpty)
        // 再备份、再比一回：原来的旧名字不能又冒出来说「只在备份里有」。两栏各有一个「撞名」，按末级名字归的 differences() 装不下，直接查
        try await mac.backUp()
        let left = try await mac.library.differences()
        #expect(left.isEmpty, "\(left.map(\.folder))")
        #expect(try await mac.backups.tidyList(.only).items.isEmpty)
    }

    @Test("彻底删除拖进来的文件：回话时列表里、原处都没有了；后台算完把校验值记进另存的那份，缓存里不留")
    func discarded() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let one = try await drag(mac, "要删的.jpg", try #require(FakeImageServer.image(88, 48, .jpeg)))
        try await mac.backUp()
        let copy = try BackupTests.temporary("对照").appending(path: one.name)
        try one.data.write(to: copy)

        _ = try await mac.library.trash(TrashAPI.Trash(ids: [one.id], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [one.id]))
        #expect(try mac.database.rows("SELECT 1 FROM items").isEmpty)
        #expect(!FileManager.default.fileExists(atPath: mac.root.appending(path: one.folder).path))

        await mac.library.finishDiscarding()
        let sql = "SELECT json_extract(record, '$.local_files[0].sha256') FROM backup_differences WHERE folder = ?"
        #expect(try mac.database.rows(sql, [.text(one.folder)]).first?[0].text == FileDownload.hash(copy))
        let aside = mac.library.folder(.cache).appending(path: Library.discardingFolder)
        #expect(try FileManager.default.contentsOfDirectory(atPath: aside.path).isEmpty, "防：删掉的原件还躺在缓存里")
    }

    @Test("上回彻底删除没收拾完就退出的，开起来时删掉")
    func leftover() throws {
        let root = try BackupTests.temporary("资料库")
        let left = root.appending(path: Library.Area.cache.rawValue).appending(path: Library.discardingFolder).appending(path: "上回的")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data("删了一半".utf8).write(to: left.appending(path: "原件.md"))
        _ = try Library(root: root)
        #expect(!FileManager.default.fileExists(atPath: left.path))
    }

    // MARK: 准备

    /// 旧的那台（MacBook Pro）先备份过一回；新的那台（Mac mini）当作从它还原来的
    private func twoMacs(_ disk: URL) async throws -> (pro: D.Mac, mini: D.Mac) {
        let pro = try await M.mac(M.pro, disk)
        try await pro.backUp()
        let mini = try await M.mac(M.mini, disk, sharing: pro)
        return (pro, mini)
    }

    /// 旧的那台不用了，把它多存的并进来
    private func merge(_ pro: D.Mac, into mini: D.Mac) async throws {
        try await pro.backUp()
        try await mini.backUp()
        _ = try await mini.backups.decideMacs(.retired, merge: true)
        await mini.backups.finish()
    }

    /// 资料库里拖进来的每一个：文件夹、内容
    private func originals(_ mac: D.Mac) throws -> [(folder: String, data: Data)] {
        try mac.database.rows("SELECT folder, name FROM local_files JOIN items ON items.id = item_id ORDER BY folder").map { row in
            let folder = try #require(row[0].text), name = try #require(row[1].text)
            return (folder, try mac.data(folder + "/" + name))
        }
    }
}
