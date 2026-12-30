import Foundation

// 照一句话拆开的几截找收藏（搜索第 10 张，怎么拆见 AskedWords）：
// 1. 用单字索引（search_uni，见 ItemSearch）逐截问哪几条收藏里有，少见的先问。哪儿都有的几截帮不上排先后、收藏多了又慢，
//    问到一共 most 条就不往下问。
// 2. 每条收藏把对上的几截的分量加起来，取最重的 candidates 条，再看这几条里对得上最多的那一小截有多重，两样加起来排。
//    只看整条的，几万字的长文什么都沾一点，总排在前面。
extension ItemPages {
    /// 几截一共最多问出多少条
    static let most = 40_000
    /// 细看几条
    static let candidates = 60

    /// 找到的一条
    struct Asked: Sendable, Equatable {
        var item: Int64
        /// 整条里对上了多少：那句话全部几截的分量里占几成
        var share: Double
        /// 对得上最多的那一小截占几成、对上几截
        var near: Double
        var words: Int

        /// 两样加起来：排先后、够不够像（Likeness）都照它
        var score: Double { share + near }
    }

    /// 最对得上的在前，最多 candidates 条；scope 里的词不看，别的（来源、分类、作者、收藏时间……）照管
    func asked(_ asked: AskedWords, in scope: Scope) throws -> [Asked] {
        let total = Double(try database.rows("SELECT COUNT(*) FROM items")[0][0].integer ?? 0)
        let rare = try asked.words.map { (word: $0, most: try mostItems(with: $0)) }.sorted { $0.most < $1.most }
        var weights: [String: Double] = [:], score: [Int64: Double] = [:], left = Self.most
        for (word, most) in rare {
            // 头一截再常见也问，不然满篇常见词的一句话什么都找不到
            guard most <= left || score.isEmpty else {
                weights[word] = Self.weight(most, of: total)
                continue
            }
            let found = try database.rows("SELECT rowid FROM search_uni WHERE search_uni MATCH ? LIMIT ?", [.text(Self.term(word)), .integer(Int64(Self.most))])
            let weight = Self.weight(found.count, of: total)
            weights[word] = weight
            left -= found.count
            for row in found { if let id = row[0].integer { score[id, default: 0] += weight } }
        }
        let whole = weights.values.reduce(0, +)
        guard whole > 0, !score.isEmpty else { return [] }
        let order = score.sorted { ($0.value, $0.key) > ($1.value, $1.key) }.map(\.key)
        let inside = try first(Self.candidates, of: order, in: scope)
        let bodies = try search.bodies(inside)
        return inside.compactMap { id in
            guard let body = bodies[id], let score = score[id] else { return nil }
            let spot = AskedWords.spot(in: Array(ItemSearch.asciiLower(body).utf8), weights)
            return Asked(item: id, share: score / whole, near: spot.weight / whole, words: spot.words)
        }.sorted { ($0.score, $0.item) > ($1.score, $1.item) }
    }

    /// 一截去问单字索引怎么写：汉字拆成一个个挨着的字；英文三个字母起也认开头（agent 找得到 agents）
    private static func term(_ word: String) -> String {
        ItemSearch.phrase(ItemSearch.spaced(word).trimmingCharacters(in: .whitespaces)) + (opens(word) ? "*" : "")
    }

    private static func opens(_ word: String) -> Bool {
        word.unicodeScalars.count >= 3 && !word.unicodeScalars.contains(where: ItemSearch.isHan)
    }

    /// 越少见越重
    private static func weight(_ items: Int, of total: Double) -> Double {
        let items = min(Double(items), total)
        return log(1 + (total - items + 0.5) / (items + 0.5))
    }

    /// 这一截最多出现在几条收藏里：它的几个字里最少见的那个有几条
    private func mostItems(with word: String) throws -> Int {
        if Self.opens(word) {
            let rows = try database.rows("SELECT SUM(doc) FROM search_uni_vocab WHERE term >= ? AND term < ?", [.text(word), .text(word + "\u{10FFFF}")])
            return Int(rows.first?[0].integer ?? 0)
        }
        let terms = word.unicodeScalars.contains(where: ItemSearch.isHan) ? word.unicodeScalars.map { String($0) } : [word]
        return try terms.map { term in
            Int(try database.rows("SELECT doc FROM search_uni_vocab WHERE term = ?", [.text(term)]).first?[0].integer ?? 0)
        }.min() ?? 0
    }

    /// order 里在 scope 里的头 count 条，先后不变
    private func first(_ count: Int, of order: [Int64], in scope: Scope) throws -> [Int64] {
        var inside: [Int64] = [], rest = order[...]
        while !rest.isEmpty, inside.count < count {
            let some = rest.prefix(500)
            rest = rest.dropFirst(500)
            let marks = Array(repeating: "?", count: some.count).joined(separator: ", ")
            let kept = Set(try database.rows("SELECT id FROM items WHERE id IN (\(marks)) AND \(scope.sql)", some.map { .integer($0) } + scope.values)
                .compactMap { $0[0].integer })
            inside += some.filter(kept.contains)
        }
        return Array(inside.prefix(count))
    }
}
