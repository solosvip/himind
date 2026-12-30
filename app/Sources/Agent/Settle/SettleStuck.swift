import Foundation

// 没归进知识树的条目、没写成正文的主题、没读成的收藏（核心库 kb_stuck，知识库第 05、15 张）：先放着，不拦着别的，到时候自己再来一回。
// 记着没成时它是什么样（那一行的 updated_at）：后来又变过的等于没记，照新的样子重新来。
struct SettleStuck {
    struct Row: Equatable, Sendable {
        /// 条目 e…、主题 n…、等着改整句的说法 s…、收藏 i…（item 加它在资料库里的编号）
        var what: String
        /// 没成时那一行是什么时候改的
        var seen: String
        /// 连着几回没成；0 是用户自己停的
        var tries: Int
        /// 什么时候自己再来；没有的等用户点重试
        var againAt: Date?
        var why: String
    }

    static let item = "i"

    private let database: SQLite

    init(_ database: SQLite) { self.database = database }

    /// 一行（条目、主题；row 是它在那句 SQL 里的叫法）眼下先放着。带一个参数：现在几点
    static func held(_ row: String) -> String { held("\(row).id", "\(row).updated_at", "?") }

    /// what 是它在这里叫什么，seen 是它什么时候改的
    static func held(_ what: String, _ seen: String, _ now: String) -> String {
        "EXISTS (SELECT 1 FROM kb_stuck h WHERE h.what = \(what) AND h.seen = \(seen) AND (h.again_at IS NULL OR h.again_at > \(now)))"
    }

    func row(_ what: String) throws -> Row? {
        try database.rows("SELECT seen, tries, again_at, why FROM kb_stuck WHERE what = ?", [.text(what)]).first.map { row in
            Row(what: what, seen: row[0].text ?? "", tries: Int(row[1].integer ?? 0), againAt: row[2].text.flatMap(CoreDatabase.date(from:)),
                why: row[3].text ?? "")
        }
    }

    /// 主题那一页上写的：上回正文没写成，为什么。后来又变过的不算
    func trouble(_ topic: String, _ seen: String) throws -> String? {
        guard let row = try row(topic), row.seen == seen else { return nil }
        return row.againAt == nil ? row.why : row.why + "，稍后自动重试"
    }

    func put(_ row: Row, at: Date) throws {
        try database.execute("INSERT OR REPLACE INTO kb_stuck (what, seen, tries, again_at, why, at) VALUES (?, ?, ?, ?, ?, ?)",
                             [.text(row.what), .text(row.seen), .integer(Int64(row.tries)),
                              row.againAt.map { .text(CoreDatabase.timestamp($0)) } ?? .null, .text(row.why), .text(CoreDatabase.timestamp(at))])
    }

    func clear(_ what: String) throws { try database.execute("DELETE FROM kb_stuck WHERE what = ?", [.text(what)]) }

    /// 换了模型：没成的都重新来；用户自己停的照旧停着
    func forgetTried() throws { try database.execute("DELETE FROM kb_stuck WHERE tries > 0") }

    /// 最早的什么时候又该来一回
    func nextAt(after now: Date) throws -> Date? {
        try database.rows("SELECT MIN(again_at) FROM kb_stuck WHERE again_at > ?", [.text(CoreDatabase.timestamp(now))]).first?[0].text
            .flatMap(CoreDatabase.date(from:))
    }

    /// 后来又变过、已经不在了的几行，留着没用
    func tidy() throws {
        try database.execute("""
            DELETE FROM kb_stuck WHERE NOT EXISTS (SELECT 1 FROM kb_entries WHERE id = what AND updated_at = seen)
              AND NOT EXISTS (SELECT 1 FROM kb_nodes WHERE id = what AND updated_at = seen)
              AND NOT EXISTS (SELECT 1 FROM kb_claims WHERE id = what AND updated_at = seen)
              AND NOT (what LIKE '\(Self.item)%' AND EXISTS (SELECT 1 FROM items WHERE id = CAST(substr(what, 2) AS INTEGER) AND updated_at = seen))
            """)
    }
}
