import Foundation
import Testing
@testable import Agent

// 从备份删除时，哪几份里去掉哪些（备份整理第 06 张）：只算，不碰 restic。真删一遍在 TidyEraseTests。
struct BackupEraseTests {
    /// 第几天的一份（01～28）
    private static func snapshot(_ day: Int, kept: Bool = false, id: String? = nil, original: String? = nil) -> Restic.Snapshot {
        .init(time: time(day), id: id ?? "\(kept ? "留存" : "普通")\(day)", tags: kept ? ["himind", Backups.keptTag] : ["himind"], original: original)
    }

    private static func time(_ day: Int) -> String { "2026-11-\(String(format: "%02d", day))T08:00:00.123456+08:00" }

    private static func target(_ file: String, _ day: Int, folder: String = "收藏/X/@a/一条") -> BackupErase.Target {
        .init(id: 1, folder: folder, file: file, bytes: nil, time: time(day))
    }

    /// 算出来的：「1 2+留存2 → 图片/1.webp」
    private static func plan(_ targets: [BackupErase.Target], spared: [String: [String]] = [:], whole: Set<String> = [], _ snapshots: [Restic.Snapshot]) -> [String] {
        BackupErase.steps(targets, spared: spared, whole: whole, snapshots: snapshots).map { step in
            step.snapshots.map(\.id).joined(separator: " ") + " → " + step.paths.map { $0.replacingOccurrences(of: "/收藏/X/@a/一条", with: "") }.joined(separator: " ")
        }
    }

    private static let all = (1...5).map { snapshot($0) } + [snapshot(2, kept: true), snapshot(4, kept: true)]

    @Test("到它最后在的那一份为止（普通的、留存的都改）；更晚的里同名的是别的，不碰")
    func upTo() {
        #expect(Self.plan([Self.target("图片/1.webp", 2)], Self.all) == ["普通1 普通2 留存2 → /图片/1.webp"])
        #expect(Self.plan([Self.target("图片/1.webp", 2), Self.target("图片/2.webp", 4)], Self.all)
            == ["普通1 普通2 留存2 → /图片/1.webp /图片/2.webp", "普通3 普通4 留存4 → /图片/2.webp"])
        #expect(Self.plan([], Self.all).isEmpty)
        #expect(Self.plan([Self.target("图片/1.webp", 2)], []).isEmpty)
    }

    @Test("同一个名字还有别的一处没要删：有它的那一份、更早的不碰；更晚的那处不影响")
    func spared() {
        let path = "/收藏/X/@a/一条/图片/1.webp"
        #expect(Self.plan([Self.target("图片/1.webp", 4)], spared: [path: [Self.time(2)]], Self.all) == ["普通3 普通4 留存4 → /图片/1.webp"])
        #expect(Self.plan([Self.target("图片/1.webp", 4)], spared: [path: [Self.time(1), Self.time(2)]], Self.all) == ["普通3 普通4 留存4 → /图片/1.webp"], "照最晚的那一处")
        #expect(Self.plan([Self.target("图片/1.webp", 2)], spared: [path: [Self.time(4)]], Self.all) == ["普通1 普通2 留存2 → /图片/1.webp"])
        #expect(Self.plan([Self.target("图片/1.webp", 2)], spared: [path: [Self.time(2)]], Self.all).isEmpty, "分不清的一份也不碰")
        #expect(Self.plan([Self.target("图片/1.webp", 4), Self.target("图片/2.webp", 4)], spared: [path: [Self.time(2)]], Self.all)
            == ["普通1 普通2 留存2 → /图片/2.webp", "普通3 普通4 留存4 → /图片/1.webp /图片/2.webp"], "别的名字照旧")
        // 两处都要删：各到各的
        #expect(Self.plan([Self.target("图片/1.webp", 2), Self.target("图片/1.webp", 4)], Self.all)
            == ["普通1 普通2 留存2 → /图片/1.webp /图片/1.webp", "普通3 普通4 留存4 → /图片/1.webp"])
    }

    @Test("里面的全要删的文件夹：写一行，到最晚的那一处为止；别的收藏的不跟着")
    func whole() {
        #expect(Self.plan([Self.target("图片/1.webp", 2), Self.target("图片/2.webp", 4), Self.target("视频/3.mp4", 2)], whole: ["/收藏/X/@a/一条/图片"], Self.all)
            == ["普通1 普通2 留存2 → /图片 /视频/3.mp4", "普通3 普通4 留存4 → /图片"])
        #expect(Self.plan([Self.target("图片/1.webp", 2, folder: "收藏/X/@a/另一条")], whole: ["/收藏/X/@a/一条/图片"], Self.all)
            == ["普通1 普通2 留存2 → /收藏/X/@a/另一条/图片/1.webp"])
    }

    @Test("上回改到一半的：新的写好了、旧的还没去掉，去掉新的那份；留存版本是照普通的那份建的，不算")
    func half() {
        let old = Self.snapshot(2, id: "旧"), new = Self.snapshot(2, id: "新", original: "旧")
        #expect(BackupErase.half([old, new, Self.snapshot(3)]).map(\.id) == ["新"])
        #expect(BackupErase.half([new, Self.snapshot(3)]).isEmpty, "旧的已经去掉了：改好了")
        #expect(BackupErase.half([old, Self.snapshot(2, kept: true, original: "旧")]).isEmpty, "防：把留存版本当成改到一半的去掉")
        #expect(BackupErase.half([old, Self.snapshot(3, original: "旧")]).isEmpty, "时间不一样的不是它改出来的")
    }
}
