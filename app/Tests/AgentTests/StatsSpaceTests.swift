import Foundation
import Shared
import Testing
@testable import Agent

// 设置「统计」的「占用空间」（统计页第 04 张）：分段条用「已用空间」那一回数的，语义搜索索引从数据库里单独数出来；
// 盘还剩多少每回要时现读；「重新计算」不管上回多久前数的都重数。
@Suite struct StatsSpaceTests {
    @Test("语义搜索索引单独数，算在数据库里面；没建过是 0（防：分段条里的索引和数据库重复算、两段加起来比资料库还大）")
    func semanticIndex() async throws {
        let root = try StatsTests.root()
        let library = try Library(root: root)
        let index = root.appending(path: Library.Area.database.rawValue).appending(path: SemanticIndex.folderName)
        let before = library.storage()
        let empty = (try? FileManager.default.contentsOfDirectory(atPath: index.path))?.isEmpty ?? true
        if empty { #expect(before.semanticIndex == 0, "\(before)") }
        try FileManager.default.createDirectory(at: index, withIntermediateDirectories: true)
        try Data(count: 300_000).write(to: index.appending(path: "向量.bin"))

        let storage = library.storage()
        let routes = SettingsRoutesTests()
        let database = try #require(storage.parts.first { $0.name == "database" }?.bytes)
        #expect(storage.semanticIndex == (try routes.du(index)))
        #expect(database == (try routes.du(root.appending(path: Library.Area.database.rawValue))))
        #expect((storage.semanticIndex ?? 0) >= 300_000 && (storage.semanticIndex ?? 0) < database, "\(storage)")
    }

    @Test("记着的连语义索引一起记，后台重开还在；升级前记的没有，读出来是 nil、别的照旧（防：读不懂旧的、连已用空间也没了）")
    func saved() async throws {
        let root = try StatsTests.root()
        let open = { try Library(root: root, now: { StatsTests.at("2026-12-02 10:00:00") }, timeZone: StatsTests.zone) }
        let parts = [SettingsAPI.Storage.Part(name: "database", bytes: 9000)]
        let at = StatsTests.at("2026-12-02 09:00:00")
        try await open().saveStorage(SettingsAPI.Storage(parts: parts, semanticIndex: 4000, measuredAt: at))
        #expect(await (try open()).savedStorage()?.semanticIndex == 4000)

        // 升级前记的：同一条记录去掉 semanticIndex
        let database = try StatsMediaTests.database(root), key = SQLite.Value.text("storage_measured")
        let text = try #require(try database.rows("SELECT value FROM settings WHERE key = ?", [key]).first?[0].text)
        var fields = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        #expect(fields["semanticIndex"] != nil, "\(fields)")
        fields["semanticIndex"] = nil
        let older = String(decoding: try JSONSerialization.data(withJSONObject: fields), as: UTF8.self)
        try database.execute("UPDATE settings SET value = ? WHERE key = ?", [.text(older), key])
        let old = await (try open()).savedStorage()
        #expect(old?.semanticIndex == nil && old?.parts == parts && old?.measuredAt == at)
    }

    @Test("盘还剩多少：每回要都带上，和资料库所在那块盘的「可用」一样；「重新计算」刚数过也重数（防：点了重新计算还是 30 秒前那一回）")
    func recount() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let first = try await agent.get(SettingsAPI.storage)
        let database = { (reply: TestAgent.Reply) in (reply.body["parts"].array ?? []).first { $0["name"].string == "database" }?["bytes"].int }
        #expect(first.body["measuring"] == .bool(false) && first.body["semantic_index"].int != nil, "\(first.body)")
        // 「可用」里算上系统能腾出来的，只有 Mac 分得出；Linux 上就是空着的
        let values = try agent.library.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        let disk = values.volumeAvailableCapacityForImportantUsage ?? values.volumeAvailableCapacity.map(Int64.init)
        let free = try #require(first.body["free"].int)
        // 量的时候别的程序也在写盘：差几百 MB 以内算一样
        #expect(free > 0 && abs(Int64(free) - (disk ?? 0)) < 500_000_000, "\(free) \(String(describing: disk))")

        try Data(count: 2_000_000).write(to: agent.library.appending(path: "数据库/新放的.bin"))
        let soon = try await agent.get(SettingsAPI.storage)
        #expect(database(soon) == database(first), "30 秒内再要不重数")
        let again = try await agent.send("POST", SettingsAPI.storage, origin: nil)
        #expect(again.status == 200 && again.body["measuring"] == .bool(false), "\(again.body)")
        #expect((database(again) ?? 0) >= (database(first) ?? 0) + 2_000_000, "重新计算以后是刚数的：\(again.body)")
        #expect(again.body["free"].int != nil)
    }
}
