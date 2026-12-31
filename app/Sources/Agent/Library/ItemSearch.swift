import Foundation

// 关键词搜索（第 1 段第 18 张工单，规格「向量与搜索」；做法定在施工地图第 4 张票「中文关键词搜索怎么做」，实验脚本 实验/中文搜索/测搜索.py）：
// 每条收藏一段要搜的字（item_search：适配器从原文里挑出来的，X 是作者名字、@账号、第一条和推文串的正文、长文、引用的推文；评论不算），
// 用 SQLite 自带的全文索引建两份：
//   三字索引 search_tri（trigram，按子串找）：三个字以上的词走它，搜 gpt 找得到 ChatGPT，英文不分大小写；
//   单字索引 search_uni：存进去之前每个汉字两边加空格，一个汉字算一个词；一两个字的汉字词里，少见的（最少见的那个字出现在不到 2% 的收藏里）走它，
//   再对原文核对一遍真有这个词（索引里挨着的两个字，原文里可能隔着标点）。
// 常见的一两个字的汉字词、一两个字母的英文和数字，从新往旧逐条比对原文：常见的词比不了几十条就凑够一屏。
// 搜到的就是原文里包含这个词的；几个词都要有。以后有了译文，加进这段字里就一起搜到。
// 两份索引都不另存原文（content=''），原文在 item_search 里；收藏删掉时（彻底删除、合并）跟着删（核心库开着 foreign_keys，见 CoreDatabase 的那一步）。
final class ItemSearch {
    /// 这段字怎么挑的版本：改了挑法（比如加上评论、译文）就加一，开后台时照原始数据重算旧的
    static let version: Int64 = 1
    /// 一两个字的汉字词：最少见的那个字出现在不到这么多比例的收藏里，才走单字索引
    static let rareShare = 0.02
    /// 三个字以上的词：每三个字都出现在这么多比例以上的收藏里，算常见（取一屏时换一种找法，见 isCommon）
    static let commonShare = 0.05
    /// 一次最多搜几个词、一个词最长几个字
    static let maxWords = 8
    static let maxWordLength = 100

    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 记下（或换掉）这条收藏要搜的字，两份索引跟着换
    func record(item: Int64, text: String) throws {
        try database.execute("DELETE FROM search_tri WHERE rowid = ?", [.integer(item)])
        try database.execute("DELETE FROM search_uni WHERE rowid = ?", [.integer(item)])
        try database.execute("""
            INSERT INTO item_search (item_id, body, version) VALUES (?, ?, ?)
            ON CONFLICT (item_id) DO UPDATE SET body = excluded.body, version = excluded.version
            """, [.integer(item), .text(text), .integer(Self.version)])
        try database.execute("INSERT INTO search_tri (rowid, body) VALUES (?, ?)", [.integer(item), .text(text)])
        try database.execute("INSERT INTO search_uni (rowid, body) VALUES (?, ?)", [.integer(item), .text(Self.spaced(text))])
    }

    func backfill(item: Int64, text: String) throws {
        try database.transaction { try record(item: item, text: text) }
    }

    /// 还没有要搜的字、或者是照旧挑法算的：开后台时照原始数据补
    func missing() throws -> [(id: Int64, source: String, folder: String, saved: Date, needsCompletion: Bool)] {
        try database.rows("""
            SELECT id, source, folder, saved_at, needs_completion FROM items LEFT JOIN item_search ON item_id = id
            WHERE item_id IS NULL OR version < ?
            """, [.integer(Self.version)]).compactMap { row in
            guard let id = row[0].integer, let source = row[1].text, let folder = row[2].text,
                  let saved = row[3].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            return (id, source, folder, saved, row[4].integer == 1)
        }
    }

    // MARK: - 搜

