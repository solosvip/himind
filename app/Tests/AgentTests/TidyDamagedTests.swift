import Foundation
import Shared
import Testing
@testable import Agent

// 网上收来的图片、视频坏了以后（备份整理第 12 张）：又坏一回、在访达里删掉、在应用里删掉，恢复拿回来的都是坏之前的那一份。
@Suite struct TidyDamagedTests: TidyTesting {
    static let names = ["图片/1.webp", "视频/2.mp4"]

    private func paths(_ name: String) -> [String] { Self.names.map { "\(Self.folder(name))/\($0)" } }

    @Test("坏了报过以后又坏一回、在访达里删、在应用里删：清过一回旧版本，恢复拿回来的逐字节还是坏之前的那一份")
    func keepsTheGoodOne() async throws {
        let disk = try BackupTests.temporary("T7"), later = try BackupTests.temporary("后加的")
        let mac = try await D.mac()
        let first = try await mac.add(disk)
        try await mac.save("又坏的", Self.names)
        try await mac.save("访达里删的", Self.names)
        let removed = try await mac.save("应用里删的", Self.names)
        let all = paths("又坏的") + paths("访达里删的") + paths("应用里删的")
        let good = try all.map { try mac.data($0) }
        try await mac.backUp()
        // 「应用里删的」坏成一样大小：恢复只核对大小，这一种认不出来，只能靠不从坏的那份取
        for path in paths("又坏的") + paths("访达里删的") { try mac.write(path, 2000) }
        for path in paths("应用里删的") { try mac.write(path, 3000) }
        try await mac.backUp()
        let told = try await mac.library.differences()
        #expect(told.count == 6 && told.allSatisfy { $0.kind == .damaged && $0.bytes == 3000 }, "\(told)")
        let time = try #require(told.first?.places[first])

        // 记下以后才加的备份位置：里面存的已经是坏的
        _ = try await mac.add(later)
        try await mac.backUp()
        for path in paths("又坏的") { try mac.write(path, 2500) }
        for path in paths("访达里删的") { try mac.delete(path) }
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [removed]))
        try await mac.backUp()
        let rows = try await mac.library.differences()
        #expect(rows.count == 6 && rows.allSatisfy { $0.bytes == 3000 }, "防：大小跟着坏的那份改了\n\(rows)")
        #expect(rows.allSatisfy { $0.places[first] == time }, "防：挪到坏的那份上\n\(rows)")
        #expect(rows.allSatisfy { Array($0.places.keys) == [first] }, "防：后加的位置里那份坏的也算数（应用里删的改记成用户删的也一样）\n\(rows)")

        try await D.history(mac, disk)
        mac.clock.pass(days: 8)
        try await mac.backUp()
        let left = try await D.versions(disk)
        #expect(!left.contains { !$0.kept && $0.time <= time }, "防检查空转：原来那几份真的清掉了")

        try await decide(mac, [(.broken, Self.folder("又坏的"), .restore), (.broken, Self.folder("访达里删的"), .restore), (.only, Self.folder("应用里删的"), .restore)])
        #expect(try all.map { try mac.data($0) } == good)
        #expect(try await mac.library.differences().isEmpty)
    }

    /// 坏成一样大小、报过、应用里删掉；坏了以后又加了一个位置（里面只有坏的）。回：收藏、好的内容、两个位置
    private func brokenThenRemoved(_ mac: D.Mac) async throws -> (good: [Data], disk: URL, later: URL) {
        let disk = try BackupTests.temporary("T7"), later = try BackupTests.temporary("后加的")
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", Self.names)
        let good = try paths("一条").map { try mac.data($0) }
        try await mac.backUp()
        for path in paths("一条") { try mac.write(path, 3000) }
        try await mac.backUp()
        _ = try await mac.add(later)
        try await mac.backUp()
        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        try await mac.backUp()
        return (good, disk, later)
    }

    @Test("坏成一样大小的、在应用里删掉的：原来那个位置没连着时不从后加的位置取回坏的，连上以后取回好的")
    func waitsForTheGoodCopy() async throws {
        let mac = try await D.mac()
        let (good, disk, _) = try await brokenThenRemoved(mac)
        let away = disk.deletingLastPathComponent().appending(path: "拔了")
        try FileManager.default.moveItem(at: disk, to: away)
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(paths("一条").allSatisfy { !FileManager.default.fileExists(atPath: mac.root.appending(path: $0).path) }, "从后加的位置取回了坏的")
        #expect(try await counts(mac)?.restoring == 1, "等原来那个位置")
        try FileManager.default.moveItem(at: away, to: disk)
        try await decide(mac, [(.only, Self.folder("一条"), .restore)])
        #expect(try paths("一条").map { try mac.data($0) } == good)
    }

    @Test("原来那个备份位置移除了、剩下的只有坏的：记成备份中没有此文件，不拿坏的充数")
    func onlyBadCopyLeft() async throws {
        let disk = try BackupTests.temporary("T7"), later = try BackupTests.temporary("后加的")
        let mac = try await D.mac()
        let first = try await mac.add(disk)
        _ = try await mac.save("一条", ["图片/1.webp"])
        let path = paths("一条")[0]
        try await mac.backUp()
        try mac.write(path, 3000)
        try await mac.backUp()
        _ = try await mac.add(later)
        try await mac.backUp()
        try mac.write(path, 3000)
        try await mac.backUp()
        _ = try await mac.backups.remove(id: first)
        try await decide(mac, [(.broken, Self.folder("一条"), .restore)])
        #expect(try await mac.library.tidyList(.broken).map(\.problem) == ["备份中没有此文件"], "拿坏的充了数")
    }

    @Test("坏了、报过、在应用里删掉、再选「从备份删除」：两个位置的哪一份里都没有了")
    func erasesEveryCopy() async throws {
        let mac = try await D.mac()
        let (_, disk, later) = try await brokenThenRemoved(mac)
        try await decide(mac, [(.only, Self.folder("一条"), .delete)])
        _ = try await mac.backups.eraseNow([Self.folder("一条")])
        await mac.backups.finish()
        for one in [disk, later] {
            let left = try await D.versions(one).flatMap(\.files).filter { paths("一条").contains($0) }
            #expect(left.isEmpty, "\(one.lastPathComponent) 里还有：\(left)")
        }
    }

    @Test("升级：老库里已经记着的本机异常补上哪天发现坏的，改记成用户删的以后也不往后改、后加的位置不从那儿取")
    func upgrades() throws {
        let old = try SQLite(path: try BackupTests.temporary("旧库").appending(path: "旧.sqlite").path)
        let step = try #require(CoreDatabase.migrations.firstIndex { $0.contains("ADD COLUMN broken_at") })
        for migration in CoreDatabase.migrations.prefix(step) { try old.script(migration) }
        try old.script("""
            INSERT INTO backup_destinations (id, kind, name, location, added_at)
              VALUES ('a', 'folder', 'A', '/a', '2026-11-01T00:00:00Z'), ('b', 'folder', 'B', '/b', '2026-11-15T00:00:00Z');
            INSERT INTO backup_differences (folder, file, url, kind, bytes, at)
              VALUES ('收藏/X/@tester/一条', '图片/1.webp', 'u', 'damaged', 3000, '2026-11-10T00:00:00.000Z');
            INSERT INTO backup_places (difference, destination, time) VALUES (1, 'a', '2026-11-09T00:00:00Z');
            """)
        for migration in CoreDatabase.migrations.dropFirst(step) { try old.script(migration) }
        // 应用里删掉（触发器改记成用户删的），下一回两个位置都比到它没了
        try old.script("UPDATE backup_differences SET kind = 'gone', at = '2026-11-20T00:00:00.000Z'")
        let place = BackupCompare.Place(folder: "收藏/X/@tester/一条", file: "图片/1.webp")
        let found = BackupCompare.Found(place: place, kind: .gone, url: "u", path: "/收藏/X/@tester/一条/图片/1.webp", from: "2026-11-19T00:00:00Z")
        for destination in ["a", "b"] {
            try BackupDifferences(old).record([found], bytes: [found.path: 2000], destination: destination, at: Date(timeIntervalSince1970: 1_800_000_000))
        }
        let written = "SELECT destination || ' ' || time || ' ' || last_time || ' ' || bad FROM backup_places ORDER BY destination"
        let places = try old.rows(written).compactMap { $0[0].text }
        #expect(places == ["a 2026-11-09T00:00:00Z 2026-11-19T00:00:00Z 0", "b 2026-11-19T00:00:00Z 2026-11-19T00:00:00Z 1"], "\(places)")
        #expect(try old.rows("SELECT bytes FROM backup_differences").first?[0].integer == 3000)
    }

    @Test("坏了以后在 himind 里重新下载、又存好了：不再算坏，以后再坏从新的那份取")
    func downloadedAgain() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let item = try await mac.save("一条", Self.names)
        try await mac.backUp()
        for path in paths("一条") { try mac.write(path, 2000) }
        try await mac.backUp()

        _ = try await mac.library.removeMedia(MediaAPI.Target(ids: [item]))
        for path in paths("一条") { try mac.write(path, 2800) }
        try mac.database.execute("UPDATE files SET state = 'done', updated_at = ? WHERE item_id = ?",
                                 [.text(CoreDatabase.timestamp(mac.clock.now)), .integer(item)])
        #expect(try await mac.library.differences().isEmpty)
        try await mac.backUp()
        let new = try paths("一条").map { try mac.data($0) }
        for path in paths("一条") { try mac.write(path, 1000) }
        try await mac.backUp()

        try await decide(mac, [(.broken, Self.folder("一条"), .restore)])
        #expect(try paths("一条").map { try mac.data($0) } == new)
    }
}
