import Foundation
import Shared
import Testing
@testable import Agent

// 「从备份恢复」碰到难办的（备份整理第 05 张）：位置没连上、半路出错、空间不够、备份里没有、大小不对、名字古怪、本机写不进去。顺的那几样在 TidyTests。
@Suite struct TidyTroubleTests: TidyTesting {
    @Test("文件夹名里有 restic 当成通配符、变量、注释的字，有带音标的字：只恢复这一条的，别的一个不取")
    func names() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let odd = ["[a]*", "$HOME", "#!é が", "a"]
        var items: [Int64] = []
        for name in odd { items.append(try await mac.save(name, ["图片/1.webp"])) }
        let before = try odd.map { try mac.data("\(Self.folder($0))/图片/1.webp") }
        try await mac.backUp()
        for item in items { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        try await mac.backUp()
        try await decide(mac, odd.dropLast().map { (.only, Self.folder($0), .restore) })
        for (index, name) in odd.dropLast().enumerated() {
            let file = mac.root.appending(path: "\(Self.folder(name))/图片/1.webp")
            #expect((try? Data(contentsOf: file)) == before[index], "\(name)")
        }
        #expect(try states(mac, items[3]) == ["1.webp remote 0"])
        #expect(try await counts(mac) == TidyAPI.Counts(only: 1))
    }

    @Test("暂存里有上回留下的：不当成这回取到的")
    func stale() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let one = try await mac.save("一条", ["图片/1.webp"]), two = try await mac.save("另一条", ["图片/1.webp"])
        try await mac.backUp()
        for item in [one, two] {
            _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
            try await mac.backUp()
        }
        // 另一条的记成在一条的那份留存版本里：那份里没有它
        let database = try mac.database
        func difference(_ name: String) throws -> Int64 { try #require(database.rows("SELECT id FROM backup_differences WHERE folder = ?", [.text(Self.folder(name))])[0][0].integer) }
        try database.execute("UPDATE backup_places SET time = (SELECT time FROM backup_places WHERE difference = ?) WHERE difference = ?", [.integer(try difference("一条")), .integer(try difference("另一条"))])
        let left = mac.library.tidyStaging.appending(path: "\(Self.folder("另一条"))/图片")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data(count: 3000).write(to: left.appending(path: "1.webp"))
        try await decide(mac, [(.only, Self.folder("另一条"), .restore)])
        #expect(try await mac.library.tidyList(.only).first { $0.title == "另一条" }?.problem == "备份中没有此文件")
        #expect(try states(mac, two) == ["1.webp remote 0"])
    }

