import Foundation
import Shared
import Testing
@testable import Agent

// 「整理备份」碰到大资料库（备份整理第 05、06 张）：1 万条收藏、每条 10 个文件全删了，10 万处差异。
// 备份页开着时每几秒问一回各有几条，列清单、记决定都在资料库里做，慢了窗口跟着卡。
// 量时间按需跑：cd app && HIMIND_DIFFERENCE_SCALE=1 swift test --filter TidySpeedTests（结果记在 .scratch/备份整理/issues/05）
@Suite(.enabled(if: ProcessInfo.processInfo.environment["HIMIND_DIFFERENCE_SCALE"] == "1", "按需跑，见文件开头"))
struct TidySpeedTests {
    @Test("10 万处：数、列、全选恢复、列要取回的、全选删除、挑要删的、改账，各多久")
    func speed() async throws {
        let mac = try await BackupDifferenceTests.mac()
        let id = try await mac.add(try BackupTests.temporary("T7"))
        let database = try mac.database
        try database.transaction {
            for item in 1...10_000 {
                let folder = "收藏/X/@作者\(item % 200)/2026-11-21 第 \(item) 条编造的推文"
                try database.execute("""
                    INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                    VALUES (?, 'x', ?, 'https://x.com/tester/status/1', 'u', 'tester', '2026-10-22T08:00:00Z', '2026-10-22T08:00:00Z', '2026-10-22T08:00:00Z', ?, 'unread', '编造')
                    """, [.integer(Int64(item)), .text("\(item)"), .text(folder)])
                for file in 1...10 {
                    try database.execute("INSERT INTO files (item_id, name, url, kind, listed, state, updated_at) VALUES (?, ?, ?, 'image', 0, 'remote', '2026-10-22T08:00:00Z')",
                                         [.integer(Int64(item)), .text("\(file).webp"), .text("https://example.com/\(item)/\(file)")])
                    try database.execute("INSERT INTO backup_differences (folder, file, url, kind, bytes, at) VALUES (?, ?, ?, 'gone', 3000, '2026-11-22T08:00:00Z')",
                                         [.text(folder), .text("图片/\(file).webp"), .text("https://example.com/\(item)/\(file)")])
                }
            }
            try database.execute("INSERT INTO backup_places (difference, destination, time) SELECT id, ?, '2026-11-22T08:00:00Z' FROM backup_differences", [.text(id)])
        }
        func clock<T>(_ what: String, within limit: TimeInterval, _ work: () async throws -> T) async rethrows -> T {
            let start = Date()
            let result = try await work()
            let took = Date().timeIntervalSince(start)
            print("规模：\(what) \(took) 秒")
            #expect(took < limit, "\(what)")
            return result
        }
        let counts = try await clock("各有几条", within: 0.5) { try await mac.library.tidyCounts() }
        #expect(counts == TidyAPI.Counts(only: 10_000))
        let list = try await clock("列 1 万条", within: 3) { try await mac.library.tidyList(.only) }
        #expect(list.count == 10_000 && list.allSatisfy { $0.images == 10 && $0.places == [id] })
        try await clock("全选恢复", within: 3) { try await mac.library.tidyDecide(list.map { ($0.kind, $0.folder, .restore) }) }
        let pending = try await clock("列要取回的", within: 3) { try await mac.library.tidyPending() }
        #expect(pending.count == 100_000)
        // 从备份删除（第 06 张）：挑要删的、记删到一半、删完改账
        try await clock("全选删除", within: 5) { try await mac.library.tidyDecide(list.map { ($0.kind, $0.folder, .delete) }) }
        mac.clock.pass(days: 8)
        #expect(try await clock("各有几条（都在等着删）", within: 0.5) { try await mac.library.tidyCounts() }.deleting == 10_000)
        #expect(try await clock("每分钟看一回到期没有", within: 3) { try await mac.library.eraseDue() } == [id])
        let work = try await clock("挑要删的", within: 10) { try await mac.library.eraseWork(id) }
        #expect(work.targets.count == 100_000 && work.whole.count == 10_000 && work.spared.isEmpty)
        let snapshots = (1...90).map { Restic.Snapshot(time: "2026-11-21T08:\(String(format: "%02d", $0 % 60)):\(String(format: "%02d", $0 / 60))Z", id: "\($0)", tags: ["himind"]) }
        let steps = await clock("算哪几份里去掉哪些", within: 3) { BackupErase.steps(work.targets, spared: work.spared, whole: work.whole, snapshots: snapshots) }
        #expect(steps.count == 1 && steps[0].paths.count == 10_000)
        try await clock("记删到一半", within: 10) { try await mac.library.eraseBegan(work.targets.map(\.id), destination: id) }
        try database.execute("UPDATE backup_destinations SET compared_at = '2099-01-01T00:00:00Z'")
        try await clock("删完改账", within: 20) { try await mac.library.erased(work.targets.map(\.id), destination: id, bytes: 1) }
        #expect(try await mac.library.tidyCounts() == TidyAPI.Counts())
    }
}
