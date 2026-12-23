import Foundation
import Testing
@testable import Agent

// 随机抽几条收藏（第 1 段第 44 张工单，恢复演练用）：不多于要的全给；多的时候抽够、不重样、每回不一样；删掉过一大段（空号）也抽得够。
@Suite struct ItemSamplerTests {
    /// 一个临时核心库，放 count 条收藏（文件夹是 收藏/抽样/<编号>）
    static func database(_ count: Int) throws -> (CoreDatabase, SQLite) {
        let path = try BackupTests.temporary("抽样").appending(path: CoreDatabase.fileName).path
        let core = try CoreDatabase(path: path)
        let raw = try SQLite(path: path)
        if count > 0 {
            try raw.execute("""
                WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < ?)
                INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                SELECT i, 'x', CAST(i AS TEXT), 'https://x.com/t/status/1', 'u', 't', '2026-10-22T08:00:00Z', '2026-11-10T01:00:00Z',
                       '2026-11-10T01:00:00Z', '收藏/抽样/' || i, 'unread', '' FROM n
                """, [.integer(Int64(count))])
        }
        return (core, raw)
    }

    static func draw(_ core: CoreDatabase, _ count: Int) throws -> [String] {
        var random = SystemRandomNumberGenerator()
        return try core.sampler.folders(count: count, using: &random)
    }

    @Test("没有收藏是空的；不多于要的条数全给")
    func few() throws {
        #expect(try Self.draw(Self.database(0).0, 40).isEmpty)
        let (core, _) = try Self.database(5)
        #expect(try Self.draw(core, 40).sorted() == (1...5).map { "收藏/抽样/\($0)" }.sorted())
    }

    @Test("多的时候：抽够、不重样、都是真有的收藏；每回不一样（防：总对那几条，别的坏了查不出）")
    func many() throws {
        let (core, raw) = try Self.database(5000)
        let first = try Self.draw(core, 40)
        #expect(first.count == 40 && Set(first).count == 40)
        #expect(first.allSatisfy { $0.hasPrefix("收藏/抽样/") })
        #expect(Set(try (0..<3).map { _ in try Self.draw(core, 40) }).count > 1)
        // 删掉一大段（只剩两头各几十条）：照样抽得够，两头都抽得到（防：落进空号的都落到空号后面那一条上）
        try raw.execute("DELETE FROM items WHERE id BETWEEN 30 AND 4970")
        let gapped = try Self.draw(core, 40)
        #expect(gapped.count == 40 && Set(gapped).count == 40, "\(gapped.count)")
        let low = gapped.filter { Int($0.split(separator: "/").last!)! < 30 }.count
        #expect(low >= 8 && low <= 32, "两头各一半上下：前头 \(low) 个")
    }

    @Test("稀疏到试不够（两条收藏隔着几亿个空号）：按顺序补齐，不卡住")
    func sparse() throws {
        let (core, raw) = try Self.database(3)
        try raw.execute("UPDATE items SET id = 900000000 WHERE id = 3")
        #expect(try Self.draw(core, 2).count == 2)
    }
}
