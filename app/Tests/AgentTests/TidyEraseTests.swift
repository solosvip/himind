import Foundation
import Shared
import Testing
@testable import Agent

// 「整理备份」的从备份删除（备份整理第 06 张）：restic 是真的，备份到临时文件夹，删完用 restic 自己一份一份列出来对。
// 这里是该删的删干净、不该删的一个不动；连不上、半路停下、删不掉这些在 TidyEraseTroubleTests。
@Suite struct TidyEraseTests: TidyTesting {
    @Test("7 天以后才删：期限前一个不动；删了每一份里都没有，别的一个不少，备份完好，空间腾出来，还能接着备份、演练")
    func erases() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        let id = try await mac.add(disk)
        let names = ["图片/1.webp", "图片/2.webp", "视频/3.mp4"]
        let one = try await mac.save("一条", names, bytes: 60_000), kept = try await mac.save("留着", names), here = try await mac.save("没删", names)
        try await mac.backUp()
        for item in [one, kept] { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        try await mac.backUp()
        let before = mac.clock.now
        try await decide(mac, [(.only, Self.folder("一条"), .delete), (.only, Self.folder("留着"), .keep)])
        let row = try #require(try await mac.library.tidyList(.only).first { $0.title == "一条" })
        let due = try #require(row.due)
        #expect(row.choice == .delete && abs(due.timeIntervalSince(before) - 7 * 86_400) < 60, "\(row)")
        #expect(try await counts(mac) == TidyAPI.Counts(kept: 1, deleting: 1, due: due))
        mac.clock.pass(days: 6.99)
        #expect(try await !mac.backups.continueTidy(), "防：反悔期内就删")
        try await mac.backUp()
        #expect(try await left(disk, "一条").contains { Set(names).isSubset(of: $0) })

        mac.clock.pass(days: 0.02)
        let size = Self.size(disk)
        #expect(try await mac.backups.continueTidy(), "到了期限自己开始，先备份一回")
        await mac.backups.finish()
        let rest = [".原始数据.json", "内容.md"]
        let files = try await left(disk, "一条")
        #expect(files.allSatisfy { $0 == rest || $0.isEmpty }, "\(files)")
        let others = try await left(disk, "留着")
        #expect(others.contains { Set(names).isSubset(of: $0) }, "\(others)")
        #expect(try await left(disk, "没删").filter { !$0.isEmpty }.allSatisfy { $0 == (rest + names).sorted() })
        #expect(try await mac.library.tidyList(.only).map(\.title) == ["留着"])
        #expect(try await counts(mac) == TidyAPI.Counts(kept: 1))
        #expect(Self.size(disk) < size - 170_000, "空间真的腾出来")
        let erased = try #require(try await mac.backups.state().destinations.first?.erased)
        #expect(erased.files == 3 && (erased.bytes ?? 0) >= 180_000 && erased.at >= due, "\(erased)")
        #expect(try await mac.backups.state().running == nil)
        #expect(leftovers(mac).isEmpty)
        try await intact(disk)
        // 接着备份、演练都好；没删的还取得回来，删了的不会再冒出来
        try await mac.backUp()
        _ = try await mac.backups.startDrill(id: id)
        await mac.backups.finish()
        #expect(try await mac.backups.state().destinations.first?.drill?.ok == true)
        #expect(try await mac.library.tidyList(.only).map(\.title) == ["留着"])
        try await decide(mac, [(.only, Self.folder("留着"), .restore)])
        #expect(try states(mac, kept).allSatisfy { $0.contains("done") } && states(mac, here).allSatisfy { $0.contains("done") })
        #expect(try await counts(mac) == nil)
    }