    /// 用户打的字拆成词：空格隔开，去掉重复的；太多、太长的截掉
    static func words(_ query: String) -> [String] {
        var seen: Set<String> = []
        return query.split(whereSeparator: \.isWhitespace).map { String($0.prefix(maxWordLength)) }
            .filter { seen.insert(asciiLower($0)).inserted }.prefix(maxWords).map { $0 }
    }

    /// 一个词怎么找
    enum Route: Equatable {
        /// 三个字以上：三字索引
        case trigram
        /// 少见的一两个字的汉字词：单字索引，再核对原文
        case unigram
        /// 别的：从新往旧逐条比对原文
        case scan
    }

    /// total：一共几条收藏（算「少见」用）
    func route(_ word: String, total: Int) throws -> Route {
        let scalars = word.unicodeScalars
        if scalars.count >= 3 { return .trigram }
        guard scalars.allSatisfy(Self.isHan) else { return .scan }
        return try fewest(scalars.map { String($0) }, in: "search_uni_vocab") < Double(total) * Self.rareShare ? .unigram : .scan
    }

    /// 三个字以上的词常不常见：它的每三个字出现在几条里，取最少的（是上限：几段都有不一定连在一起）。
    /// 常见的取一屏时从新往旧一条条问三字索引有没有（一屏几十条，问不了几百次就凑够），比先把十几万条命中的全拿出来再排快得多
    func isCommon(_ word: String, total: Int) throws -> Bool {
        let scalars = Array(word.lowercased().unicodeScalars)
        guard scalars.count >= 3 else { return false }
        let trigrams = (0...(scalars.count - 3)).map { String(String.UnicodeScalarView(scalars[$0..<$0 + 3])) }
        return try fewest(trigrams, in: "search_tri_vocab", below: Double(total) * Self.commonShare) >= Double(total) * Self.commonShare
    }

    /// 这几个词在索引里最少出现在几条里；数到比 below 少就不往下数了
    private func fewest(_ terms: [String], in vocab: String, below: Double = 0) throws -> Double {
        var fewest = Double.infinity
        for term in terms {
            fewest = min(fewest, Double(try database.rows("SELECT doc FROM \(vocab) WHERE term = ?", [.text(term)]).first?[0].integer ?? 0))
            if fewest < below { break }
        }
        return fewest
    }

    /// WHERE 里的一段（对着 items 表）和它的参数
    struct Part {
        var sql: String
        var values: [SQLite.Value]
    }

    /// 这几个词都要有，两种写法：list 是从新往旧取一段用的，count 是数几条用的（常见的词两种找法快慢正好反过来）；没有词是 nil
    func condition(_ words: [String]) throws -> (list: Part, count: Part)? {
        guard !words.isEmpty else { return nil }
        let total = Int(try database.rows("SELECT COUNT(*) FROM items")[0][0].integer ?? 0)
        let body = "(SELECT body FROM item_search WHERE item_id = items.id)"
        let scan = { (word: String) in Part(sql: "instr(lower(\(body)), ?) > 0", values: [.text(Self.asciiLower(word))]) }
        let tri = { (word: String) in Part(sql: "id IN (SELECT rowid FROM search_tri WHERE search_tri MATCH ?)", values: [.text(Self.phrase(word))]) }
        let uni = { (word: String) in
            Part(sql: "id IN (SELECT rowid FROM search_uni WHERE search_uni MATCH ?) AND instr(\(body), ?) > 0",
                 values: [.text(Self.phrase(Self.spaced(word))), .text(word)])
        }
        var list: [Part] = []
        var count: [Part] = []
        for word in words {
            switch try route(word, total: total) {
            case .trigram:
                count.append(tri(word))
                list.append(try isCommon(word, total: total)
                    ? Part(sql: "EXISTS (SELECT 1 FROM search_tri WHERE search_tri MATCH ? AND rowid = items.id)", values: [.text(Self.phrase(word))])
                    : tri(word))
            case .unigram:
                list.append(uni(word))
                count.append(uni(word))
            case .scan:
                list.append(scan(word))
                // 常见的汉字数几条时也走单字索引（比一条条比对全部快），英文、数字只能一条条比
                count.append(word.unicodeScalars.allSatisfy(Self.isHan) ? uni(word) : scan(word))
            }
        }
        let joined = { (parts: [Part]) in Part(sql: parts.map(\.sql).joined(separator: " AND "), values: parts.flatMap(\.values)) }
        return (joined(list), joined(count))
    }

