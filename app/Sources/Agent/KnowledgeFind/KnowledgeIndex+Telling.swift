import Foundation

// 拿一整份字去找时按字那一路（工单 知识库 34）：一份几千字，不能照头几十个词去问（FindWords.query），
// 先数每个词在库里几样东西里有，挑最认得出这一份的几个：这一份里说得多、库里别处少见。库里没有的词不占名额。
extension KnowledgeIndex {
    /// 这个名字有多认得出：库里越少几句说法写着它越大
    func written(_ name: String) throws -> Double {
        try healing(1) {
            guard let match = FindWords.whole(name) else { return 0 }
            let seen = try database.rows("SELECT COUNT(*) FROM words_1 WHERE words_1 MATCH ?", [.text(match)])[0][0].integer ?? 0
            return log(1 + Double(try count(.claim)) / Double(max(1, seen)))
        }
    }

    private func count(_ kind: Kind) throws -> Int64 {
        try database.rows("SELECT COUNT(*) FROM things WHERE kind = ?", [.integer(kind.rawValue)])[0][0].integer ?? 0
    }

    /// 最像的几样（索引里的号），最像的在前
    func telling(_ text: String, kind: Kind, words most: Int = FindWords.most, limit: Int) throws -> [Int64] {
        try healing([]) {
            let table = "words_\(kind.rawValue)", counts = FindWords.counted(PageNames.simplified(text))
            guard !counts.isEmpty else { return [] }
            try database.execute("CREATE VIRTUAL TABLE IF NOT EXISTS temp.seen_\(kind.rawValue) USING fts5vocab(main, \(table), 'col')")
            let total = Double(try count(kind))
            var weighed: [(word: String, weight: Double)] = []
            for (word, times) in counts {
                let seen = try database.rows("SELECT doc FROM temp.seen_\(kind.rawValue) WHERE term = ? AND col = 'pairs'", [.text(word)]).first?[0].integer
                guard let seen, seen > 0 else { continue }
                weighed.append((word, (1 + log(Double(times))) * log(1 + total / Double(seen))))
            }
            guard !weighed.isEmpty else { return [] }
            let words = weighed.sorted { $0.weight != $1.weight ? $0.weight > $1.weight : $0.word < $1.word }.prefix(most).map { "\"" + $0.word + "\"" }
            let ranked = "SELECT rowid FROM \(table) WHERE \(table) MATCH ? ORDER BY bm25(\(table), 1.0, \(FindWords.singleWeight)), rowid LIMIT ?"
            return try database.rows(ranked, [.text("pairs : (" + words.joined(separator: " OR ") + ")"), .integer(Int64(limit))]).compactMap { $0[0].integer }
        }
    }
}
