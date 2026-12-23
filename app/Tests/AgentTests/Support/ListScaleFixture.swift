import Foundation
@testable import Agent

/// 十万条编造的 X 收藏（HIMIND_SCALE_COUNT 可改条数：工具/跑检查.sh 百万条 用一百万）；不建收藏文件夹，列表必须只从核心库取资料。
/// 五年里每天条数不均匀，同一刻也会有多条；Swift 里的清单是 HTTP 回话的独立核对依据。
struct ListScaleFixture {
    struct Row {
        let id: Int64
        let seconds: Int64
    }

    static let count = ScaleCount.from(environment: 100_000)
    static let beginning: Int64 = 1_609_430_400  // 上海 2021-01-01 零点
    static let indexName = "items_by_source_saved"
    static let indexSQL = "CREATE INDEX items_by_source_saved ON items(source, saved_at) WHERE trashed_at IS NULL"
    static let lead = String(repeating: "只用于规模检查的编造收藏，不包含私人内容。", count: 5)

    let rows: [Row]

    init() {
        rows = (1...Self.count).map { number in
            let n = Int64(number)
            let day = (n * 37 + (n % 97) * (n % 97) * 11) % 1826
            return Row(id: n, seconds: Self.beginning + day * 86_400 + (n % 12) * 600)
        }.sorted { $0.seconds == $1.seconds ? $0.id > $1.id : $0.seconds > $1.seconds }
    }

    func seed(_ database: SQLite) throws {
        try database.transaction {
            try database.execute("""
                WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < ?),
                dated AS (SELECT i, strftime('%Y-%m-%dT%H:%M:%fZ',
                    ? + ((i * 37 + (i % 97) * (i % 97) * 11) % 1826) * 86400 + (i % 12) * 600, 'unixepoch') AS saved FROM n)
                INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead, needs_completion)
                SELECT i, 'x', 'scale-' || i, 'https://x.com/scale/status/' || i, 'scale-' || (i % 1000), 'scale' || (i % 1000),
                       saved, saved, saved, '收藏/X/规模检查/' || i, ?, i % 19 = 0 FROM dated
                """, [.integer(Int64(Self.count)), .integer(Self.beginning), .text(Self.lead)])
            try database.execute("""
                INSERT INTO item_previews (item_id, author_name, replies, reposts, likes, views)
                SELECT id, '规模作者' || (id % 1000), id % 97, id % 43, id % 1701, id * 101 FROM items
                """)
            try database.execute("""
                WITH positions(p) AS (VALUES (0), (1), (2), (3))
                INSERT INTO preview_media (item_id, position, name, kind, width, height)
                SELECT id, p, (p + 1) || '.webp', 'image', 640 + p * 100, 480 + p * 50 FROM items CROSS JOIN positions
                """)
            try database.execute("""
                INSERT INTO files (item_id, name, url, kind, listed, thumbnail, state, updated_at, thumbnail_version)
                SELECT item_id, name, 'https://example.invalid/scale.webp', 'image', 1, 1, 'done', '2026-01-01T00:00:00.000Z', 'scale-thumb-v1'
                FROM preview_media
                """)
            // 要搜的字也写好（空的就行，这里只测列表）：不写的话后台一开库就挨条去补，十万条都读不到收藏文件夹，
            // 每条各打一行报错，一次 CI 的日志从约 1 MB 涨到 76 MB、全部上传（2026-12-02 查流量时查出来的），这条检查也慢十几秒
            try database.execute("INSERT INTO item_search (item_id, body, version) SELECT id, '', ? FROM items", [.integer(ItemSearch.version)])
            try database.execute("""
                INSERT INTO avatars (source, author_id, url, state, updated_at, version)
                SELECT DISTINCT source, author_id, 'https://example.invalid/avatar.webp', 'done', '2026-01-01T00:00:00.000Z', 'scale-avatar-v1' FROM items
                """)
        }
    }

    /// 上海日历；日统计取最后一年，月统计取整个五年，边界数量不超过接口上限。
    static func edges(component: Calendar.Component) -> [Int64] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let year = component == .day ? 2025 : 2021
        var date = calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        var values: [Int64] = []
        while date <= end {
            values.append(Int64(date.timeIntervalSince1970) * 1000)
            date = calendar.date(byAdding: component, value: 1, to: date)!
        }
        return values
    }

    func counts(edges: [Int64]) -> [Int] {
        // 用造数据时的整数秒核对，不借用被测 SQL 或接口的回话计算预期值。
        var counts = Array(repeating: 0, count: edges.count - 1)
        var index = 0
        for row in rows.reversed() {
            let moment = row.seconds * 1000
            if moment < edges[0] { continue }
            while index < counts.count && moment >= edges[index + 1] { index += 1 }
            if index == counts.count { break }
            counts[index] += 1
        }
        return counts
    }

    static func plans(_ database: SQLite) throws -> [[String]] {
        let queries = [
            "SELECT id FROM items WHERE source = ? AND trashed_at IS NULL ORDER BY saved_at DESC, id DESC LIMIT 3000",
            "SELECT COUNT(*) FROM items WHERE saved_at >= '2025-01-01' AND saved_at < '2025-02-01' AND source = ? AND trashed_at IS NULL",
        ]
        return try queries.map { query in
            try database.rows("EXPLAIN QUERY PLAN " + query, [.text("x")]).compactMap { $0.last?.text }
        }
    }
}

/// 规模检查编多少条：平时用各自的默认值，HIMIND_SCALE_COUNT 写了就用它（只许比默认多）
enum ScaleCount {
    static func from(environment usual: Int) -> Int {
        guard let text = ProcessInfo.processInfo.environment["HIMIND_SCALE_COUNT"], let count = Int(text) else { return usual }
        return max(count, usual)
    }
}
