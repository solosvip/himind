import Foundation

// 新建分类以后在「尚未归类」里找一遍（快速决策和技能第 15 张，表 category_finds 在 CoreDatabase+Migrations 末尾）。一个分类一行，分类删掉这一行跟着没了。
// - 新建分类、改了分类说明时记一行「等用户点」（offered）。以前的收藏不会自己发出去：用户在「尚未归类」顶上那一行点了「查找」才开始
//   （2026-12-14 用户定）；改了说明点了「查找」是照新说明从头问。
// - 找的是这会儿尚未归类、不在废纸篓里的，而且来源用的就是这个分类那一套；用户从这个分类移出去过的不找；排着等自动放分类问的不找（它们问的时候本来就带着新分类）。
//   点「查找」那会儿最大的收藏编号记在 until_item，以后新存的归自动放分类管。
// - 照编号往后问，问到哪一条记在 cursor：中途停下、后台重开都接着问。几个分类一起找时同一条只问一回，几道题一起问；
//   一次取几条一起问（upcoming，快速决策和技能第 18 张），问完照编号一条条往后挪。
// - 问出来的照自动放分类的判断记录记（filing_judgements），不放进去：够 sure 的算「找到了」，列在那一行里等用户点「全部放入」；
//   够 unsure 的照旧在详情里写「可能是」。
struct FindRecords {
    enum State: String, Sendable {
        /// 等用户点「查找」
        case offered
        case finding
        /// 用户点了停下，或者没问通停下了（problem 写着为什么）
        case stopped
        case done
        /// 用户点了 ×
        case closed
    }

    struct Row: Equatable, Sendable {
        var category: Int64
        var state: State
        var asked: Int
        var total: Int
        var problem: String?
    }

    let database: SQLite

    /// 能找的（一个问号：分类的编号）：尚未归类、不在废纸篓里，用的是它那一套，用户没从里面移出去过，也不在排队等自动放分类问
    private static let candidateSQL = """
        trashed_at IS NULL AND \(ItemPages.Scope.unsortedSQL)
        AND EXISTS (SELECT 1 FROM categories one WHERE one.id = ? AND one.source IS \(ItemCategories.setSQL("items.source"))
          AND NOT EXISTS (SELECT 1 FROM filing_refusals WHERE category_id = one.id AND item_id = items.id))
        AND id NOT IN (SELECT item_id FROM filing_queue WHERE due IS NOT NULL)
        """

    /// 新建了一个分类：记下等用户点
    func offer(_ category: Int64, at time: Date) throws {
        try database.execute("INSERT OR IGNORE INTO category_finds (category_id, state, offered_at) VALUES (?, 'offered', ?)",
                             [.integer(category), .text(CoreDatabase.timestamp(time))])
    }

    /// 改了分类说明：再记成等用户点，点了从头找（在找的也停下，下回照新说明问）。没记过的（以前建的分类）也记上
    func reoffer(_ category: Int64, at time: Date) throws {
        try database.execute("""
            INSERT INTO category_finds (category_id, state, offered_at) SELECT id, 'offered', ? FROM categories WHERE id = ?
            ON CONFLICT(category_id) DO UPDATE SET state = 'offered', offered_at = excluded.offered_at, problem = NULL
            """, [.text(CoreDatabase.timestamp(time)), .integer(category)])
    }

    /// 还没关掉的，照新建的先后
    func rows() throws -> [Row] {
        try database.rows("""
            SELECT category_id, state, asked, total, problem FROM category_finds WHERE state <> 'closed' ORDER BY offered_at, category_id
            """).compactMap { row in
            guard let category = row[0].integer, let state = row[1].text.flatMap(State.init(rawValue:)) else { return nil }
            return Row(category: category, state: state, asked: Int(row[2].integer ?? 0), total: Int(row[3].integer ?? 0), problem: row[4].text)
        }
    }

    /// 现在点「查找」要看几条
    func candidates(_ category: Int64) throws -> Int {
        Int(try database.rows("SELECT COUNT(*) FROM items WHERE \(Self.candidateSQL)", [.integer(category)])[0][0].integer ?? 0)
    }

    /// 开始找。停下的接着往后找；等着点的、找完的、关掉的、again 是 true 的（改了分类说明）从头找；没记过的（以前建的分类）先记上。
    /// 已经在找的不动。回在找的那几个（分类没了的不算）
    func start(_ categories: [Int64], again: Bool, at time: Date) throws -> [Int64] {
        try database.transaction {
            let last = try database.rows("SELECT MAX(id) FROM items")[0][0].integer ?? 0
            var started: [Int64] = []
            for category in categories {
                try database.execute("""
                    INSERT OR IGNORE INTO category_finds (category_id, state, offered_at) SELECT id, 'offered', ? FROM categories WHERE id = ?
                    """, [.text(CoreDatabase.timestamp(time)), .integer(category)])
                guard let state = try database.rows("SELECT state FROM category_finds WHERE category_id = ?", [.integer(category)]).first?[0].text
                    .flatMap(State.init(rawValue:)) else { continue }
                started.append(category)
                switch state {
                case .finding where !again:
                    continue
                case .stopped where !again:
                    try database.execute("UPDATE category_finds SET state = 'finding', problem = NULL WHERE category_id = ?", [.integer(category)])
                default:
                    try database.execute("""
                        UPDATE category_finds SET state = 'finding', problem = NULL, cursor = 0, asked = 0, until_item = ?, total = ? WHERE category_id = ?
                        """, [.integer(last), .integer(Int64(try candidates(category))), .integer(category)])
                }
            }
            return started
        }
    }

