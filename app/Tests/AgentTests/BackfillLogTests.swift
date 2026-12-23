import Foundation
import Testing
@testable import Agent

// 开后台补列表信息、要搜的字时读不到收藏文件夹里的原始数据（一批文件夹丢了、还没恢复完、外置盘没接上……，待定第 84 张）：
// 读得到的照补；读不到的只逐条记前几条，最后一行说还有几条，不每条一行（CI 的十万条假收藏一回打过 9.5 万行、73 MB）。
@Suite struct BackfillLogTests {
    /// 收起来的日志行
    final class Lines: @unchecked Sendable {
        var all: [String] = []
    }

    @Test("读不到的只逐条记前 5 条、最后一行说还有几条；读得到的照补；读不到的下次开后台照样再试")
    func capsRepeatedFailures() async throws {
        let agent = try await TestAgent.start()
        defer { try? FileManager.default.removeItem(at: agent.library) }
        do {
            defer { agent.stop(keepLibrary: true) }
            for n in 1...9 { _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "\(n)00", [FakeTweets.tweet("\(n)00")])) }
        }
        try agent.sql("DELETE FROM item_previews")
        try agent.sql("DELETE FROM item_search")
        // 前 8 条的原始数据没了，最后一条还在
        let folders = try agent.rows("SELECT folder FROM items ORDER BY id").compactMap { $0[0].text }
        #expect(folders.count == 9)
        for folder in folders.dropLast() {
            try FileManager.default.removeItem(at: agent.library.appending(path: folder).appending(path: Library.rawDataFile))
        }

        let database = try CoreDatabase(path: agent.library.appending(path: Library.Area.database.rawValue).appending(path: CoreDatabase.fileName).path)
        let previews = Lines(), search = Lines()
        try Library.backfillPreviews(database, root: agent.library, timeZone: .current, sources: Source.all) { previews.all.append($0) }
        try Library.backfillSearch(database, root: agent.library, timeZone: .current, sources: Source.all) { search.all.append($0) }

        #expect(previews.all.count == 6 && search.all.count == 6, "防：读不到几万条时每条一行，开一次后台日志涨几十 MB")
        #expect(previews.all.prefix(5).allSatisfy { $0.hasPrefix("第 ") && $0.contains("列表信息没补成") })
        #expect(previews.all.last == "还有 3 条收藏的列表信息也没补成，没逐条记，下次开后台再试")
        #expect(search.all.prefix(5).allSatisfy { $0.hasPrefix("第 ") && $0.contains("要搜的字没补成") })
        #expect(search.all.last == "还有 3 条收藏要搜的字也没补成，没逐条记，下次开后台再试")
        #expect(try agent.rows("SELECT item_id FROM item_previews") == [[.integer(9)]], "防：前面读不到就不补后面读得到的")
        #expect(try agent.rows("SELECT item_id FROM item_search") == [[.integer(9)]])
        #expect(try database.search.missing().count == 8 && database.previews.missing().count == 8, "防：读不到的记成补过了，以后再也不补")
    }

    @Test("开后台重算列表信息，几十条没成的：只逐条记前 5 条、最后一行说还有几条；读得到的照补；没成的下次开后台照样再试")
    func capsRedoFailures() async throws {
        let agent = try await TestAgent.start()
        defer { try? FileManager.default.removeItem(at: agent.library) }
        do {
            defer { agent.stop(keepLibrary: true) }
            for n in 1...30 { _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "\(n)00", [FakeTweets.tweet("\(n)00")])) }
            _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "9900", [FakeTweets.tweet("9900", media: .photos(7))]))
        }
        // 都装成以前只记了 4 张图的；前 30 条的原始数据没了，最后一条还在
        try agent.sql("DELETE FROM preview_media")
        try agent.sql("""
            INSERT INTO preview_media (item_id, position, name, kind, width, height)
            SELECT item_id, n, (n + 1) || '.webp', 'photo', 100, 100
            FROM item_previews, (SELECT 0 AS n UNION SELECT 1 UNION SELECT 2 UNION SELECT 3)
            """)
        try agent.sql("DELETE FROM settings WHERE key = '\(Library.fourPicturesKey)'")
        let folders = try agent.rows("SELECT folder FROM items ORDER BY id").compactMap { $0[0].text }
        #expect(folders.count == 31)
        for folder in folders.dropLast() {
            try FileManager.default.removeItem(at: agent.library.appending(path: folder).appending(path: Library.rawDataFile))
        }

        let database = try CoreDatabase(path: agent.library.appending(path: Library.Area.database.rawValue).appending(path: CoreDatabase.fileName).path)
        let lines = Lines()
        try Library.redoFourPictures(database, root: agent.library, timeZone: .current, sources: Source.all) { lines.all.append($0) }

        #expect(lines.all.count == 6, "防：每条一行，十万条的检查开一次后台就写九万多行、76 MB（2026-12-23 #669）")
        #expect(lines.all.prefix(5).allSatisfy { $0.hasPrefix("第 ") && $0.contains("第 4 张以后的图没补上") })
        #expect(lines.all.last == "还有 25 条收藏列表里第 4 张以后的图也没补上，没逐条记，下次开后台再试")
        #expect(try agent.rows("SELECT COUNT(*) FROM preview_media WHERE item_id = 31") == [[.integer(7)]], "防：前面读不到就不补后面读得到的")
        #expect(try database.setting(Library.fourPicturesKey) == nil, "防：没补上的记成补过了，以后再也不补")
    }

    @Test("没超过 5 条的照常一条一行，不多打总数那一行")
    func fewFailuresUnchanged() {
        let lines = Lines()
        var batch = AgentLogBatch(summary: { "还有 \($0) 条" }) { lines.all.append($0) }
        for n in 1...AgentLogBatch.shown { batch.write("第 \(n) 条") }
        batch.finish()
        #expect(lines.all == (1...AgentLogBatch.shown).map { "第 \($0) 条" })
    }
}
