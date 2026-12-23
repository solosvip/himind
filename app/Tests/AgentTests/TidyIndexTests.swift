import Testing
@testable import Agent

// 「整理备份」里一次可以选几千条，后台一条一条地问、一条一条地记：每一句都得照这一条的文件夹找。
// 防：每问一条都把定了的全翻一遍，一次选一万条恢复或删除要等好几分钟，这几分钟里资料库谁都用不了（2026-12-23 按需检查「备份快慢」）
@Suite struct TidyIndexTests {
    @Test("一条一条问的几句都照文件夹找，数据库自己更想走别的索引也不行") func byFolder() async throws {
        let database = try await BackupDifferenceTests.mac().database
        for sql in [TidyRecords.wholeWaiting, TidyRecords.begun("('gone', 'purged')"), TidyRecords.begun("('missing', 'damaged')"), EraseRecords.dueNow] {
            let plan = try database.rows("EXPLAIN QUERY PLAN " + sql, sql.filter { $0 == "?" }.map { _ in .text("x") }).compactMap { $0.last?.text }
            #expect(plan.first?.contains("(folder=?") == true && plan.allSatisfy { $0.hasPrefix("SEARCH") }, "\(sql)：\(plan)")
        }
    }
}
