import Foundation
import Shared
import Testing
@testable import Agent

// 本机异常（备份整理第 08 张）：资料库可能在外接硬盘上，备份时读不出、没权限读、比的时候硬盘拔了，各怎么记。
// 读不出的宁可多报也要记下、留住备份里最后有它的那一份（理由在 Backups+Compare 的 judge）；硬盘拔了不当成全丢了。
// restic 是真的（BackupDifferenceTests 那一套），外面包一层：比差异头一回 restic diff 之前，先跑一段事先放好的（改回权限、拔硬盘）。
@Suite struct BackupAnomalyTests {
    typealias D = BackupDifferenceTests

    /// 包一层的 restic，和往里放「下回比差异之前先跑这几句」的办法
    static func restic() throws -> (program: URL, before: (_ commands: [String]) throws -> Void) {
        let tools = try BackupTests.temporary("工具")
        let program = tools.appending(path: "restic"), hook = tools.appending(path: "比之前")
        let script = "#!/bin/sh\n[ \"$1\" = diff ] && [ -e '\(hook.path)' ] && { /bin/sh '\(hook.path)'; rm -f '\(hook.path)'; }\n"
            + "exec '\(try BackupTests.restic().path)' \"$@\"\n"
        try script.write(to: program, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        return (program, { commands in try (commands.joined(separator: "\n") + "\n").write(to: hook, atomically: true, encoding: .utf8) })
    }

    static func chmod(_ mode: Int, _ urls: URL...) throws {
        for url in urls { try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path) }
    }

    @Test("备份时读不出的（没权限读的文件夹、这回没读出来的文件）照样记成本机异常、留住备份里最后那一份，比的时候又读得出也照记；放开权限以后丢了的那种下回自己消掉")
    func unreadable() async throws {
        let (program, before) = try Self.restic()
        let mac = try await D.mac(program: program)
        let disk = try BackupTests.temporary("T7")
        _ = try await mac.add(disk)
        for name in ["一条", "二条"] { try await mac.save(name, ["图片/1.webp"]) }
        try await mac.backUp()
        let items = mac.root.appending(path: "收藏/X/@tester")
        let back = items.appending(path: "一条/图片/1.webp"), folder = items.appending(path: "二条/图片")
        defer { try? Self.chmod(0o644, back); try? Self.chmod(0o755, folder) }
        try Self.chmod(0, back, folder)
        try before(["chmod 644 '\(back.path)'"])  // 备份完、比之前那张又读得出了
        mac.clock.pass(days: 0.01)
        try await mac.backUp(ok: false)
        #expect(try await mac.differences() == ["一条 图片/1.webp": "damaged", "二条 图片/1.webp": "missing"],
                "防：一时读不出、没权限读的不记——硬盘坏道、权限一直不对时以后每一份都没有它，最后那份到期被清掉")
        let kept = try await D.versions(disk).filter(\.kept).flatMap(\.files)
        #expect(Set(kept) == ["收藏/X/@tester/一条/图片/1.webp", "收藏/X/@tester/二条/图片/1.webp"], "最后有它们的那一份留住了")

