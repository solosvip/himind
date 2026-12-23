import Foundation
import Shared
import Testing
@testable import Agent

// 两台 Mac（两个资料库）用同一个密码备份到同一个位置（备份整理第 01 张）：清旧版本、历史版本、恢复演练各认各的，
// 升级前留下的（没有资料库编号的）由第一个备份到那里的认领。restic 是真的，备份到临时文件夹。
@Suite struct BackupLibraryTests {
    typealias Fake = BackupSchedulerTests.FakeMachine

    struct Mac {
        let fake: Fake
        let library: Library
        let backups: Backups
        let id: String

        /// 备份一回，等它做完
        func backUp() async throws {
            _ = try await backups.start()
            await backups.finish()
            let row = try #require(try await backups.state().destinations.first)
            #expect(row.lastResult == .ok, "\(row.lastMessage ?? "")")
        }

        func versions() async throws -> [BackupAPI.Version] { try await backups.history(id: id).versions }
    }

    static func mac(_ disk: URL) async throws -> Mac {
        let fake = Fake(Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)))
        let library = try Library(root: try BackupTests.temporary("资料库"), now: { fake.time })
        let secrets = MemorySecrets()
        try secrets.setKey(BackupTests.password, for: Backups.account)
        let backups = Backups(library: library, secrets: secrets, program: try BackupTests.restic(), machine: { fake.machine })
        let added = try await backups.addFolder(path: disk.path, name: "T7")
        return Mac(fake: fake, library: library, backups: backups, id: try #require(added.destinations.first?.id))
    }

    @Test("一台清过期的旧版本，不会把另一台的也清掉；历史版本各看各的")
    func pruneOwn() async throws {
        let disk = try BackupTests.temporary("T7")
        let other = try await Self.mac(disk)
        for _ in 0..<3 { try await other.backUp() }
        #expect(try await other.versions().count == 3)
        let mine = try await Self.mac(disk)
        mine.fake.pass(hours: 8 * 24)
        try await mine.backUp()  // 过了一周：备份完接着清。同一个钟头只留最新的一份，不分是谁的就把另一台那三份全清掉
        #expect(try await mine.library.backupDestinations().first?.prunedAt != nil, "这一回真清过")
        #expect(try await other.versions().count == 3, "另一台的三份都还在")
        #expect(try await mine.versions().count == 1, "历史版本里只有自己的")
    }

    /// 那里的每一份（不分是哪个资料库的）：什么时候、标签、里面有哪些文件
    static func everything(_ disk: URL) async throws -> [(time: String, tags: Set<String>, files: [String])] {
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        let repository = disk.appending(path: BackupAPI.folderName).path
        let listed = try await restic.run(["snapshots"], repository: repository, password: BackupTests.password, keep: true)
        var found: [(time: String, tags: Set<String>, files: [String])] = []
        for one in try #require(Restic.snapshots(listed.output)).sorted(by: { $0.time < $1.time }) {
            let inside = try await restic.run(["ls", one.id], repository: repository, password: BackupTests.password, keep: true)
            found.append((one.time, Set(one.tags ?? []), try #require(Backups.listing(inside.output)).files.map(\.path).sorted()))
        }
        return found
    }

    /// 升级前备份的：没有资料库编号的标签
    static func old(_ mac: Mac, _ disk: URL, count: Int) async throws {
        let restic = Restic(program: try BackupTests.restic(), cache: try BackupTests.temporary("缓存"))
        for index in 0..<count {
            try Data("第 \(index) 次".utf8).write(to: await mac.library.root.appending(path: "记号 \(index).txt"))
            let done = try await restic.run(["backup", ".", "--host", Backups.host, "--tag", "himind"], repository: disk.appending(path: BackupAPI.folderName).path,
                                            password: BackupTests.password, in: mac.library.root)
            try #require(done.code == 0, "\(done.said)")
        }
        try await database(mac).execute("UPDATE backup_destinations SET unclaimed = 1")
    }

    static func database(_ mac: Mac) async throws -> SQLite {
        try SQLite(path: await mac.library.root.appending(path: Library.Area.database.rawValue).appending(path: CoreDatabase.fileName).path)
    }

    @Test("升级前留下的几份：还没认领就看得到；头一回备份认成自己的，时间、里面的文件不变；别的资料库的不认；之后加进来的资料库认不走")
    func claimsOld() async throws {
        let disk = try BackupTests.temporary("T7")
        let mine = try await Self.mac(disk), other = try await Self.mac(disk)
        try await other.backUp()
        try await Self.old(mine, disk, count: 3)
        let before = try await Self.everything(disk).filter { !$0.tags.contains { $0.hasPrefix("library-") } }
        #expect(before.count == 3)
        #expect(try await mine.versions().count == 3, "还没认领：历史版本里照样看得到，不包括另一台的")
        #expect(try await other.versions().count == 1, "另一台不是升级前就在用这里的：没编号的不是它的")

        try await mine.backUp()
        let tag = try await mine.backups.ownTag()
        let after = try await Self.everything(disk)
        let claimed = after.filter { $0.tags.contains(tag) }
        #expect(after.count == 5 && claimed.count == 4)
        for (old, now) in zip(before, claimed) {
            // 同一回还打上是哪台写的（备份整理第 02 张：清旧版本时和这台以后写的算一串）
            #expect(old.time == now.time && old.files == now.files && now.tags == ["himind", tag, mine.backups.mac.tag], "只加标签，时间、文件不变")
        }
        #expect(try await mine.library.backupDestinations().first?.unclaimed == false)
        #expect(try await mine.versions().count == 4)
        #expect(try await other.versions().count == 1)
        #expect(try await other.backups.ownTag() != tag)

        // 认领完又冒出没编号的（别的 Mac 还在用旧版 himind）：不再认
        try await Self.old(other, disk, count: 1)
        try await Self.database(other).execute("UPDATE backup_destinations SET unclaimed = 0")
        try await mine.backUp()
        #expect(try await mine.versions().count == 5)
    }

    @Test("认领以后清旧版本：和升级前一样留（同一个钟头只留最新的一份），另一台的不动")
    func prunesClaimed() async throws {
        let disk = try BackupTests.temporary("T7")
        let mine = try await Self.mac(disk), other = try await Self.mac(disk)
        for _ in 0..<2 { try await other.backUp() }
        try await Self.old(mine, disk, count: 3)
        mine.fake.pass(hours: 8 * 24)
        try await mine.backUp()
        let left = try await mine.versions().count
        #expect((1...2).contains(left), "升级前的和新的算同一串：不会两串各留一份（跨过整点时是 2 份），实际 \(left)")
        #expect(try await other.versions().count == 2)
    }

    @Test("恢复演练只挑自己的：另一台刚备份过，抽到的还是自己最近那一份里的文件")
    func drillsOwn() async throws {
        let disk = try BackupTests.temporary("T7")
        let mine = try await Self.mac(disk), other = try await Self.mac(disk)
        _ = try await BackupDrillTests.fill(mine.library, count: 5)
        try await mine.backUp()
        try await other.backUp()
        _ = try await mine.backups.startDrill(id: mine.id)
        await mine.backups.finish()
        let drill = try #require(try await mine.backups.state().destinations.first?.drill)
        #expect(drill.ok && drill.files == 5, "防：拿另一台的那份来挑，一个都挑不到、却说通过：\(drill)")
    }

    @Test("升级后还没备份就点恢复演练：先认领，挑得到升级前那几份里的文件")
    func drillsUnclaimed() async throws {
        let disk = try BackupTests.temporary("T7")
        let mine = try await Self.mac(disk)
        _ = try await BackupDrillTests.fill(mine.library, count: 3)
        try await Self.old(mine, disk, count: 1)
        try await Self.database(mine).execute("UPDATE backup_destinations SET last_ok_at = '2026-11-30T00:00:00Z'")
        _ = try await mine.backups.startDrill(id: mine.id)
        await mine.backups.finish()
        let drill = try #require(try await mine.backups.state().destinations.first?.drill)
        #expect(drill.ok && drill.files == 3, "\(drill)")
    }

    @Test("编号定下就不变，头一份备份里的数据库就有它：换 Mac 还原以后接着用原来的编号")
    func idTravels() async throws {
        let disk = try BackupTests.temporary("T7")
        let mine = try await Self.mac(disk)
        try await mine.backUp()
        let id = try await mine.library.id()
        #expect(id.count == 16 && id.allSatisfy { "0123456789abcdef".contains($0) })
        #expect(try await mine.library.id() == id)
        let target = try BackupTests.temporary("还原")
        try await BackupTests.restore(disk.appending(path: BackupAPI.folderName), to: target)
        let restored = try SQLite(path: target.appending(path: Library.backupSnapshot).appending(path: CoreDatabase.fileName).path)
        #expect(try restored.rows("SELECT value FROM settings WHERE key = 'library_id'").first?[0].text == id)
    }

    @Test("旧资料库升级：备份成过的位置等着认领，没成过的不等；升级以后新加的不等")
    func migrates() throws {
        let file = try BackupTests.temporary("旧库").appending(path: "旧.sqlite").path
        let old = try SQLite(path: file)
        for step in CoreDatabase.migrations.prefix(24) { try old.script(step) }
        try old.script("""
            INSERT INTO backup_destinations (id, kind, name, location, added_at, last_ok_at) VALUES ('a', 'folder', 'A', '/a', '2026-11-01T00:00:00Z', '2026-11-02T00:00:00Z');
            INSERT INTO backup_destinations (id, kind, name, location, added_at) VALUES ('b', 'folder', 'B', '/b', '2026-11-01T00:00:00Z');
            """)
        for step in CoreDatabase.migrations.dropFirst(24) { try old.script(step) }
        let records = BackupRecords(old)
        try records.add(id: "c", kind: .folder, name: "C", location: "/c", at: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(try records.all().map { [$0.id, $0.unclaimed ? "等" : "不等"] } == [["a", "等"], ["b", "不等"], ["c", "不等"]])
    }
}
