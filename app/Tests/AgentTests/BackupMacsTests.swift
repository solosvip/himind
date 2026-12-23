import Foundation
import Shared
import Testing
@testable import Agent

// 两台 Mac 往同一个位置写同一个资料库（备份整理第 02 张）：换了新 Mac、旧的还在备份时，发现了先停下清理，等用户答还用不用；
// 还原时那里有几个资料库的，各是哪台 Mac 的、挑哪个还原哪个。restic 是真的，备份到临时文件夹；两台 Mac 是两个临时资料库，各给一个假的 Mac。
@Suite struct BackupMacsTests {
    typealias Mac = BackupDifferenceTests.Mac
    static let pro = BackupMac(id: "aaaaaaaaaaaa", name: "MacBook Pro")
    static let mini = BackupMac(id: "bbbbbbbbbbbb", name: "Mac mini")

    /// 一台 Mac，备份到 disk。sharing 给了：和它用同一个资料库（换 Mac 时从它的备份还原过来的，还原那一刻看过那里）
    static func mac(_ who: BackupMac, _ disk: URL, sharing: Mac? = nil) async throws -> Mac {
        let clock = BackupDifferenceTests.Clock()
        let library = try Library(root: try BackupTests.temporary("资料库"), now: { clock.now })
        let secrets = MemorySecrets()
        try secrets.setKey(BackupTests.password, for: Backups.account)
        let backups = Backups(library: library, secrets: secrets, program: try BackupTests.restic(),
                              machine: { .init(now: clock.now, idle: 0, onPower: true) }, mac: who)
        let mac = Mac(clock: clock, library: library, backups: backups, secrets: secrets)
        if let sharing {
            try mac.database.execute("INSERT INTO settings (key, value) VALUES (?, ?)", [.text(Library.idKey), .text(try await sharing.library.id())])
        }
        _ = try await mac.add(disk)
        if sharing != nil { try await library.seeEveryBackup() }
        return mac
    }

    static func row(_ mac: Mac) async throws -> BackupAPI.Destination { try #require(try await mac.backups.state().destinations.first) }

    /// 那里的每一份：哪台 Mac 写的、哪个资料库的
    static func everything(_ disk: URL) async throws -> [(mac: String?, library: String)] {
        try await BackupLibraryTests.everything(disk).map { one in
            (BackupMac.of(Array(one.tags))?.name, one.tags.first { $0.hasPrefix(Backups.libraryTag) } ?? "")
        }
    }

    @Test("换了新 Mac、旧的还在备份：新的照常备份、清理停着，备份页写旧的叫什么；答「已不用」以后照常清理，旧的再写又问")
    func retired() async throws {
        let disk = try BackupTests.temporary("T7")
        let pro = try await Self.mac(Self.pro, disk)
        try await pro.save("旧的一条", ["图片/1.webp"])
        try await pro.backUp()
        let mini = try await Self.mac(Self.mini, disk, sharing: pro)
        try await mini.save("旧的一条", ["图片/1.webp"])
        try await mini.backUp()
        #expect(try await Self.row(mini).other == nil, "还原以前旧的写的那份不算")

        try await pro.backUp()  // 旧的还在用
        mini.clock.pass(days: 8)
        let before = try await Self.everything(disk).count
        try await mini.backUp()
        let other = try #require(try await Self.row(mini).other, "防：两台往同一份写，新的不知道")
        #expect(other.name == "MacBook Pro")
        #expect(try await Self.row(mini).lastResult == .ok, "备份照做")
        #expect(try await mini.library.backupDestinations().first?.prunedAt == nil, "防：到了一周也清旧版本，把旧的那串当成自己的清掉")
        #expect(try await Self.everything(disk).count == before + 1, "一份都没少，也没另建留存版本")

        let answered = try await mini.backups.decideMacs(.retired)
        #expect(answered.destinations.first?.other == nil)
        try await mini.backUp()
        #expect(try await Self.row(mini).other == nil, "旧的那几份已经看过，不再问")
        #expect(try await mini.library.backupDestinations().first?.prunedAt != nil, "照常清旧版本")
        let series = try await Self.everything(disk).filter { $0.mac != nil }
        #expect(series.count < 5, "两台的算一串清：同一个钟头只留最新的一份")

        try await pro.backUp()  // 说了不用，其实还在用
        try await mini.backUp()
        #expect(try await Self.row(mini).other?.name == "MacBook Pro", "旧的又写了：再问")
    }

    @Test("两台都还在用：这台换一个资料库编号，自己写的几份跟过去，各管各的；另一台下回备份那一行自己没了")
    func separate() async throws {
        let disk = try BackupTests.temporary("T7")
        let pro = try await Self.mac(Self.pro, disk)
        try await pro.backUp()
        let mini = try await Self.mac(Self.mini, disk, sharing: pro)
        try await mini.backUp()
        try await pro.backUp()
        try await mini.backUp()
        try await pro.backUp()
        #expect(try await Self.row(mini).other?.name == "MacBook Pro")
        #expect(try await Self.row(pro).other?.name == "Mac mini")
        let old = try await mini.library.id()

        let answered = try await mini.backups.decideMacs(.separate)
        #expect(answered.destinations.first?.other == nil)
        let new = try await mini.library.id()
        #expect(new != old)
        try await mini.backUp()
        let all = try await Self.everything(disk)
        #expect(all.filter { $0.mac == "Mac mini" }.allSatisfy { $0.library == Backups.libraryTag + new }, "防：自己写的留在旧编号下，另一台照样当成在写")
        #expect(all.filter { $0.mac == "MacBook Pro" }.allSatisfy { $0.library == Backups.libraryTag + old }, "另一台的不动")
        #expect(try await mini.backups.history(id: try await Self.row(mini).id).versions.count == 3, "历史版本里只有自己写的")

        try await pro.backUp()
        #expect(try await Self.row(pro).other == nil, "另一台那一行自己没了")
        try await mini.backUp()
        #expect(try await Self.row(mini).other == nil)
        #expect(try await mini.library.backupDestinations().first?.moving == false)
    }

    @Test("改了电脑名：新旧名字写的算一串清，旧名字那几份不会一直留着（防：每改一回名就多一串永远留着最近几份）")
    func renamed() async throws {
        let disk = try BackupTests.temporary("T7")
        let pro = try await Self.mac(Self.pro, disk)
        try await pro.backUp()
        try await pro.backUp()
        let renamed = Backups(library: pro.library, secrets: pro.secrets, program: try BackupTests.restic(),
                              machine: { .init(now: pro.clock.now, idle: 0, onPower: true) }, mac: BackupMac(id: Self.pro.id, name: "新名字"))
        pro.clock.pass(days: 8)
        _ = try await renamed.start()
        await renamed.finish()
        #expect(try await pro.library.backupDestinations().first?.prunedAt != nil)
        let left = try await Self.everything(disk)
        #expect(left.count == 2, "同一个钟头里的三份算一串：留最新的和最早的，实际 \(left.map { $0.mac ?? "" })")
        #expect(Set(left.compactMap(\.mac)) == ["MacBook Pro", "新名字"])
    }

    @Test("还原：那里有两个资料库的，各是哪台 Mac、最近一份什么时候；挑哪个还原哪个，只有一个不列")
    func restoreList() async throws {
        let disk = try BackupTests.temporary("T7")
        let pro = try await Self.mac(Self.pro, disk)
        try await pro.backUp()
        let source = try await pro.backups.restoreSource(["kind": .string("folder"), "path": .string(disk.path)])
        #expect(try await pro.backups.libraries(source, password: BackupTests.password).count == 1)

        let mini = try await Self.mac(Self.mini, disk)  // 另一台，自己的资料库
        try await mini.backUp()
        let found = try await pro.backups.libraries(source, password: BackupTests.password)
        #expect(found.map(\.name) == ["Mac mini", "MacBook Pro"], "最近备份的在前")
        #expect(found.map(\.library) == [try await mini.library.id(), try await pro.library.id()])
        #expect(found.allSatisfy { ($0.files ?? 0) > 0 && ($0.bytes ?? 0) > 0 })

        let chosen = try await pro.backups.latest(source, password: BackupTests.password, library: try await pro.library.id())
        let proNewest = try #require(try await pro.backups.history(id: try await Self.row(pro).id).versions.first)
        #expect(chosen.id == proNewest.id, "挑了旧的那台：还原它最近那一份，不是那里最近那一份")
        await #expect(throws: BackupRemote.Invalid.self) {
            try await pro.backups.latest(source, password: BackupTests.password, library: "没有这个")
        }
    }

