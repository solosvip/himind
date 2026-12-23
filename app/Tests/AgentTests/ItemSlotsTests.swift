import Foundation
import Shared
import Testing
@testable import Agent

// 每 15 分钟的小表（ItemSlots，第 1 段第 42 张）：列表的一共几条、排第几、时间轴每段几条改从它加，它得和一条条数的永远一样。
// 编几百条收藏（两个来源、三天里随便哪一刻，有的正好在格子的边上），新存、放进废纸篓、放回、彻底删除、改保存时间以后，
// 拿 Swift 里记着的清单一条条数出来的对答案（不借被测的 SQL）。
@Suite struct ItemSlotsTests {
    /// 编的一条：编号、来源、保存时间（毫秒）、在不在废纸篓
    struct Made {
        var id: Int64
        var source: String
        var saved: Int64
        var trashed: Bool
    }

    /// 编数用的：每回跑都一样（不靠系统的随机数），没过时好复现
    struct Dice {
        var state: UInt64
        mutating func next(_ bound: Int64) -> Int64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int64((state >> 33) % UInt64(bound))
        }
    }

    static let base: Int64 = 1_740_787_200_000  // 2025-03-01 00:00 UTC

    @Test("新存、放进废纸篓、放回、彻底删除、改保存时间以后：小表和一条条数的一样；一共几条、排第几、时间轴每段几条（分界在格子边上、不在边上都有）都对")
    func matches() throws {
        let root = TestTemp.root.appending(path: "himind-slots-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appending(path: CoreDatabase.fileName).path
        let core = try CoreDatabase(path: path)
        let database = try SQLite(path: path)
        var dice = Dice(state: 42)
        var made: [Int64: Made] = [:]

        // 新存：一些正好在格子的边上、一些同一刻存了几条
        for id in Int64(1)...600 {
            let saved = id % 7 == 0 ? Self.base + dice.next(288) * ItemSlots.size : id % 11 == 0 ? Self.base + 3_600_000 : Self.base + dice.next(3 * 86_400_000)
            let one = Made(id: id, source: id % 3 == 0 ? "web" : "x", saved: saved, trashed: id % 10 == 0)
            try insert(one, database)
            made[id] = one
        }
        try check(made, core, database, &dice, "新存以后")

        for id in made.keys.sorted() where id % 4 == 1 {
            try database.execute("UPDATE items SET trashed_at = ? WHERE id = ?", [.text(CoreDatabase.timestamp(milliseconds: Self.base)), .integer(id)])
            made[id]?.trashed = true
        }
        try check(made, core, database, &dice, "放进废纸篓以后")

        for id in made.keys.sorted() where id % 8 == 1 || id % 20 == 0 {
            try database.execute("UPDATE items SET trashed_at = NULL WHERE id = ?", [.integer(id)])
            made[id]?.trashed = false
        }
        // 不在废纸篓里的再「放回」一次：什么都不变
        try database.execute("UPDATE items SET trashed_at = NULL WHERE id = 2")
        try check(made, core, database, &dice, "放回以后")

        for id in made.keys.sorted() where id % 9 == 0 {
            try database.execute("DELETE FROM items WHERE id = ?", [.integer(id)])
            made[id] = nil
        }
        try check(made, core, database, &dice, "彻底删除以后（在不在废纸篓里的都有）")

        for id in made.keys.sorted() where id % 13 == 0 {
            let saved = Self.base + dice.next(3 * 86_400_000)
            try database.execute("UPDATE items SET saved_at = ? WHERE id = ?", [.text(CoreDatabase.timestamp(milliseconds: saved)), .integer(id)])
            made[id]?.saved = saved
        }
        try check(made, core, database, &dice, "改了保存时间以后")
    }

    @Test("一段拆成整格和两头：整格从小表加，两头不整的那一截照收藏数；一段在一格里面、空的段也对")
    func split() {
        let size = ItemSlots.size
        /// 整格是哪几格（没有是 []，不限的一头写 nil）、两头不整的那几截
        func pieces(_ from: Int64?, _ to: Int64?) -> (whole: [Int64?], ends: [[Int64]]) {
            let piece = ItemSlots.split(from: from, to: to)
            return (piece.whole.map { [$0.low, $0.high] } ?? [], piece.ends.map { [$0.from, $0.to] })
        }
        let even = pieces(2 * size, 5 * size)
        #expect(even.whole == [2, 5] && even.ends.isEmpty)
        let uneven = pieces(2 * size + 1, 5 * size - 1)
        #expect(uneven.whole == [3, 4] && uneven.ends == [[2 * size + 1, 3 * size], [4 * size, 5 * size - 1]])
        let inside = pieces(2 * size + 1, 3 * size - 1)
        #expect(inside.whole.isEmpty && inside.ends == [[2 * size + 1, 3 * size - 1]])
        let empty = pieces(5, 5)
        #expect(empty.whole.isEmpty && empty.ends.isEmpty)
        let open = pieces(nil, nil)
        #expect(open.whole == [nil, nil] && open.ends.isEmpty)
        let later = pieces(3 * size, nil)
        #expect(later.whole == [3, nil] && later.ends.isEmpty)
    }

    private func insert(_ one: Made, _ database: SQLite) throws {
        let at = CoreDatabase.timestamp(milliseconds: one.saved)
        try database.execute("""
            INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead, needs_completion, trashed_at)
            VALUES (?, ?, ?, 'https://example.invalid', 'author', 'handle', ?, ?, ?, ?, '编的', 0, ?)
            """, [.integer(one.id), .text(one.source), .text("made-\(one.id)"), .text(at), .text(at), .text(at), .text("收藏/编的/\(one.id)"),
                  one.trashed ? .text(at) : .null])
    }

    private func check(_ made: [Int64: Made], _ core: CoreDatabase, _ database: SQLite, _ dice: inout Dice, _ when: String) throws {
        let alive = made.values.filter { !$0.trashed }.sorted { $0.id < $1.id }
        // 小表本身：每格几条和照收藏分组数的一样（数到 0 的格子留着不算）
        let table = try database.rows("SELECT slot, source, count FROM item_slots WHERE count != 0 ORDER BY slot, source")
        let expected = Dictionary(grouping: alive) { "\($0.saved / ItemSlots.size)|\($0.source)" }.mapValues(\.count)
        #expect(table.count == expected.count && table.allSatisfy { expected["\($0[0].integer!)|\($0[1].text!)"] == Int($0[2].integer!) }, "\(when)：小表和一条条数的不一样")

        // 时间轴的分界：照上海的零点（落在格子边上），掺几个不在边上的
        var edges = (0...4).map { Self.base - 8 * 3_600_000 + Int64($0) * 86_400_000 }
        for _ in 0..<6 { edges.append(Self.base + dice.next(3 * 86_400_000)) }
        edges.sort()
        for source in [nil, "x", "web"] {
            let scope = ItemPages.Scope(source: source)
            let mine = alive.filter { source == nil || $0.source == source }
            let counts = try core.pages.counts(scope, edges: edges)
            #expect(counts.total == mine.count, "\(when)：\(source ?? "全部") 一共几条")
            let segments = (0..<edges.count - 1).map { index in mine.filter { $0.saved >= edges[index] && $0.saved < edges[index + 1] }.count }
            #expect(counts.counts == segments, "\(when)：\(source ?? "全部") 时间轴每段几条，分界 \(edges)")
            #expect(try core.pages.page(scope, at: .newest, limit: 3)?.total == mine.count)
            for one in mine.shuffled(using: &dice).prefix(15) {
                let rank = mine.filter { $0.saved > one.saved || ($0.saved == one.saved && $0.id > one.id) }.count
                #expect(try core.pages.page(scope, at: .around(one.id), limit: 1)?.start == rank, "\(when)：\(source ?? "全部") 第 \(one.id) 条排第几")
            }
        }
    }
}

extension ItemSlotsTests.Dice: RandomNumberGenerator {
    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state
    }
}