    private static func size(_ disk: URL) -> Int {
        (FileManager.default.enumerator(at: disk, includingPropertiesForKeys: [.fileSizeKey])?.allObjects as? [URL] ?? [])
            .reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    @Test("立即删除：每一份旧版本、留存版本里都去掉；没有它的那几份编号不变（没重写）")
    func now() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        try await mac.save("别的", ["图片/1.webp"])
        try await mac.backUp()
        // 删的两个和一个 15 MB 的挤在同一个包里，不到半成：restic 平常不清这种包，选了删除的要真清掉
        let item = try await mac.save("一条", ["图片/1.webp", "图片/2.webp", "视频/3.mp4"], bytes: 200_000)
        var big = Data(count: 15_000_000)
        big.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, $0.count) }
        try big.write(to: mac.root.appending(path: "\(Self.folder("一条"))/大.bin"))
        for _ in 0..<3 { try await mac.backUp() }
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "1.webp"))
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "3.mp4"))
        try await mac.backUp()
        let before = try await D.versions(disk)
        #expect(before.filter { $0.files.contains("\(Self.folder("一条"))/图片/1.webp") }.count == 4)
        let data = Self.size(disk.appending(path: "\(BackupAPI.folderName)/data"))
        try await erase(mac, ["一条"])
        // 删完会再备一份，里面有新的数据库：量的时候给它留出地方
        let left = Self.size(disk.appending(path: "\(BackupAPI.folderName)/data"))
        #expect(left < data - 300_000, "防：只清了整包没人用的。原来 \(data)，现在 \(left)")
        let after = try await D.versions(disk)
        let gone = Set(["\(Self.folder("一条"))/图片/1.webp", "\(Self.folder("一条"))/视频/3.mp4"])
        for version in before {
            let now = after.first { $0.time == version.time && $0.kept == version.kept }
            if version.kept {
                #expect(now == nil, "里面的都没人要了，留存版本跟着去掉")
            } else {
                #expect(now?.files == version.files.subtracting(gone), "\(version.time)：只少了要删的")
                #expect((now?.id == version.id) == version.files.isDisjoint(with: gone), "没有它的那几份不重写")
                #expect(now?.tags == version.tags)
            }
        }
        #expect(try await counts(mac) == nil)
        #expect(try await mac.backups.history(id: mac.library.backupDestinations()[0].id).versions.count == before.filter { !$0.kept }.count + 1)
        try await intact(disk)
        // 删过以后接着比差异：从改写过的那一份往后比，不会把删了的又当成新的
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "2.webp"))
        try await mac.backUp()
        #expect(try await mac.library.tidyList(.only).map(\.images) == [1])
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try states(mac, item) == ["1.webp remote 0", "2.webp done 1", "3.mp4 remote 0"])
    }

    @Test("期限内改主意：改回没决定、改成只留在备份、改成恢复，到期都不删；再选一回删除，重新算 7 天")
    func regrets() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let names = ["不决定", "只留", "恢复", "再选"]
        var items: [Int64] = []
        for name in names { items.append(try await mac.save(name, ["图片/1.webp"])) }
        try await mac.backUp()
        for item in items { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        try await mac.backUp()
        try await decide(mac, names.map { (.only, Self.folder($0), .delete) })
        mac.clock.pass(days: 5)
        try await decide(mac, [(.only, Self.folder("不决定"), nil), (.only, Self.folder("只留"), .keep), (.only, Self.folder("恢复"), .restore), (.only, Self.folder("再选"), .delete)])
        #expect(try await mac.library.tidyList(.only).filter { $0.due != nil }.map(\.title) == ["再选"])
        mac.clock.pass(days: 3)
        #expect(try await !mac.backups.continueTidy())
        // 没选删除的，立即删除不管它
        _ = try await mac.backups.eraseNow(["不决定", "只留", "没有这一条"].map(Self.folder))
        await mac.backups.finish()
        try await mac.backUp()
        for name in ["不决定", "只留", "再选"] { #expect(try await left(disk, name).contains { $0.contains("图片/1.webp") }, "\(name)") }
        #expect(try states(mac, items[2]) == ["1.webp done 1"])
        mac.clock.pass(days: 5)
        #expect(try await mac.backups.continueTidy())
        await mac.backups.finish()
        for name in ["不决定", "只留"] { #expect(try await left(disk, name).contains { $0.contains("图片/1.webp") }, "\(name)") }
        #expect(try await left(disk, "再选").allSatisfy { !$0.contains("图片/1.webp") })
        #expect(try await counts(mac) == TidyAPI.Counts(only: 1, kept: 1))
    }

    @Test("选不了的一条也不记：本机异常；定过以后这一条又删了别的，重新算没定、到期不删")
    func refuses() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp", "图片/2.webp"])
        let broken = try await mac.save("异常", ["图片/1.webp"])
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "1.webp"))
        try mac.delete("\(Self.folder("异常"))/图片/1.webp")
        try await mac.backUp()
        await refused("本机异常不能从备份删除") { _ = try await mac.backups.decide([(.only, Self.folder("一条"), .delete), (.broken, Self.folder("异常"), .delete)]) }
        #expect(try await counts(mac) == TidyAPI.Counts(only: 1, broken: 1), "一条也没记")
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        #expect(try await counts(mac)?.deleting == 1)
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "2.webp"))
        #expect(try await mac.library.tidyList(.only).first { $0.title == "一条" }?.choice == nil)
        #expect(try await mac.library.tidyList(.only).allSatisfy { $0.due == nil })
        #expect(try await counts(mac) == TidyAPI.Counts(only: 1, broken: 1), "算没定，不算在等着删的里")
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        mac.clock.pass(days: 8)
        #expect(try await !mac.backups.continueTidy())
        try await mac.backUp()
        #expect(try await left(disk, "一条").contains { $0.contains("图片/1.webp") }, "防：没决定的跟着删了")
        // 硬记成「定了删除」也不删：异常的（还原以后改成从原网站看的也算）
        // （改成只记地址时触发器会把它记成用户删的，所以先改、再改回异常）
        try mac.database.execute("UPDATE files SET state = 'remote' WHERE item_id = ?", [.integer(broken)])
        try mac.database.execute("UPDATE backup_differences SET kind = 'missing' WHERE folder = ?", [.text(Self.folder("异常"))])
        try mac.database.execute("UPDATE backup_differences SET decision = 'delete', due = '2020-01-01T00:00:00Z'")
        try await mac.backUp()
        #expect(try await left(disk, "异常").contains { $0.contains("图片/1.webp") })
        #expect(try await left(disk, "一条").allSatisfy { !$0.contains("图片/1.webp") }, "（检查自己的准备：这一条是能删的）")
    }

    @Test("又重新下载的：存好了的不再算，在下的、排着的先不删")
    func downloaded() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        var items: [Int64] = []
        let names = ["存好了", "在下", "排着", "没下成", "没地址"]
        for name in names { items.append(try await mac.save(name, ["图片/1.webp"])) }
        try await mac.backUp()
        for item in items { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        try await mac.backUp()
        try await decide(mac, names.map { (.only, Self.folder($0), .delete) })
        for (item, state) in zip(items, ["done", "pending", "slow", "failed", "pending"]) {
            try mac.database.execute("UPDATE files SET state = ? WHERE item_id = ?", [.text(state), .integer(item)])
        }
        try mac.database.execute("UPDATE backup_differences SET url = '' WHERE folder = ?", [.text(Self.folder("没地址"))])
        try mac.write("\(Self.folder("存好了"))/图片/1.webp", 3000)
        _ = try await mac.backups.eraseNow(names.map(Self.folder))
        await mac.backups.finish()
        try await mac.backUp()
        for name in names { #expect(try await left(disk, name).contains { $0.contains("图片/1.webp") }, "\(name)") }
        #expect(try await Set(mac.library.tidyList(.only).map(\.title)) == ["在下", "排着", "没下成", "没地址"])
        // 没下成、又改回只记地址（原网站也没有了也算）：照定的删
        for (item, state) in zip(items.dropFirst(), ["remote", "gone", "remote", "remote"]) {
            try mac.database.execute("UPDATE files SET state = ? WHERE item_id = ?", [.text(state), .integer(item)])
        }
        try await mac.backUp()
        for name in names.dropFirst() { #expect(try await left(disk, name).allSatisfy { !$0.contains("图片/1.webp") }, "\(name)") }
        #expect(try await left(disk, "存好了").contains { $0.contains("图片/1.webp") })
        #expect(try await counts(mac) == nil)
    }

    @Test("同一个名字先后是两张图：只删定了的那张，另一张在哪几份里照旧；现在又存着的同名的不动")
    func renumbered() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp"])
        let first = try mac.data("\(Self.folder("一条"))/图片/1.webp")
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        // 重新抓取过：1.webp 换成了另一张，原来那张改叫 2.webp；又删了
        try mac.database.execute("UPDATE files SET name = '2.webp' WHERE item_id = ?", [.integer(item)])
        try mac.database.execute("INSERT INTO files (item_id, name, url, kind, listed, state, updated_at) VALUES (?, '1.webp', 'https://example.com/新的', 'image', 0, 'done', ?)",
                                 [.integer(item), .text(CoreDatabase.timestamp(mac.clock.now))])
        try mac.write("\(Self.folder("一条"))/图片/1.webp", 5000)
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "1.webp"))
        try await mac.backUp()
        #expect(try await mac.library.differences().map(\.url).count == 2, "（检查自己的准备）")
        // 定的是新的那张：硬记，平常一条收藏一起定（这样才分得开两张）
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        try mac.database.execute("UPDATE backup_differences SET folder = ?, kind = 'missing', decision = NULL WHERE url != 'https://example.com/新的'", [.text(Self.folder("一条"))])
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        let old = try #require(try await mac.library.differences().first)
        #expect(try await mac.library.differences().count == 1 && old.url != "https://example.com/新的")
        #expect(try await D.fetch("\(Self.folder("一条"))/图片/1.webp", time: try #require(old.places.values.first), disk) == first, "防：同名的另一张跟着删了")
        #expect(try await left(disk, "一条").filter { $0.contains("图片/1.webp") }.count == 2, "普通的那一份、留存的那一份里是旧的那张")

        // 另一条：删了 1.webp，后来同一个名字是另一张、现在存着
        let other = try await mac.save("另一条", ["图片/1.webp"])
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [other]))
        try await mac.backUp()
        try mac.database.execute("UPDATE files SET name = '2.webp' WHERE item_id = ?", [.integer(other)])
        try mac.database.execute("INSERT INTO files (item_id, name, url, kind, listed, state, updated_at) VALUES (?, '1.webp', 'https://example.com/现在的', 'image', 0, 'done', ?)",
                                 [.integer(other), .text(CoreDatabase.timestamp(mac.clock.now))])
        try mac.write("\(Self.folder("另一条"))/图片/1.webp", 5000)
        try await mac.backUp()
        try await erase(mac, ["另一条"])
        let files = try await left(disk, "另一条").filter { $0.contains("图片/1.webp") }
        #expect(files.count == 2, "只剩现在存着的那张所在的两份（删之前那回、删之前先备份的那一回）：\(files)")
        #expect(try await mac.library.differences().allSatisfy { !$0.folder.hasSuffix("另一条") })
        try await intact(disk)
    }

    @Test("整个文件夹都要删时一起去掉；用户自己往里放了东西、有一张还留着的，只去掉要删的那几个")
    func folders() async throws {
        let disk = try BackupTests.temporary("T7")
        let tool = try Tool()
        let mac = try await D.mac(program: tool.program)
        _ = try await mac.add(disk)
        let names = ["全删", "放了东西", "留一张", "还有没定", "存着没文件", "又彻底删了"]
        var items: [Int64] = []
        for name in names { items.append(try await mac.save(name, ["图片/1.webp", "图片/2.webp"])) }
        try mac.write("\(Self.folder("放了东西"))/图片/我的.png", 900)
        // 早就重新排过的一张：核心库里已经没有这个名字，旧的几份里还有
        try mac.write("\(Self.folder("全删"))/图片/9.webp", 900)
        try await mac.backUp()
        try mac.delete("\(Self.folder("全删"))/图片/9.webp")
        try await mac.backUp()
        for (name, item) in zip(names, items) where !["留一张", "存着没文件", "又彻底删了"].contains(name) { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item])) }
        for item in [items[2], items[4], items[5]] { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "1.webp")) }
        try await mac.backUp()
        try mac.database.execute("UPDATE backup_differences SET kind = 'missing' WHERE folder = ? AND file = '图片/2.webp'", [.text(Self.folder("还有没定"))])
        // 核心库写着存好了、硬盘上没有、也没记着差异：文件夹是空的，也不能整个删
        try mac.delete("\(Self.folder("存着没文件"))/图片/2.webp")
        try await mac.backUp()
        try mac.database.execute("DELETE FROM backup_differences WHERE folder = ? AND kind = 'missing'", [.text(Self.folder("存着没文件"))])
        // 删到一半、又把这条收藏彻底删除了：剩下的还没决定，不能跟着没
        try await decide(mac, [(.only, Self.folder("又彻底删了"), .delete)])
        try mac.database.execute("UPDATE backup_places SET erasing = 1 WHERE difference IN (SELECT id FROM backup_differences WHERE folder = ?)", [.text(Self.folder("又彻底删了"))])
        _ = try await mac.library.trash(TrashAPI.Trash(ids: [items[5]], trashed: true))
        _ = try await mac.library.purge(TrashAPI.Purge(ids: [items[5]]))
        let kept = ["还有没定", "存着没文件", "又彻底删了"]
        var before: [String: Int] = [:]
        // 只数普通的几份：留存版本没人要了会照常清掉
        func having(_ name: String) async throws -> Int { try await D.versions(disk).filter { !$0.kept && $0.files.contains("\(Self.folder(name))/图片/2.webp") }.count }
        for name in kept { before[name] = try await having(name) }
        try await erase(mac, Array(names.prefix(5)))
        let patterns = try String(contentsOf: tool.exclude, encoding: .utf8).split(separator: "\n").map { $0.replacingOccurrences(of: "/收藏/X/@tester/", with: "") }
        #expect(Set(patterns) == ["全删/图片", "放了东西/图片/1.webp", "放了东西/图片/2.webp", "留一张/图片/1.webp", "还有没定/图片/1.webp",
                                  "存着没文件/图片/1.webp"], "\(patterns)")  // 又彻底删了的那条在前一回就接着删了
        #expect(try await left(disk, "全删").allSatisfy { files in !files.contains { $0.hasPrefix("图片/") } }, "旧编号的那张也没了")
        #expect(try await left(disk, "放了东西").filter { !$0.isEmpty }.allSatisfy { $0.contains("图片/我的.png") && !$0.contains("图片/1.webp") })
        #expect(try await left(disk, "留一张").filter { !$0.isEmpty }.allSatisfy { $0.contains("图片/2.webp") && !$0.contains("图片/1.webp") })
        for name in kept {
            #expect(try await having(name) == before[name], "\(name)：有它的几份一份不少")
            #expect(try await left(disk, name).allSatisfy { !$0.contains("图片/1.webp") }, "\(name)")
        }
    }

    @Test("文件夹名里有 restic 当成通配符、变量、注释的字，有带音标的字：只删这几条的，别的一个不少")
    func names() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let odd = ["[a]*", "$HOME", "#!é が", " 前后有空格"], others = ["a", "abc", "HOME"]
        var items: [Int64] = []
        for name in odd + others { items.append(try await mac.save(name, ["图片/1.webp", "视频/2.mp4"])) }
        try await mac.backUp()
        for item in items { _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item], file: "1.webp")) }
        try await mac.backUp()
        try await erase(mac, odd)
        for name in odd { #expect(try await left(disk, name).allSatisfy { !$0.contains("图片/1.webp") }, "\(name)") }
        for name in odd + others { #expect(try await left(disk, name).filter { $0.contains("视频/2.mp4") }.count == 3, "\(name)") }
        for name in others { #expect(try await left(disk, name).filter { $0.contains("图片/1.webp") }.count == 2, "\(name)") }
        #expect(try await counts(mac) == TidyAPI.Counts(only: 3))
    }

    @Test("同一个位置里另一台 Mac 的：一份不动，同名的文件也不动")
    func others() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac(), other = try await D.mac()
        _ = try await mac.add(disk)
        _ = try await other.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp"])
        try await other.save("一条", ["图片/1.webp"])
        for one in [mac, other, mac, other] { try await one.backUp() }
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        let tag = try await other.backups.ownTag()
        let before = try await D.versions(disk).filter { $0.tags.contains(tag) }
        try await erase(mac, ["一条"])
        #expect(try await D.versions(disk).filter { $0.tags.contains(tag) } == before)
        #expect(try await D.versions(disk).filter { !$0.tags.contains(tag) }.allSatisfy { !$0.files.contains("\(Self.folder("一条"))/图片/1.webp") })
        #expect(before.count == 2 && before.allSatisfy { $0.files.contains("\(Self.folder("一条"))/图片/1.webp") })
        try await intact(disk)
        try await other.backUp()
    }

    @Test("经本地接口：选删除、立即删除；写得不对的说哪里不对")
    func routes() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", ["图片/1.webp"])
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        let routes = BackupRoutes(backups: mac.backups)
        func ask(_ method: String, _ path: String, _ body: String = "") async -> (status: Int, text: String) {
            let answer = await routes.handle(Request(head: RequestHead(method: method, path: path, headers: [:], bodyStart: 0), body: Data(body.utf8)))
            return (answer.status, String(decoding: answer.body, as: UTF8.self))
        }
        for (body, why) in [("{}", "folders 要写成一列"), ("{\"folders\": [1]}", "folders 里要写收藏的文件夹"), ("{\"folders\": [], \"more\": 1}", "more")] {
            let answer = await ask("POST", TidyAPI.erase, body)
            #expect(answer.status == 400 && answer.text.contains(why), "\(answer)")
        }
        let chosen = await ask("POST", TidyAPI.decide, "{\"decisions\": [{\"kind\": \"only\", \"folder\": \"\(Self.folder("一条"))\", \"choice\": \"delete\"}]}")
        #expect(chosen.status == 200 && chosen.text.contains("\"deleting\":1") && chosen.text.contains("\"due\":"), "\(chosen.text)")
        let started = await ask("POST", TidyAPI.erase, "{\"folders\": [\"\(Self.folder("一条"))\"]}")
        #expect(started.status == 200 && started.text.contains("\"running\""), "\(started.text)")
        await mac.backups.finish()
        let state = await ask("GET", BackupAPI.state).text
        #expect(state.contains("\"erased\":{") && !state.contains("\"tidy\""), "\(state)")
        #expect(await ask("GET", TidyAPI.erase).status == 405)
    }
}