        try Self.chmod(0o755, folder)
        mac.clock.pass(days: 0.01)
        try await mac.backUp()
        #expect(try await mac.differences()["二条 图片/1.webp"] == nil, "放开权限、备份进去了：丢了的那条自己消掉")
    }

    @Test("比的时候资料库读不到（放资料库的外接硬盘拔了）：这回不比、不往后走、不建留存版本；插回来下回备份接着比，访达里删的照样认得出")
    func unplugged() async throws {
        let (program, before) = try Self.restic()
        let mac = try await D.mac(program: program)
        let disk = try BackupTests.temporary("T7")
        _ = try await mac.add(disk)
        try await mac.save("一条", ["图片/1.webp", "图片/2.webp", "图片/3.webp"])
        try await mac.backUp()
        let pictures = mac.root.appending(path: "收藏/X/@tester/一条/图片")
        let unplugged = mac.root.deletingLastPathComponent().appending(path: "拔了")
        defer {
            if FileManager.default.fileExists(atPath: unplugged.path) {  // 没走到插回来那一步：照样插回来，好收拾
                try? FileManager.default.removeItem(at: mac.root)
                try? FileManager.default.moveItem(at: unplugged, to: mac.root)
            }
            try? Self.chmod(0o644, pictures.appending(path: "1.webp"), pictures.appending(path: "2.webp"))
        }
        try mac.delete("收藏/X/@tester/一条/图片/3.webp")
        try Self.chmod(0, pictures.appending(path: "1.webp"), pictures.appending(path: "2.webp"))  // 硬盘拔到一半：这两张没读出来
        try before(["mv '\(mac.root.path)' '\(unplugged.path)'"])  // 拔了；已经打开的核心库还读写得了，只有看一眼资料库才知道
        mac.clock.pass(days: 0.01)
        try await mac.backUp(ok: false)
        try? FileManager.default.removeItem(at: mac.root)  // restic 比的时候在原来的位置建了它自己的缓存
        try FileManager.default.moveItem(at: unplugged, to: mac.root)
        #expect(try await mac.differences().isEmpty, "防：硬盘一拔，没读出来的全成了丢了、坏了")
        #expect(try await D.versions(disk).filter(\.kept).isEmpty, "防：拔着硬盘还给认错的那几个建留存版本")

        try Self.chmod(0o644, pictures.appending(path: "1.webp"), pictures.appending(path: "2.webp"))
        mac.clock.pass(days: 0.01)
        try await mac.backUp()
        #expect(try await mac.differences() == ["一条 图片/3.webp": "missing"], "插回来接着比：访达里删的认得出；拔的那回没读出来的两张这回备份进去了，不算")
    }

    @Test("本机异常发一回系统通知：几条收藏算几条，同一批再比几回也只说一回；又丢了新的只说新的")
    func notifiesOnce() async throws {
        let mac = try await D.mac()
        let disk = try BackupTests.temporary("T7")
        _ = try await mac.add(disk)
        for name in ["一条", "二条", "三条"] { try await mac.save(name, ["图片/1.webp", "图片/2.webp"]) }
        try await mac.backUp()
        #expect(try await mac.backups.newWarnings() == [])
        try mac.delete("收藏/X/@tester/一条/图片/1.webp")
        try mac.delete("收藏/X/@tester/一条/图片/2.webp")
        try mac.write("收藏/X/@tester/二条/图片/1.webp", 100)
        mac.clock.pass(days: 0.01)
        try await mac.backUp()
        #expect(try await mac.backups.newWarnings() == ["2 条收藏的文件丢失或损坏，并非在 himind 中删除，可在设置「备份」中整理备份、从备份恢复"],
                "一条丢了两张、二条坏了一张：算两条收藏，不按文件数")
        #expect(try await mac.backups.newWarnings() == [], "说过了：下一分钟再看不再说")
        mac.clock.pass(days: 0.01)
        try await mac.backUp()
        #expect(try await mac.backups.newWarnings() == [], "同一批：再备份、再比一回也不再说")
        try mac.delete("收藏/X/@tester/三条/图片/1.webp")
        mac.clock.pass(days: 0.01)
        try await mac.backUp()
        #expect(try await mac.backups.newWarnings() == ["1 条收藏的文件丢失或损坏，并非在 himind 中删除，可在设置「备份」中整理备份、从备份恢复"],
                "又丢了一条：只说新的这一条")
    }

    @Test("从备份还原暂停着：也不备份（也就不比差异，不会把还没下回来的当成丢了）")
    func pausedRestore() async throws {
        let mac = try await D.mac()
        let disk = try BackupTests.temporary("T7")
        _ = try await mac.add(disk)
        try await mac.save("一条", ["图片/1.webp"])
        try RestoreRecord(phase: .files, source: .init(kind: .folder, location: disk.path), snapshot: "a", snapshotTime: Date(), paused: true)
            .write(mac.root)
        await #expect { _ = try await mac.backups.start(only: nil) } throws: { error in
            (error as? Rejection)?.message == "正在从备份还原，请在还原完成后再备份"
        }
    }
}
