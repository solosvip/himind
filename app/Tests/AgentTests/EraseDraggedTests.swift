import Foundation
import Shared
import Testing
@testable import Agent

// 从备份删除拖进来的文件时认清是哪一个（备份整理待定第 210 张）：两台电脑同一天拖进同名的文件，备份里路径一样。restic 是真的。
@Suite struct EraseDraggedTests: TidyTesting {
    typealias M = BackupMacsTests

    /// 旧的那台（MacBook Pro）先备份过一回；新的那台（Mac mini）当作从它还原来的
    private func twoMacs(_ disk: URL) async throws -> (pro: D.Mac, mini: D.Mac) {
        let pro = try await M.mac(M.pro, disk)
        try await pro.backUp()
        let mini = try await M.mac(M.mini, disk, sharing: pro)
        return (pro, mini)
    }

    private func erase(_ mac: D.Mac, _ folder: String) async throws {
        _ = try await mac.backups.eraseNow([folder])
        await mac.backups.finish()
    }

    @Test("两台电脑同一天拖进同名、内容不同的文件：这台从备份删除，另一台的那份还在")
    func keepsTheOtherOne() async throws {
        let disk = try BackupTests.temporary("T7")
        let (pro, mini) = try await twoMacs(disk)
        let theirs = try await drag(pro, "照片.jpg", try #require(FakeImageServer.image(96, 48, .jpeg)))
        let own = try await drag(mini, "照片.jpg", try #require(FakeImageServer.image(64, 48, .jpeg)))
        try #require(theirs.path == own.path, "（检查自己的准备）两台的在备份里是同一个路径")
        try await pro.backUp()
        try await mini.backUp()
        try await purge(mini, [own])
        try await mini.library.retireBackupOthers()
        try await mini.backUp()
        try await decide(mini, [(.only, own.folder, .delete)])
        try await erase(mini, own.folder)
        let versions = try await D.versions(disk)
        #expect(!versions.contains { !$0.tags.contains(M.pro.tag) && $0.files.contains(own.path) }, "这台的没删掉")
        #expect(versions.contains { $0.tags.contains(M.pro.tag) && $0.files.contains(theirs.path) }, "另一台的被删掉了")
    }

    @Test("旧电脑并过来的同一个文件：两台写的那几份里都有，从备份删除两边都删掉")
    func erasesBothCopiesOfTheSameFile() async throws {
        let disk = try BackupTests.temporary("T7")
        let (pro, mini) = try await twoMacs(disk)
        var item = try await drag(pro, "笔记.md", Data("# 旧电脑上拖进来的\n".utf8))
        try await pro.backUp()
        try await mini.backUp()
        _ = try await mini.backups.decideMacs(.retired, merge: true)
        await mini.backups.finish()
        item.id = try #require(try mini.database.rows("SELECT id FROM items WHERE folder = ?", [.text(item.folder)]).first?[0].integer)
        try await mini.backUp()
        try await purge(mini, [item])
        try await mini.backUp()
        try await decide(mini, [(.only, item.folder, .delete)])
        try await erase(mini, item.folder)
        let left = try await D.versions(disk).filter { $0.files.contains(item.path) }
        #expect(left.isEmpty, "还留在：\(left.map(\.tags))")
    }

    @Test("认不出备份里哪几份是它（列不出来、读不出来）：一处都不删，好了以后再删", arguments: ["find", "restore"])
    func waitsWhenUnsure(step: String) async throws {
        let disk = try BackupTests.temporary("T7"), tool = try Tool()
        let mac = try await D.mac(program: tool.program)
        _ = try await mac.add(disk)
        let one = try await drag(mac, "照片.jpg", try #require(FakeImageServer.image(64, 48, .jpeg)))
        try await mac.backUp()
        try await purge(mac, [one])
        try await mac.backUp()
        try await decide(mac, [(.only, one.folder, .delete)])
        let holding = { try await D.versions(disk).filter { $0.files.contains(one.path) }.count }
        let before = try await holding()
        try #require(before > 0)
        try tool.set(tool.broken, step)
        try await erase(mac, one.folder)
        #expect(try await holding() == before, "没认出是哪个就动了备份")
        try tool.set(tool.broken, nil)
        try await erase(mac, one.folder)
        #expect(try await !D.versions(disk).contains { $0.files.contains(one.path) })
    }

    @Test("带音标的字放进 find 命令行会被系统换写法：用 * 顶替；方括号这些照字面写")
    func findPatterns() {
        #expect(Backups.findPattern("/收藏/图片/照片[1] ?.jpg") == "/收藏/图片/照片\\[1\\] \\?.jpg")
        #expect(Backups.findPattern("/收藏/图片/がぎ é.jpg") == "/收藏/图片/** *.jpg")
    }
}
