import Foundation

// 每个来源每 15 分钟存了几条（第 1 段第 42 张）。一百万条时，「一共几条」「这一条排第几」「时间轴每一段几条」原来都要把那么多条一条条数一遍，
// 条数翻十倍就慢十倍。核心库第 22 步加了一张小表 item_slots：哪个来源、保存时间在第几个 15 分钟（从 1970 年起，UTC，只看到秒）、几条，不算废纸篓里的。
// 收藏表上的触发器在新存、放进移出废纸篓、彻底删除、合并时同一次改它，不靠哪段代码记得改。
// 为什么是 15 分钟：世界上各地的时区都是 15 分钟的整数倍，时间轴按本地的天、月分段，分界总落在格子的边上，整格的直接从小表加；
// 落不到边上的（接口给的随便哪一刻），不整的那一截照收藏一条条数（最多 15 分钟里存的那几条）。
// 只管「一个来源（或全部）里不在废纸篓的」：只要未读、标星、一个分类、一个作者、废纸篓里的、搜索，照旧一条条数（ItemPages.Scope.tallied）。
final class ItemSlots {
    /// 一格多少毫秒
    static let size: Int64 = 900_000

    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 一串保存时间（CoreDatabase.timestamp 写的）在第几格：和触发器一样让 SQLite 算（strftime('%s') 只看到秒，毫秒跨不过格子的边）
    func slot(of timestamp: String) throws -> Int64 {
        guard let slot = try database.rows("SELECT CAST(strftime('%s', ?) AS INTEGER) / 900", [.text(timestamp)])[0][0].integer else {
            throw SQLite.Failure(description: "读不懂的保存时间：\(timestamp)")
        }
        return slot
    }

    /// source（nil 是全部来源）里不在废纸篓的、保存时间在 [from, to)（毫秒，nil 是不限）的几条
    func count(source: String?, from: Int64? = nil, to: Int64? = nil) throws -> Int {
        let piece = Self.split(from: from, to: to)
        var total = 0
        if let whole = piece.whole {
            var conditions: [String] = [], values: [SQLite.Value] = []
            if let low = whole.low { conditions.append("slot >= ?"); values.append(.integer(low)) }
            if let high = whole.high { conditions.append("slot < ?"); values.append(.integer(high)) }
            if let source { conditions.append("source = ?"); values.append(.text(source)) }
            let filter = conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND ")
            total += Int(try database.rows("SELECT COALESCE(SUM(count), 0) FROM item_slots \(filter)", values)[0][0].integer ?? 0)
        }
        for end in piece.ends { total += try direct(source, from: end.from, to: end.to) }
        return total
    }

    /// edges（毫秒，从早到晚）夹出来的每一段各几条：整格的一条查询加完（每段在小表里取那几格），不整的两头另外一条条数
    func counts(source: String?, edges: [Int64]) throws -> [Int] {
        guard edges.count >= 2 else { return [] }
        let pieces = (0..<edges.count - 1).map { Self.split(from: edges[$0], to: edges[$0 + 1]) }
        let rows = pieces.map { _ in "(?, ?, ?)" }.joined(separator: ", ")
        var values: [SQLite.Value] = []
        for (index, piece) in pieces.enumerated() {
            // 没有整格的段给一个空范围（0 到 0）：照样占一行，顺序对得上
            values += [.integer(Int64(index)), .integer(piece.whole?.low ?? 0), .integer(piece.whole?.high ?? 0)]
        }
        let sql = """
            WITH segments(i, low, high) AS (VALUES \(rows))
            SELECT (SELECT COALESCE(SUM(count), 0) FROM item_slots WHERE slot >= low AND slot < high\(source == nil ? "" : " AND source = ?")) FROM segments ORDER BY i
            """
        var counts = try database.rows(sql, values + (source.map { [.text($0)] } ?? [])).map { Int($0[0].integer ?? 0) }
        for (index, piece) in pieces.enumerated() {
            for end in piece.ends { counts[index] += try direct(source, from: end.from, to: end.to) }
        }
        return counts
    }

    /// [from, to) 拆成中间的整格（格子的编号，[low, high)；没有整格是 nil）和两头不整的那一截（毫秒）
    static func split(from: Int64?, to: Int64?) -> (whole: (low: Int64?, high: Int64?)?, ends: [(from: Int64, to: Int64)]) {
        let low = from.map { ceiling($0, size) }, high = to.map { floor($0, size) }
        if let from, let to, let low, let high, low >= high { return (nil, from < to ? [(from, to)] : []) }
        var ends: [(from: Int64, to: Int64)] = []
        if let from, let low, from < low * size { ends.append((from, low * size)) }
        if let to, let high, high * size < to { ends.append((high * size, to)) }
        return ((low, high), ends)
    }

    /// 不整的那一截：照收藏一条条数（走来源＋保存时间、只收不在废纸篓的索引，最多一格里的那几条）
    private func direct(_ source: String?, from: Int64, to: Int64) throws -> Int {
        let sql = "SELECT COUNT(*) FROM items WHERE \(source == nil ? "" : "source = ? AND ")trashed_at IS NULL AND saved_at >= ? AND saved_at < ?"
        let values = (source.map { [SQLite.Value.text($0)] } ?? []) + [.text(CoreDatabase.timestamp(milliseconds: from)), .text(CoreDatabase.timestamp(milliseconds: to))]
        return Int(try database.rows(sql, values)[0][0].integer ?? 0)
    }

    private static func floor(_ value: Int64, _ step: Int64) -> Int64 {
        let (quotient, rest) = value.quotientAndRemainder(dividingBy: step)
        return rest < 0 ? quotient - 1 : quotient
    }

    private static func ceiling(_ value: Int64, _ step: Int64) -> Int64 {
        let (quotient, rest) = value.quotientAndRemainder(dividingBy: step)
        return rest > 0 ? quotient + 1 : quotient
    }
}