    @Test("连着的那个位置里没有、没连上的那个里可能有：等着，不说备份中没有；连上了取得到")
    func elsewhere() async throws {
        let disks = [try BackupTests.temporary("T7"), try BackupTests.temporary("T8")]
        let mac = try await D.mac()
        let first = try await mac.add(disks[0])
        _ = try await mac.add(disks[1])
        let item = try await mac.save("一条", ["图片/1.webp"])
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        try mac.database.execute("UPDATE backup_places SET time = '2020-01-01T00:00:00Z' WHERE destination = ?", [.text(first)])
        let away = disks[1].deletingLastPathComponent().appending(path: "拔了")
        try FileManager.default.moveItem(at: disks[1], to: away)
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try await counts(mac) == TidyAPI.Counts(restoring: 1))
        #expect(try await !mac.backups.continueTidy(), "刚看过没有，不一分钟一回地看")
        try FileManager.default.moveItem(at: away, to: disks[1])
        mac.clock.pass(days: 0.01)
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        #expect(try states(mac, item) == ["1.webp done 1"])
    }

    @Test("收藏换了文件夹（合并、彻底删了没留记录）：写明原因；图和视频地址一样的各放各的；异常的没恢复成、又在 himind 里删了，重新算没定")
    func vanished() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let moved = try await mac.save("换了", ["图片/1.webp"]), same = try await mac.save("一样", ["图片/1.webp", "视频/2.mp4"]), bad = try await mac.save("异常", ["图片/1.webp"])
        try mac.database.execute("UPDATE files SET url = 'https://example.com/一样' WHERE item_id = ?", [.integer(same)])
        let before = try ["图片/1.webp", "视频/2.mp4"].map { try mac.data("\(Self.folder("一样"))/\($0)") }
        try await mac.backUp()
        for item in [moved, same] { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        try mac.delete("\(Self.folder("异常"))/图片/1.webp")
        try await mac.backUp()
        try mac.database.execute("UPDATE items SET folder = ? WHERE id = ?", [.text(Self.folder("新的")), .integer(moved)])
        try mac.database.execute("UPDATE backup_differences SET bytes = 9 WHERE folder = ?", [.text(Self.folder("异常"))])
        try await decide(mac, [(.only, Self.folder("换了"), .restore), (.only, Self.folder("一样"), .restore), (.broken, Self.folder("异常"), .restore)])
        #expect(try await mac.library.tidyList(.only).map(\.problem) == ["此收藏已不在资料库中"])
        #expect(try ["图片/1.webp", "视频/2.mp4"].map { try mac.data("\(Self.folder("一样"))/\($0)") } == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: mac.root.appending(path: "\(Self.folder("一样"))/图片").path) == ["1.webp"])

        #expect(try await mac.library.tidyList(.broken).map(\.problem) == ["备份中的文件大小不符，可能已损坏"])
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [bad]))
        let again = try #require(try await mac.library.tidyList(.only).first { $0.title == "异常" })
        #expect(again.choice == nil && again.problem == nil, "\(again)")
        #expect(try await mac.library.tidyList(.broken).isEmpty)
    }

    @Test("恢复了的告诉窗口、排进语义搜索马上算；本机写不进去的写明原因")
    func tells() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp"]), locked = try await mac.save("写不进", ["图片/1.webp"])
        try await mac.backUp()
        for one in [item, locked] { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [one])) }
        try await mac.backUp()
        try await mac.library.setStoredModel(.semantic, Library.StoredModel(on: true))
        let folder = mac.root.appending(path: "\(Self.folder("写不进"))/图片")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        let before = await mac.library.changes.next(after: 0, instance: nil, hold: .zero)
        try await decide(mac, [(.only, Self.folder("一条"), .restore), (.only, Self.folder("写不进"), .restore)])
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        #expect(await mac.library.changes.next(after: before.seq, instance: before.instance, hold: .zero).changed?.contains(item) == true)
        let index = try SemanticIndex(folder: mac.library.folder(.database).appending(path: SemanticIndex.folderName))
        #expect(try index.next()?.item == item, "马上算的那一队")
        #expect(try index.queued() == 1)
        #expect(try states(mac, locked) == ["1.webp remote 0"])
        let problem = try await mac.library.tidyList(.only).first?.problem
        #expect(problem?.hasPrefix("未能写入本机：") == true, "\(problem ?? "没写")")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test("异常的后来又重新下载过、重新抓取过：本机的是新的，不拿备份里的盖掉")
    func newer() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp", "图片/2.webp"])
        let before = try mac.data("\(Self.folder("一条"))/图片/2.webp")
        try await mac.backUp()
        for file in ["图片/1.webp", "图片/2.webp", ".原始数据.json"] { try mac.delete("\(Self.folder("一条"))/\(file)") }
        mac.clock.pass(days: 0.1)
        try await mac.backUp()
        #expect(try await counts(mac) == TidyAPI.Counts(broken: 1))
        mac.clock.pass(days: 0.1)
        try mac.write("\(Self.folder("一条"))/图片/1.webp", 777)
        try mac.database.execute("UPDATE files SET updated_at = ? WHERE item_id = ? AND name = '1.webp'", [.text(CoreDatabase.timestamp(mac.clock.now)), .integer(item)])
        try mac.write("\(Self.folder("一条"))/.原始数据.json", 55)
        try await decide(mac, [(.broken, Self.folder("一条"), .restore)])
        #expect(try mac.data("\(Self.folder("一条"))/图片/1.webp").count == 777)
        #expect(try mac.data("\(Self.folder("一条"))/.原始数据.json").count == 55)
        #expect(try mac.data("\(Self.folder("一条"))/图片/2.webp") == before, "没重新下载的照样恢复")
        #expect(try await counts(mac) == nil)
    }

    @Test("恢复了一半停下：已经恢复的留着，接着备份一回，剩下的写明原因、过一会儿接着做")
    func half() async throws {
        let disk = try BackupTests.temporary("T7")
        let tool = try Tool()
        let mac = try await D.mac(program: tool.program)
        let id = try await mac.add(disk)
        let one = try await mac.save("一条", ["图片/1.webp"]), two = try await mac.save("另一条", ["图片/1.webp"])
        try await mac.backUp()
        // 分两回删：两条在两份留存版本里，各取一回
        for item in [one, two] {
            _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
            try await mac.backUp()
        }
        let versions = try await mac.backups.history(id: id).versions.count
        try tool.set(tool.broken, "restore 2")
        try await decide(mac, [(.only, Self.folder("一条"), .restore), (.only, Self.folder("另一条"), .restore)])
        #expect(try [one, two].flatMap { try states(mac, $0) }.sorted() == ["1.webp done 1", "1.webp remote 0"])
        #expect(try await counts(mac) == TidyAPI.Counts(restoring: 1, message: "「T7」：假装出错"))
        #expect(try await mac.backups.history(id: id).versions.count == versions + 1, "恢复了的，接着备份一回")
        try tool.set(tool.broken, nil)
        mac.clock.pass(days: 0.01)
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        #expect(try await counts(mac) == nil)
    }

    @Test("备份位置没连上：等着，不算没做成，连上以后自己做；两个位置里都有的，从连着的那个取")
    func unplugged() async throws {
        let disks = [try BackupTests.temporary("T7"), try BackupTests.temporary("T8")]
        let mac = try await D.mac()
        for disk in disks { _ = try await mac.add(disk) }
        let one = try await mac.save("一条", ["图片/1.webp"]), two = try await mac.save("另一条", ["图片/1.webp"])
        try await mac.backUp()
        for item in [one, two] { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        try await mac.backUp()
        let away = disks.map { $0.deletingLastPathComponent().appending(path: "拔了") }
        try FileManager.default.moveItem(at: disks[0], to: away[0])
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try states(mac, one) == ["1.webp done 1"], "T7 拔了，从 T8 取")

        try FileManager.default.moveItem(at: disks[1], to: away[1])
        try await decide(mac, [(.only, Self.folder("另一条"), .restore)])
        #expect(try await counts(mac) == TidyAPI.Counts(restoring: 1), "都没连着：等着")
        #expect(try await !mac.backups.continueTidy(), "没连着不空跑")
        try FileManager.default.moveItem(at: away[0], to: disks[0])
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        #expect(try states(mac, two) == ["1.webp done 1"])
        #expect(try await counts(mac) == nil)
    }

    @Test("做不了的：大小不符、备份里没有、重新抓取过说不准是哪张，写明原因、不自己反复试；重选一回再试；restic 出错的过十分钟自己再来")
    func problems() async throws {
        let disk = try BackupTests.temporary("T7")
        let tool = try Tool()
        let mac = try await D.mac(program: tool.program)
        _ = try await mac.add(disk)
        let names = ["大小", "没有", "说不准", "好的", "出错"]
        var items: [Int64] = []
        for name in names { items.append(try await mac.save(name, ["图片/1.webp"])) }
        try await mac.backUp()
        for item in items { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        try await mac.backUp()
        let database = try mac.database
        try database.execute("UPDATE backup_differences SET bytes = 9 WHERE folder = ?", [.text(Self.folder("大小"))])
        try database.execute("UPDATE backup_places SET time = '2020-01-01T00:00:00Z' WHERE difference = (SELECT id FROM backup_differences WHERE folder = ?)", [.text(Self.folder("没有"))])
        try database.execute("UPDATE backup_differences SET url = '' WHERE folder = ?", [.text(Self.folder("说不准"))])
        try await decide(mac, names.dropLast().map { (.only, Self.folder($0), .restore) })
        let found = try await Dictionary(uniqueKeysWithValues: mac.library.tidyList(.only).map { ($0.title, $0.problem) })
        #expect(found == ["大小": "备份中的文件大小不符，可能已损坏", "没有": "备份中没有此文件", "说不准": "此收藏重新抓取过，无法确认此文件对应的图片或视频", "出错": nil])
        #expect(try await counts(mac) == TidyAPI.Counts(only: 1, failed: 3))
        #expect(try states(mac, items[3]) == ["1.webp done 1"], "别的照样恢复")
        #expect(!FileManager.default.fileExists(atPath: mac.root.appending(path: "\(Self.folder("大小"))/图片/1.webp").path))
        mac.clock.pass(days: 1)
        #expect(try await !mac.backups.continueTidy(), "写明原因的不自己反复试")

        try database.execute("UPDATE backup_differences SET bytes = 3000 WHERE folder = ?", [.text(Self.folder("大小"))])
        try await decide(mac, [(.only, Self.folder("大小"), .restore)])
        #expect(try states(mac, items[0]) == ["1.webp done 1"], "重选一回再试")

        try tool.set(tool.broken, "restore")
        try await decide(mac, [(.only, Self.folder("出错"), .restore)])
        #expect(try await counts(mac)?.message == "「T7」：假装出错")
        #expect(try await counts(mac)?.restoring == 1, "过一会儿能好的不算没做成")
        try tool.set(tool.broken, nil)
        let tried = tool.count("restore")
        #expect(try await !mac.backups.continueTidy() && tool.count("restore") == tried, "不一分钟一回地试")
        mac.clock.pass(days: 0.01)
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        #expect(try states(mac, items[4]) == ["1.webp done 1"])
        #expect(try await counts(mac) == TidyAPI.Counts(failed: 2))
    }

    @Test("本机空间不够：一个也不取，写明原因，腾出来以后重选一回马上做，不用等")
    func noRoom() async throws {
        let disk = try BackupTests.temporary("T7")
        let tool = try Tool()
        let mac = try await D.mac(program: tool.program)
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp"])
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        try mac.database.execute("UPDATE backup_differences SET bytes = 1000000000000000")
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try await counts(mac) == TidyAPI.Counts(restoring: 1, message: "「T7」：本机储存空间不足"))
        #expect(tool.count("restore") == 0)
        try mac.database.execute("UPDATE backup_differences SET bytes = 3000")
        #expect(try await !mac.backups.continueTidy(), "自己接着做要过一会儿")
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try states(mac, item) == ["1.webp done 1"])
    }
}