    @Test("看一眼：上一份挑这台自己最近的，还没写过用升级前那份；另一台的只算比看到的那一刻新的")
    func look() {
        func snapshot(_ id: String, _ time: String, _ tags: [String]) -> Restic.Snapshot { .init(time: time, id: id, tags: tags) }
        let all = [
            snapshot("升级前", "2026-12-01T10:00:00.000Z", ["himind", "library-1"]),
            snapshot("旧的", "2026-12-02T10:00:00.000Z", ["himind", "library-1", Self.pro.tag]),
            snapshot("新的", "2026-12-03T10:00:00.000Z", ["himind", "library-1", Self.mini.tag]),
            snapshot("留存", "2026-12-04T10:00:00.000Z", ["himind", "library-1", Self.mini.tag, Backups.keptTag]),
        ]
        let seen = Restic.time("2026-12-04T10:00:00.000Z")
        let both = [Self.mini.tag, Self.pro.tag].sorted()
        #expect(Backups.look(all, mac: Self.mini, seen: nil) == .init(parent: "新的", other: nil, newest: Restic.time("2026-12-04T10:00:00.000Z"), series: both),
                "头一回不判；两台写的算一串，留存版本不算")
        #expect(Backups.look(all, mac: Self.pro, seen: seen).other == nil, "看过的不算")
        #expect(Backups.look(all, mac: Self.mini, seen: Restic.time("2026-12-02T12:00:00.000Z")).other == nil, "比看到的新、自己写的不算")
        #expect(Backups.look(all, mac: Self.pro, seen: seen).parent == "旧的")
        let other = Backups.look(all, mac: Self.pro, seen: Restic.time("2026-12-01T12:00:00.000Z")).other
        #expect(other == .init(name: "Mac mini", at: try! #require(Restic.time("2026-12-04T10:00:00.000Z"))))
        #expect(Backups.look(Array(all.prefix(1)), mac: Self.pro, seen: nil).parent == "升级前", "这台还没写过：用升级前那份")
        #expect(Backups.look([], mac: Self.pro, seen: nil) == .init(parent: nil, other: nil, newest: nil))
    }

    @Test("是哪台写的：标签里电脑名带逗号换成空格（restic 照逗号拆标签），带冒号照样读得回来；没有这个标签是升级前的")
    func tag() {
        #expect(BackupMac(id: "abc", name: "小明的 Mac, 2").tag == "mac:abc:小明的 Mac  2")
        #expect(BackupMac.of(["himind", "mac:abc:Mac:mini"]) == BackupMac(id: "abc", name: "Mac:mini"))
        #expect(BackupMac.of(["himind", "library-1"]) == nil)
        #expect(BackupMac.this.id.count == 12 && !BackupMac.this.name.isEmpty)
    }
}
