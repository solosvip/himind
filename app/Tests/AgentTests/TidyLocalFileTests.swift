import Foundation
import Shared
import Testing
@testable import Agent

// 拖进来的文件也归备份整理管（电脑上的文件第 05 张）：原件丢了、坏了报得出来，用户自己改过的不报；彻底删除以后从备份找得回来；
// 同一个文件又收过一遍的不恢复出两条；从备份删只删那一条。restic 是真的。
// 防：原件在备份整理里看不见——丢了不说、删了以后整理备份里没有，过期清旧版本时备份里最后那份也清掉了。
@Suite struct TidyLocalFileTests: TidyTesting {
    @Test("原件丢了、坏了报得出来，自己改过的不报；恢复回来一个字节不差，改过的那份不动（视频、图片、文件各三份）")
    func lostDamagedEdited() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        var lost: [Dragged] = [], broken: [Dragged] = [], edited: [Dragged] = []
        for kind in Kind.allCases {
            lost.append(try await drag(mac, kind, 0))
            broken.append(try await drag(mac, kind, 1))
            edited.append(try await drag(mac, kind, 2))
        }
        try await mac.backUp()
        #expect(try await mac.library.differences().isEmpty)

        for one in lost { try mac.delete(one.path) }
        for one in broken { try damage(mac, one.path) }
        for one in edited { try (one.data + Data("\n后来改的".utf8)).write(to: mac.root.appending(path: one.path)) }
        try await mac.backUp()
        let expected = Dictionary(uniqueKeysWithValues: lost.map { ($0.key, "missing") } + broken.map { ($0.key, "damaged") })
        #expect(try await mac.differences() == expected)
        // 留存版本里留着原来那一份（过期清旧版本时清不掉它），改过的不单独留
        let kept = Set(try await D.versions(disk).filter(\.kept).flatMap(\.files))
        #expect((lost + broken).allSatisfy { kept.contains($0.path) } && edited.allSatisfy { !kept.contains($0.path) }, "\(kept.sorted())")
        let listed = try await mac.backups.tidyList(.broken).items
        #expect(listed.map { "\($0.source) \($0.images) \($0.videos) \($0.files)" }.sorted()
            == ["file 0 0 1", "file 0 0 1", "image 1 0 0", "image 1 0 0", "video 0 1 0", "video 0 1 0"])

        try await decide(mac, (lost + broken).map { (.broken, $0.folder, .restore) })
        for one in lost + broken { #expect((try? mac.data(one.path)) == one.data, "\(one.path)") }
        for one in edited { #expect(try mac.data(one.path) == one.data + Data("\n后来改的".utf8), "\(one.path)") }
        let left = try await mac.differences()
        #expect(left.isEmpty, "防：换回来的好文件又被当成坏了，下一回恢复就拿坏的那份盖掉它 \(left)")
    }

    @Test("原件丢了、坏了：这一条的详情说原件只在备份里（电脑上的文件第 05 张），坏了的另标出来，纯文本一样有；恢复回来就不说了")
    func detailSaysLost() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let one = try await drag(mac, "丢了的.md", Data("# 要找回来的\n".utf8))
        let two = try await drag(mac, "坏了的.txt", Data("纯文本也一样\n".utf8))
        try await mac.backUp()
        #expect(try await mac.library.document(one.id)?.backup == nil)
        try mac.delete(one.path)
        try damage(mac, two.path)
        try await mac.backUp()
        let lost = try await mac.library.document(one.id)?.backup, broken = try await mac.library.document(two.id)?.backup
        #expect(lost?.original == true && lost?.damaged == nil)
        #expect(broken?.original == true && broken?.damaged == true, "防：坏了的也写成已丢失")
        try await decide(mac, [(.broken, one.folder, .restore), (.broken, two.folder, .restore)])
        #expect(try await mac.library.document(one.id)?.backup == nil)
        #expect(try await mac.library.document(two.id)?.backup == nil)
    }

    @Test("记下坏了以后自己又改过：恢复时本机这份不被备份里的盖掉")
    func editedAfterDamage() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let one = try await drag(mac, .file, 0)
        try await mac.backUp()
        try damage(mac, one.path)
        try await mac.backUp()
        #expect(try await mac.differences() == [one.key: "damaged"])

        let mine = Data("# 我刚改的\n".utf8)
        try mine.write(to: mac.root.appending(path: one.path))
        try await decide(mac, [(.broken, one.folder, .restore)])
        #expect(try mac.data(one.path) == mine)
        #expect(try await mac.backups.tidyList(.broken).items.isEmpty)
    }

    @Test("坏了以后又坏一回、又被删掉、或者自己把好的放了回去：恢复以后本机都是好的那一份")
    func brokenAgain() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let twice = try await drag(mac, .file, 0), gone = try await drag(mac, .file, 1), back = try await drag(mac, .file, 2)
        let saved = mac.root.appending(path: back.path)
        let changed = try #require(try FileManager.default.attributesOfItem(atPath: saved.path)[.modificationDate] as? Date)
        try await mac.backUp()
        for one in [twice, gone, back] { try damage(mac, one.path) }
        try await mac.backUp()
        try damage(mac, twice.path, at: 2)
        try mac.delete(gone.path)
        try back.data.write(to: saved)
        try FileManager.default.setAttributes([.modificationDate: changed], ofItemAtPath: saved.path)
        try await mac.backUp()

        try await decide(mac, [twice, gone, back].map { (.broken, $0.folder, .restore) })
        #expect(try mac.data(twice.path) == twice.data, "防：从已经坏了的那一份取回来")
        #expect(try mac.data(gone.path) == gone.data, "防：坏了以后删掉，取回来的还是坏的")
        #expect(try mac.data(back.path) == back.data, "防：拿坏的那份盖掉用户放回来的好文件")
        let left = try await mac.differences()
        #expect(left.isEmpty, "\(left)")
    }

    @Test("自己改过、后来又读不出的原件：恢复时不盖掉，也不当办完了，写明原因")
    func editedThenUnreadable() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let one = try await drag(mac, .file, 0)
        try await mac.backUp()
        let mine = Data("# 我刚改的\n".utf8), file = mac.root.appending(path: one.path)
        try mine.write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path) }
        try await mac.backUp(ok: false)
        #expect(try await mac.differences() == [one.key: "damaged"])

        try await decide(mac, [(.broken, one.folder, .restore)])
        let left = try await mac.backups.tidyList(.broken).items
        #expect(left.first?.problem == "本机这份无法读取，与备份中的不是同一版本，请先移走", "\(left)")
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        #expect(try Data(contentsOf: file) == mine)
    }

    @Test("彻底删除以后：整理备份里列得出是哪一个、是什么，找回来那一条打开就是那个文件（视频、图片、文件各一条）")
    func purgedComesBack() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        var items: [Dragged] = []
        for kind in Kind.allCases { items.append(try await drag(mac, kind, 0)) }
        try await mac.backUp()
        try await purge(mac, items)
        try await mac.backUp()
        #expect(try await mac.differences() == Dictionary(uniqueKeysWithValues: items.map { (($0.folder as NSString).lastPathComponent + " ", "purged") }))
        let listed = try await mac.backups.tidyList(.only).items
        #expect(listed.map { "\($0.source) \($0.title) \($0.images) \($0.videos) \($0.files) \($0.whole)" }.sorted()
            == ["file 笔记0 0 0 1 true", "image 照片0 1 0 0 true", "video 片段0 0 1 0 true"])

        try await decide(mac, items.map { (.only, $0.folder, .restore) })
        for one in items {
            let back = try #require(try item(mac, one.folder), "\(one.folder)")
            let original = try #require(try await mac.library.localOriginal(back))
            #expect(try Data(contentsOf: original) == one.data)
            let opened = try #require(try await mac.library.openLocalFile(back))
            #expect(try opened.file.readToEnd() == one.data)
        }
        #expect(try await mac.backups.tidyList(.only).items.isEmpty)
    }

    @Test("彻底删除以后同一个文件又收过一遍：恢复时写明资料库中已有，不多出一条；一样大、内容不同的另一份不拦")
    func addedAgain() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let first = try await drag(mac, .file, 0)
        let other = try await drag(mac, "别的.md", Data("# 甲甲甲甲\n".utf8))
        try await mac.backUp()
        try await purge(mac, [first, other])
        try await mac.backUp()
        let again = try await drag(mac, .file, 0)
        let lookalike = try await drag(mac, "别的.md", Data("# 乙乙乙乙\n".utf8))
        try #require(again.folder != first.folder, "（检查自己的准备：又收的那份另起一个文件夹）")
        try await mac.backUp()

        try await decide(mac, [(.only, first.folder, .restore), (.only, other.folder, .restore)])
        #expect(try item(mac, first.folder) == nil && !FileManager.default.fileExists(atPath: mac.root.appending(path: first.folder).path))
        let left = try await mac.backups.tidyList(.only).items
        #expect(left.map(\.folder) == [first.folder] && left.first?.problem == "此收藏已重新收藏，资料库中已有", "\(left)")
        #expect(try item(mac, other.folder) != nil && item(mac, lookalike.folder) != nil, "内容不同的照恢复")
    }

    @Test("从备份删除一条彻底删除的拖进来的文件：只删它的，别的文件在备份里原样")
    func eraseOnlyThisOne() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let gone = try await drag(mac, .image, 0), stays = try await drag(mac, .image, 1)
        try await mac.backUp()
        try await purge(mac, [gone])
        try await mac.backUp()
        try await decide(mac, [(.only, gone.folder, .delete)])
        _ = try await mac.backups.eraseNow([gone.folder])
        await mac.backups.finish()
        try await mac.backUp()
        let files = try await D.versions(disk).map(\.files)
        #expect(!files.contains { $0.contains { $0.hasPrefix(gone.folder + "/") } }, "\(files)")
        #expect(files.allSatisfy { $0.contains(stays.path) })
    }

    @Test("老资料库里没有 local_files 这张表（旧 Mac 的数据库并进来时会遇到）：照样记得下一条收藏的那份记录")
    func oldLibrary() async throws {
        let mac = try await D.mac()
        let id = try await mac.save("老的", ["图片/1.webp"])
        let database = try mac.database
        try database.execute("DROP TABLE local_files")
        #expect(try PurgedRecords.parts(of: id, in: database).contains("\"local_files\":[]"))
    }

    // MARK: 准备

    enum Kind: CaseIterable { case video, image, file }

    /// 第 n 份某一种：内容各不相同，同一个 n 每回一样
    private func drag(_ mac: D.Mac, _ kind: Kind, _ n: Int) async throws -> Dragged {
        switch kind {
        case .video: try await drag(mac, "片段\(n).mp4", try await FakeImageServer.makeClip(frames: 10 + n))
        case .image: try await drag(mac, "照片\(n).jpg", try #require(FakeImageServer.image(64 + n * 8, 48, .jpeg)))
        case .file: try await drag(mac, "笔记\(n).md", Data("# 笔记 \(n)\n\n\(String(repeating: "按意思搜得到的一句话。", count: n + 1))\n".utf8))
        }
    }

    /// 坏了：中间（或者第 at 个）字节变了，大小和修改时间都没动
    private func damage(_ mac: D.Mac, _ path: String, at: Int? = nil) throws {
        let file = mac.root.appending(path: path)
        let changed = try #require(try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date)
        var data = try Data(contentsOf: file)
        data[at ?? data.count / 2] ^= 0xff
        try data.write(to: file)
        try FileManager.default.setAttributes([.modificationDate: changed], ofItemAtPath: file.path)
    }

    private func item(_ mac: D.Mac, _ folder: String) throws -> Int64? {
        try mac.database.rows("SELECT id FROM items WHERE folder = ?", [.text(folder)]).first?[0].integer
    }
}