    /// 下一条要问的，和这一条要问哪几个分类；都找完了的改成 done。没有在找的回 nil
    func next() throws -> (item: Int64, categories: [Int64])? {
        let finding = try database.rows("SELECT category_id, cursor, until_item FROM category_finds WHERE state = 'finding'").compactMap { row in
            row[0].integer.map { (category: $0, cursor: row[1].integer ?? 0, until: row[2].integer ?? 0) }
        }
        var next: [(category: Int64, item: Int64)] = []
        for one in finding {
            let item = try database.rows("SELECT MIN(id) FROM items WHERE id > ? AND id <= ? AND \(Self.candidateSQL)",
                                         [.integer(one.cursor), .integer(one.until), .integer(one.category)])[0][0].integer
            if let item {
                next.append((one.category, item))
            } else {
                try database.execute("UPDATE category_finds SET state = 'done', asked = total WHERE category_id = ?", [.integer(one.category)])
            }
        }
        guard let first = next.map(\.item).min() else { return nil }
        return (first, next.filter { $0.item == first }.map(\.category))
    }

    /// 接下来要问的 most 条（照编号排），各带要问它的那几个分类；next 先看过、把找完了的标成找完
    /// 每个分类各取它的前 most 条再合起来取前 most 条：一条排进了前 most，比它小的不到 most 条，所以要问它的分类各自的前 most 条里都有它
    func upcoming(_ most: Int) throws -> [(item: Int64, categories: [Int64])] {
        let finding = try database.rows("SELECT category_id, cursor, until_item FROM category_finds WHERE state = 'finding'")
        var asks: [Int64: [Int64]] = [:]
        for row in finding {
            guard let category = row[0].integer else { continue }
            let items = try database.rows(
                "SELECT id FROM items WHERE id > ? AND id <= ? AND \(Self.candidateSQL) ORDER BY id LIMIT ?",
                [.integer(row[1].integer ?? 0), .integer(row[2].integer ?? 0), .integer(category), .integer(Int64(most))])
            for item in items.compactMap({ $0[0].integer }) { asks[item, default: []].append(category) }
        }
        return asks.keys.sorted().prefix(most).map { ($0, asks[$0] ?? []) }
    }

    /// 这几个分类问过这一条了（没字可看、跳过的也算）。问的时候用户点了停下的也记上：接着找不再问它
    func advance(_ categories: [Int64], past item: Int64) throws {
        for category in categories {
            try database.execute("""
                UPDATE category_finds SET cursor = ?, asked = MIN(asked + 1, total) WHERE category_id = ? AND state IN ('finding', 'stopped')
                """, [.integer(item), .integer(category)])
        }
    }

    /// 用户点了停下（problem 是 nil），或者没问通停下了
    func stop(_ categories: [Int64], problem: String? = nil) throws {
        for category in categories {
            try database.execute("UPDATE category_finds SET state = 'stopped', problem = ? WHERE category_id = ? AND state = 'finding'",
                                 [problem.map { .text($0) } ?? .null, .integer(category)])
        }
    }

    /// 用户点了 ×：这一行不再出现，找到的留着「可能是」
    func close(_ categories: [Int64]) throws {
        for category in categories {
            try database.execute("UPDATE category_finds SET state = 'closed' WHERE category_id = ?", [.integer(category)])
        }
    }

    /// 找到的：现在还尚未归类、不在废纸篓里，最近一次判断够 sure，用户没说过不是。新存的在前
    func found(_ category: Int64) throws -> [Int64] {
        try database.rows("""
            SELECT judged.item_id FROM filing_judgements judged
            WHERE judged.id IN (SELECT MAX(id) FROM filing_judgements WHERE chances <> '{}' GROUP BY item_id)
              AND json_extract(judged.chances, '$."' || ?1 || '"') >= \(FilingRecords.sure)
              AND judged.item_id IN (SELECT id FROM items WHERE trashed_at IS NULL AND \(ItemPages.Scope.unsortedSQL))
              AND judged.item_id NOT IN (SELECT item_id FROM filing_refusals WHERE category_id = ?1)
            ORDER BY judged.item_id DESC
            """, [.integer(category)]).compactMap { $0[0].integer }
    }

    /// 记下这一条这几道题的答案：照同样文字问过的那几次合在一起再添上这几个，另记一份（「可能是」照最近一份写）。不放进去
    func note(_ item: Int64, by model: String, material: String, answers: [FilingRecords.Answer], at time: Date) throws {
        try database.transaction {
            var chances: [String: Double?] = [:]
            for row in try database.rows("SELECT chances FROM filing_judgements WHERE item_id = ? AND material = ? ORDER BY id",
                                         [.integer(item), .text(material)]) {
                guard let text = row[0].text, let one = try? JSONDecoder().decode([String: Double?].self, from: Data(text.utf8)) else { continue }
                chances.merge(one) { $1 }
            }
            for answer in answers { chances[String(answer.id)] = .some(answer.chance) }
            let merged = chances.map { FilingRecords.Answer(id: Int64($0.key) ?? 0, chance: $0.value) }.filter { $0.id > 0 }
            try database.execute("""
                INSERT INTO filing_judgements (item_id, model, judged_at, material, chances) SELECT id, ?, ?, ?, ? FROM items WHERE id = ?
                """, [.text(model), .text(CoreDatabase.timestamp(time)), .text(material), .text(try FilingRecords.json(merged)), .integer(item)])
        }
    }
}
