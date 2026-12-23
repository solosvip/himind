import Foundation

// 随机抽几条收藏的文件夹（第 1 段第 44 张工单）：恢复演练只对抽到的这几条，不读整份备份的文件清单。
// 收藏不多于要的条数时全给；多的时候每回在编号范围里随机取一个数，这个编号上正好有收藏才算（每条被抽到的机会一样）——
// 按编号直接找，一回只读一行（几微秒），资料库再大也只碰这几行。删掉过一大段的（空号多）多试几回；试到上限还不够，按编号顺序补齐。
// 不用「编号不小于它的第一条」：删掉一大段以后，落进空号的都会落到空号后面那同一条上，抽不够、老对那几条。
final class ItemSampler {
    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 每要一条最多试几回（空号占九成九时平均要试一百回）
    static let tries = 200

    /// 最多 count 个不重样的收藏文件夹（相对资料库）；没有收藏是空的
    func folders(count: Int, using random: inout some RandomNumberGenerator) throws -> [String] {
        // 最小、最大编号各一句子查询：写在一句 SELECT min(id), max(id) 里 SQLite 会扫整个表（一百万条时几十毫秒）
        guard count > 0, let bounds = try database.rows("SELECT (SELECT min(id) FROM items), (SELECT max(id) FROM items)").first,
              let low = bounds[0].integer, let high = bounds[1].integer
        else { return [] }
        if high - low < Int64(count) {
            return try database.rows("SELECT folder FROM items WHERE folder != '' ORDER BY id LIMIT ?", [.integer(Int64(count))])
                .compactMap { $0[0].text }
        }
        var found: [String] = []
        var seen = Set<String>()
        for _ in 0..<(count * Self.tries) where found.count < count {
            let id = Int64.random(in: low...high, using: &random)
            guard let folder = try database.rows("SELECT folder FROM items WHERE id = ? AND folder != ''", [.integer(id)]).first?[0].text,
                  seen.insert(folder).inserted
            else { continue }
            found.append(folder)
        }
        if found.count < count {
            for row in try database.rows("SELECT folder FROM items WHERE folder != '' ORDER BY id LIMIT ?", [.integer(Int64(count * 2))]) {
                guard found.count < count, let folder = row[0].text, seen.insert(folder).inserted else { continue }
                found.append(folder)
            }
        }
        return found
    }
}