    // MARK: - 搜到的那句

    /// 「搜到的那句」词前面留几个字、一共最多几个字
    static let snippetBefore = 16
    static let snippetLength = 120

    /// 这几条收藏要搜的字
    func bodies(_ ids: [Int64]) throws -> [Int64: String] {
        guard !ids.isEmpty else { return [:] }
        let marks = Array(repeating: "?", count: ids.count).joined(separator: ", ")
        let rows = try database.rows("SELECT item_id, body FROM item_search WHERE item_id IN (\(marks))", ids.map { .integer($0) })
        return Dictionary(rows.compactMap { row in row[0].integer.flatMap { id in row[1].text.map { (id, $0) } } }, uniquingKeysWith: { first, _ in first })
    }

    /// 要搜的字一共多少个；废纸篓里的、标了「不给 AI 看」的不算
    func letters() throws -> Int {
        Int(try database.rows("""
            SELECT SUM(length(s.body)) FROM item_search s JOIN items i ON i.id = s.item_id
            WHERE i.trashed_at IS NULL AND i.withheld = 0 AND i.needs_completion = 0
            """)[0][0].integer ?? 0)
    }

    /// 搜索结果里一条「搜到的那句」（待定第 44 张，2026-11-28 用户定）：要搜的字里第一处有词的那一行，
    /// skipping 里的几行不算（作者名字、@账号：列表那一行上本来就看得见）。词前面留几个字，太长的截掉，两头截了的写「…」。
    /// 列表那一行上看不到搜到的词时（长文正文、折起来的部分、推文串后面几条、引用、视频文字、原文），网页在行下面露出这一句、词标黄。
    static func snippet(of body: String, words: [String], skipping: Set<String>) -> String? {
        let wanted = words.map { Array(asciiLower($0)) }.filter { !$0.isEmpty }
        guard !wanted.isEmpty else { return nil }
        for raw in body.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !skipping.contains(line) else { continue }
            let chars = Array(line)
            let lower = Array(asciiLower(line))
            guard lower.count == chars.count, let hit = wanted.compactMap({ firstIndex(of: $0, in: lower) }).min() else { continue }
            let start = hit > snippetBefore ? hit - snippetBefore : 0
            let end = min(chars.count, start + snippetLength)
            return (start > 0 ? "…" : "") + String(chars[start..<end]) + (end < chars.count ? "…" : "")
        }
        return nil
    }

    private static func firstIndex(of needle: [Character], in hay: [Character]) -> Int? {
        guard needle.count <= hay.count else { return nil }
        return (0...(hay.count - needle.count)).first { start in hay[start..<start + needle.count].elementsEqual(needle) }
    }

    // MARK: - 字怎么处理

    /// 汉字、日文假名（单字索引里一个字算一个词的那些）
    static func isHan(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x30FF, 0x3400...0x9FFF, 0xF900...0xFAFF: true
        default: false
        }
    }

    /// 每个汉字两边加空格，让单字索引把一个汉字当一个词
    static func spaced(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if isHan(scalar) {
                result.append(" ")
                result.append(scalar)
                result.append(" ")
            } else {
                result.append(scalar)
            }
        }
        return String(result)
    }

    /// 全文索引里的一个短语：整个用双引号括起来，里面的双引号写两遍（什么符号都当字找）
    static func phrase(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// 只把英文字母变小写，和 SQLite 的 lower() 一样（逐条比对时两边一个变法）
    static func asciiLower(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { ("A"..."Z").contains($0) ? Unicode.Scalar($0.value + 32)! : $0 }))
    }
}
