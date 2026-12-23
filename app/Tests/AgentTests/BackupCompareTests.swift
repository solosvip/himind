import Foundation
import Shared
import Testing
@testable import Agent

// 比差异怎么算（备份整理第 03 张，BackupCompare）：不碰 restic、不碰核心库，只看给什么、回什么。真走一遍的在 BackupDifferenceTests。
@Suite struct BackupCompareTests {
    static func snapshot(_ hour: Int, tags: [String] = ["himind"]) -> Restic.Snapshot {
        .init(time: String(format: "2026-12-01T%02d:00:00.123456789Z", hour), id: "s\(hour)", tags: tags)
    }

    static func at(_ hour: Int, _ minute: Int = 0) -> Date {
        Restic.time(String(format: "2026-12-01T%02d:%02d:00Z", hour, minute))!
    }

    static let path = "/收藏/X/@a/一条/图片/1.webp"

    static func lost(_ steps: [(String, String)]...) -> BackupCompare.Lost {
        var lost = BackupCompare.Lost()
        for (index, step) in steps.enumerated() {
            for (path, modifier) in step { lost.apply(.init(messageType: "change", path: path, modifier: modifier), from: snapshot(index)) }
        }
        return lost
    }

    @Test("一份一份往后推：没了又回来的不算，回来又没的算后一回；只看收藏里的文件，文件夹、数据库快照、头像不看")
    func steps() {
        #expect(Self.lost([(Self.path, "-")]).gone[Self.path]?.id == "s0")
        #expect(Self.lost([(Self.path, "-")], [(Self.path, "+")]).gone.isEmpty)
        #expect(Self.lost([(Self.path, "-")], [(Self.path, "+")], [(Self.path, "-")]).gone[Self.path]?.id == "s2")
        #expect(Self.lost([("/收藏/X/@a/一条/图片/", "-"), ("/.备份快照/核心库.sqlite", "-"), ("/收藏/X/.头像/1.webp", "-"), (Self.path, "U")]).gone.isEmpty)
        let changed = Self.lost([(Self.path, "M")], [(Self.path, "M")])
        #expect(changed.changed[Self.path]?.id == "s0", "坏过两回：好的是头一回之前那份")
        #expect(Self.lost([(Self.path, "M")], [(Self.path, "-")]).changed.isEmpty, "变了又没了的只算没了")
    }

    @Test("留存版本里有、现在没有的：普通那几份里有更晚的用更晚的，一样晚的用留存版本（不用再建）")
    func adopt() {
        var strangers = BackupCompare.Lost()
        strangers.apply(.init(messageType: "change", path: Self.path, modifier: "-"), from: .init(time: Self.snapshot(1).time, id: "kept", tags: ["himind-kept"]))
        var later = BackupCompare.Lost()
        later.apply(.init(messageType: "change", path: Self.path, modifier: "-"), from: Self.snapshot(2))
        later.adopt(strangers)
        #expect(later.gone[Self.path]?.id == "s2")
        var same = BackupCompare.Lost()
        same.apply(.init(messageType: "change", path: Self.path, modifier: "-"), from: Self.snapshot(1))
        same.adopt(strangers)
        #expect(same.gone[Self.path]?.id == "kept")
    }

    static func facts(done: Bool, place: String = "图片/1.webp", url: String = "a", updated: Date = at(0), removed: [BackupCompare.Facts.Removed] = [], item: Date = at(0)) -> BackupCompare.Facts {
        .init(exists: true, updatedAt: item, files: [.init(place: place, url: url, done: done, updatedAt: updated)], removed: removed)
    }

    static func gone(_ facts: BackupCompare.Facts, first: Bool = false, exists: Bool = false, unreadable: Set<String> = [], path: String = path) -> BackupCompare.Found? {
        BackupCompare.judge(gone: path, from: snapshot(5), facts, first: first, exists: { _ in exists }, unreadable: unreadable)
    }

