import Foundation
import Shared
import Testing
@testable import Agent

// 比差异碰到大资料库要多久、多占多少空间（备份整理第 03 张）：10 万个文件、90 份历史版本、一次删掉 5 万个。restic 是真的，备份到临时文件夹。
// 造 90 份要几分钟，按需跑：cd app && HIMIND_DIFFERENCE_SCALE=1 swift test --filter BackupDifferenceScaleTests（结果记在 .scratch/备份整理/issues/03）。
@Suite(.enabled(if: ProcessInfo.processInfo.environment["HIMIND_DIFFERENCE_SCALE"] == "1", "按需跑，见文件开头"))
struct BackupDifferenceScaleTests {
    static let items = 10_000, filesEach = 10, versions = 90

    static func bytes(_ folder: URL) -> Int64 {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        var total: Int64 = 0
        while let file = files?.nextObject() as? URL { total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return total
    }

    @Test("10 万个文件、90 份、5 万处：头一回比、日常一回比各多久，留存版本多占多少")
    func scale() async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await BackupDifferenceTests.mac()
        _ = try await mac.add(disk)
        let database = try mac.database
        try database.transaction {
            for item in 1...Self.items {
                let folder = "收藏/X/@作者\(item % 200)/2026-11-21 第 \(item) 条编造的推文"
                try database.execute("""
                    INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                    VALUES (?, 'x', ?, 'https://x.com/tester/status/1', 'u', 'tester', '2026-10-22T08:00:00Z', '2026-10-22T08:00:00Z', '2026-10-22T08:00:00Z', ?, 'unread', '编造')
                    """, [.integer(Int64(item)), .text("\(item)"), .text(folder)])
                try FileManager.default.createDirectory(at: mac.root.appending(path: folder + "/图片"), withIntermediateDirectories: true)
                for file in 1...Self.filesEach {
                    try database.execute("INSERT INTO files (item_id, name, url, kind, listed, state, updated_at) VALUES (?, ?, ?, 'image', 0, 'done', '2026-10-22T08:00:00Z')",
                                         [.integer(Int64(item)), .text("\(file).webp"), .text("https://example.com/\(item)/\(file)")])
                    try Data("\(item)-\(file)-\(UUID().uuidString)".utf8).write(to: mac.root.appending(path: "\(folder)/图片/\(file).webp"))
                }
            }
        }
        let restic = Restic(program: try BackupTests.restic(), cache: mac.library.folder(.cache).appending(path: "restic"))
        let repository = disk.appending(path: BackupAPI.folderName).path
        let tag = try await mac.backups.ownTag()
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd HH:mm:ss"
        func backup(_ time: Date) async throws {
            let done = try await restic.run(["backup", ".", "--host", Backups.host, "--tag", "himind", "--tag", tag, "--time", stamp.string(from: time),
                                             "--exclude", "/数据库", "--exclude", "/缓存"], repository: repository, password: BackupTests.password, in: mac.root)
            try #require(done.code == 0, "\(done.said)")
        }
        try await mac.backUp()
        try database.script("UPDATE backup_destinations SET compared = NULL, compared_at = NULL")
        // 90 份，每天改一点点（一条的文字）
        for day in 1..<Self.versions {
            try Data("第 \(day) 天".utf8).write(to: mac.root.appending(path: "收藏/X/@作者\(day)/2026-11-21 第 \(day) 条编造的推文/内容.md"))
            try await backup(Date().addingTimeInterval(Double(day - Self.versions) * 86_400))
        }
        // 没删什么的头一回：90 份挨个比
        var start = Date()
        try await mac.backUp()
        print("规模：90 份头一回比（没有不同）连备份 \(Date().timeIntervalSince(start)) 秒")
        start = Date()
        try await mac.backUp()
        let idle = Date().timeIntervalSince(start)
        print("规模：什么都没变、日常一回连备份 \(idle) 秒")

        try database.execute("UPDATE files SET state = 'remote', updated_at = ? WHERE item_id <= ?", [.text(CoreDatabase.timestamp(mac.clock.now)), .integer(Int64(Self.items / 2))])
        for item in 1...(Self.items / 2) {
            try mac.delete("收藏/X/@作者\(item % 200)/2026-11-21 第 \(item) 条编造的推文/图片")
        }
        let before = Self.bytes(disk)
        start = Date()
        try await mac.backUp()
        let many = Date().timeIntervalSince(start)
        print("规模：一回删掉 5 万个，连备份、留存、记下 \(many) 秒；备份文件夹多了 \((Self.bytes(disk) - before) >> 10) KB，核心库 \(Self.bytes(mac.library.folder(.database)) >> 20) MB")
        let rows = try await mac.library.differences()
        #expect(rows.count == Self.items / 2 * Self.filesEach && rows.allSatisfy { $0.places.count == 1 })
        #expect(many < 300)
        start = Date()
        try await mac.backUp()
        print("规模：记着 5 万处以后，日常一回连备份 \(Date().timeIntervalSince(start)) 秒")
    }
}