    @Test("用户删的才算「仅在备份」；核心库说已下载的一律是异常，永远不会归到能从备份删除的那一类")
    func anomaliesNeverDeletable() {
        let removed = BackupCompare.Facts.Removed(file: "图片/1.webp", url: "a", at: Self.at(6))
        #expect(Self.gone(Self.facts(done: false, removed: [removed]))?.kind == .gone)
        for first in [false, true] {
            for removed in [[], [removed]] {
                #expect(Self.gone(Self.facts(done: true, removed: removed), first: first)?.kind == .missing, "核心库说存好了、硬盘上没有")
                #expect(Self.gone(Self.facts(done: true, removed: removed), first: first, exists: true, unreadable: [Self.path])?.kind == .damaged, "读不出来")
                #expect(Self.gone(Self.facts(done: true, removed: removed), first: first, exists: true) == nil, "还好好的（备份时正好在换）")
            }
        }
        #expect(Self.gone(.init(exists: true)) == nil, "收藏里已经没有这个文件")
        #expect(Self.gone(.init()) == nil, "收藏不在、也没有彻底删除的记录：不是用户在这里删的")
        #expect(Self.gone(.init(purged: true))?.kind == .purged)
        #expect(Self.gone(.init(), first: true)?.kind == .purged, "升级以前彻底删除的没有记录")
        #expect(Self.gone(Self.facts(done: true), path: "/收藏/X/@a/一条/内容.md") == nil)
        #expect(Self.gone(Self.facts(done: true), path: "/收藏/X/@a/一条/.原始数据.json")?.kind == .missing)
    }

    @Test("同一个名字重排编号前后是两张图：照删的时间认是哪一张；现在排到别的名字也认得")
    func renumbered() {
        let first = BackupCompare.Facts.Removed(file: "图片/1.webp", url: "a", at: Self.at(6)), second = BackupCompare.Facts.Removed(file: "图片/1.webp", url: "b", at: Self.at(9))
        var facts = Self.facts(done: false, place: "图片/3.webp", url: "a", removed: [second, first])
        facts.files.append(.init(place: "图片/1.webp", url: "b", done: false, updatedAt: Self.at(9)))
        #expect(Self.gone(facts)?.url == "a", "那一份（5 点）之后头一回删的是 a")
        #expect(BackupCompare.judge(gone: Self.path, from: Self.snapshot(8), facts, first: false, exists: { _ in false }, unreadable: [])?.url == "b")
        // 没有删的记录、那以后又重新抓取过：说不准是哪张，不记地址
        #expect(Self.gone(Self.facts(done: false, item: Self.at(7)))?.url == "")
        #expect(Self.gone(Self.facts(done: false, item: Self.at(3)))?.url == "a")
    }

    @Test("还原以后核对出来的（已经改成只记地址、记着文件丢失）：归「本机异常」；后来重新抓取、换成别的图了，不拿它认；用户又删过的照用户删的")
    func settled() {
        let missing = BackupCompare.Facts.Removed(file: "图片/1.webp", url: "a", at: Self.at(6), missing: true)
        for item in [3, 9] { #expect(Self.gone(Self.facts(done: false, removed: [missing], item: Self.at(item)))?.kind == .missing) }
        let moved = Self.gone(Self.facts(done: false, place: "图片/2.webp", removed: [missing], item: Self.at(9)))
        #expect(moved?.kind == .missing && moved?.url == "a", "重新排到别的名字也认得")
        let replaced = Self.gone(Self.facts(done: false, url: "b", removed: [missing], item: Self.at(9)))
        #expect(replaced?.kind == .gone && replaced?.url == "", "那个名字现在是另一张：说不准，不记地址")
        #expect(Self.gone(Self.facts(done: true, url: "b", removed: [missing]))?.url == "b", "核心库说存好了、硬盘上没有：照现在这个名字认")
        let removed = BackupCompare.Facts.Removed(file: "图片/1.webp", url: "a", at: Self.at(6))
        #expect(Self.gone(Self.facts(done: false, removed: [removed]))?.kind == .gone)
        #expect(Self.gone(Self.facts(done: false, url: "b", removed: [removed])) == nil, "用户删的那张已经不在对话里：不算")
    }

    @Test("内容变了：himind 动过的不算坏，没动过的算；没存好的、不是图片视频的不算")
    func changed() {
        let judge = { (facts: BackupCompare.Facts, path: String) in BackupCompare.judge(changed: path, from: Self.snapshot(5), facts)?.kind }
        #expect(judge(Self.facts(done: true, updated: Self.at(3)), Self.path) == .damaged)
        #expect(judge(Self.facts(done: true, updated: Self.at(6)), Self.path) == nil)
        #expect(judge(Self.facts(done: false, updated: Self.at(3)), Self.path) == nil)
        #expect(judge(Self.facts(done: true, updated: Self.at(3)), "/收藏/X/@a/一条/内容.md") == nil)
        #expect(judge(.init(), Self.path) == nil)
    }
}
