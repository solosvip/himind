import Foundation

// AI 自动放分类记的几样（快速决策和技能第 12 张，表在 CoreDatabase+Migrations 末尾）：
// - 谁放的：ai_filings 里有的是 AI 放的；用户点标记确认、自己又放一次，就拿掉这一行，从此算用户放的。以前放的都不在里面，都算用户放的。
// - 用户移出去的：filing_refusals，AI 不再放回那个分类；用户自己再放进去、撤销移出，这一笔跟着没了（ItemCategories 放进、移出时顺手改）。
// - 排着的：filing_queue，到了 due 就问；没问通的往后推，一直不行的 due 空着、写着原因，等用户点重试；
//   还没有字可看的（只存了链接、视频还没有文字稿）due 空着、没写原因，内容来了再问（again）。
//   只有选好模型以后新存的才进得来：用户同意发出去的不包括以前的收藏（设置里选模型时弹的那句），所以重新抓取一条以前的不会排上。
// - 每回判断留一份：哪个模型、什么时候、每个分类的概率。给以后「越用越准」用，也用来认「内容没变，不用再问」。
// - 有没有提示词也在这一回里问（提示词第 05 张，PromptSpotting）：有把握的，记判断的同一笔里排进整理提示词那一队。
struct FilingRecords {
    /// 「是」的概率分三段，两个数只写在这里：够 sure 的直接放；够 unsure 的写「可能是」；再低的不提。
    /// 先定得保守：放错了用户要自己移出去，比没放更烦。第 05 张拿真收藏考过再换。会写字的模型回的「是」算 1、「拿不准」算 0.5
    static let sure = 0.9
    static let unsure = 0.5
    /// 「可能是」一条最多写几个
    static let mostMaybe = 2

    let database: SQLite
    /// 问放进哪个分类；用户关了「保存后自动归类」就不问（待定第 302 张）
    var places = true
    /// 连收藏原因一起问（第 14 张）：用户亲手放进分类的也要问，问到用户动过原因为止
    var reasons = false
    /// 连有没有提示词一起问：从哪一刻起存的才问（PromptSpotting）；不问是 nil
    var prompts: Date?

    struct Job: Equatable, Sendable {
        var item: Int64
        var attempts: Int
    }

    /// 还能让 AI 放的：还尚未归类、不在废纸篓里
    static let openSQL = "trashed_at IS NULL AND \(ItemPages.Scope.unsortedSQL)"
    /// 还有东西可问的：能放的、原因还没被用户动过的、还没问过有没有提示词的，占一样就算
    private var askableSQL: String {
        let any = (places ? [ItemPages.Scope.unsortedSQL] : []) + (reasons ? ["id NOT IN (SELECT item_id FROM reason_touches)"] : [])
            + (prompts.map { [Self.unspottedSQL(since: $0)] } ?? [])
        return "trashed_at IS NULL AND (\(any.isEmpty ? "0" : any.joined(separator: " OR ")))"
    }

    // MARK: - 排队

    /// 新存的：排上，马上就问。回排上了几条
    func enqueue(_ items: [Int64], at time: Date) throws -> Int { try put(items, at: time, where: "1") }

    /// 内容变了（重新抓取、补全了、有了文字稿）：问过的、排着的再问一次，从头数次数；别的是以前的收藏，不问。回排上了几条
    func again(_ items: [Int64], at time: Date) throws -> Int {
        try put(items, at: time, where: "(id IN (SELECT item_id FROM filing_queue) OR id IN (SELECT item_id FROM filing_judgements))")
    }

    private func put(_ items: [Int64], at time: Date, where which: String) throws -> Int {
        try database.transaction {
            var queued = 0
            for item in items {
                try database.execute("""
                    INSERT INTO filing_queue (item_id, due) SELECT id, ? FROM items WHERE id = ? AND \(askableSQL) AND \(which)
                    ON CONFLICT(item_id) DO UPDATE SET due = excluded.due, attempts = 0, problem = NULL
                    """, [.text(CoreDatabase.timestamp(time)), .integer(item)])
                queued += Int(try database.rows("SELECT changes()")[0][0].integer ?? 0)
            }
            return queued
        }
    }

    /// 到时候了的下一条；排着的时候被用户放进了分类、进了废纸篓的先清掉。besides 这几条先放一边
    func next(at time: Date, besides: [Int64] = []) throws -> Job? {
        let stamp = SQLite.Value.text(CoreDatabase.timestamp(time))
        try database.execute("DELETE FROM filing_queue WHERE item_id NOT IN (SELECT id FROM items WHERE \(askableSQL))")
        let aside = besides.map(String.init).joined(separator: ",")
        // 刚存下、还在认图里的字的先等着（图片文字第 01 张）：认完再归，不问两回
        let row = try database.rows("""
            SELECT item_id, attempts FROM filing_queue
            WHERE due <= ? AND item_id NOT IN (\(aside)) AND item_id NOT IN (\(PictureJobs.heldSQL)) ORDER BY due, item_id LIMIT 1
            """, [stamp, stamp])
        return row.first.flatMap { row in row[0].integer.map { Job(item: $0, attempts: Int(row[1].integer ?? 0)) } }
    }

    /// 最早的一条什么时候到时候；没有排着的是 nil
    func nextDue() throws -> Date? {
        try database.rows("""
            SELECT MIN(MAX(f.due, COALESCE(p.holds_until, f.due))) FROM filing_queue f LEFT JOIN picture_jobs p ON p.item_id = f.item_id
            """)[0][0].text.flatMap(CoreDatabase.date(from:))
    }

    /// 还没有字可看：留着，内容来了再问
    func park(_ item: Int64) throws {
        try database.execute("UPDATE filing_queue SET due = NULL, attempts = 0, problem = NULL WHERE item_id = ?", [.integer(item)])
    }

    /// 不是它的事，让到后面：不算没问通
    func postpone(_ item: Int64, until due: Date) throws {
        try database.execute("UPDATE filing_queue SET due = ? WHERE item_id = ?", [.text(CoreDatabase.timestamp(due)), .integer(item)])
    }

    /// 还有几条没归：排着的和一直没问通的；没有字可看、先放着的不算
    func left() throws -> Int {
        try Int(database.rows("""
            SELECT COUNT(*) FROM filing_queue WHERE (due IS NOT NULL OR problem IS NOT NULL) AND item_id IN (SELECT id FROM items WHERE \(askableSQL))
            """)[0][0].integer ?? 0)
    }

    func finish(_ item: Int64) throws {
        try database.execute("DELETE FROM filing_queue WHERE item_id = ?", [.integer(item)])
    }

    /// 没问通：记下原因，到 due 再试；nil 是不再自己试
    func fail(_ job: Job, _ problem: String, due: Date?) throws {
        try database.execute("UPDATE filing_queue SET attempts = ?, problem = ?, due = ? WHERE item_id = ?",
                             [.integer(Int64(job.attempts + 1)), .text(problem), due.map { .text(CoreDatabase.timestamp($0)) } ?? .null, .integer(job.item)])
    }

    /// 没问通的都从头再试（换了模型、用户点了重试）。回是哪几条
    func retry(at time: Date) throws -> [Int64] {
        let failed = try database.rows("SELECT item_id FROM filing_queue WHERE problem IS NOT NULL ORDER BY item_id").compactMap { $0[0].integer }
        try database.execute("UPDATE filing_queue SET due = ?, attempts = 0, problem = NULL WHERE problem IS NOT NULL", [.text(CoreDatabase.timestamp(time))])
        return failed
    }

    /// 不用快速决策了：排着的都不问了。回原来写着没问通的那几条
    func clear() throws -> [Int64] {
        let failed = try stuck().map(\.item)
        try database.execute("DELETE FROM filing_queue")
        return failed
    }

    /// 一直没问通、不再自己试的那几条和原因
    func stuck() throws -> [(item: Int64, problem: String)] {
        try database.rows("""
            SELECT item_id, problem FROM filing_queue WHERE due IS NULL AND problem IS NOT NULL
            AND item_id IN (SELECT id FROM items WHERE \(Self.openSQL)) ORDER BY item_id DESC
            """)
            .compactMap { row in row[0].integer.map { ($0, row[1].text ?? "") } }
    }

    // MARK: - 判断和放进去

    /// 用户从这些分类里移出去过它
    func refused(_ item: Int64) throws -> Set<Int64> {
        Set(try database.rows("SELECT category_id FROM filing_refusals WHERE item_id = ?", [.integer(item)]).compactMap { $0[0].integer })
    }

    /// 还能放进分类：还尚未归类、不在废纸篓里
    func open(_ item: Int64) throws -> Bool {
        try !database.rows("SELECT 1 FROM items WHERE id = ? AND \(Self.openSQL)", [.integer(item)]).isEmpty
    }

    /// 这几个分类、这几个原因、有没有提示词，照同样的文字都问过了（不管哪个模型：换模型不重问）
    func judged(_ item: Int64, material: String, categories: [Int64], reasons: [Int64] = [], prompt: Bool = false) throws -> Bool {
        let rows = try database.rows("SELECT chances, reasons, prompt FROM filing_judgements WHERE item_id = ? AND material = ?",
                                     [.integer(item), .text(material)])
        func asked(_ at: Int) -> Set<Int64> { Set(rows.compactMap { $0[at].text }.flatMap { Self.asked(in: $0) }) }
        return asked(0).isSuperset(of: categories) && asked(1).isSuperset(of: reasons) && (!prompt || rows.contains { $0[2].text != nil })
    }

    private static func asked(in chances: String) -> [Int64] {
        guard let found = try? JSONDecoder().decode([String: Double?].self, from: Data(chances.utf8)) else { return [] }
        return found.keys.compactMap { Int64($0) }
    }

    /// 记下这回判断，把它放进选中的几个分类。问的那会儿用户可能动过它：已经放进了别的分类、进了废纸篓、没了，就只记判断、不放；
    /// 选中的分类没了、用户刚从里面移出过它的跳过。prompt 是有没有提示词那一道，没问的不写；回认出来、刚排进整理的没有
    @discardableResult
    func settle(_ item: Int64, by model: String, material: String, chances: [Answer], into chosen: [Int64],
                why: [Answer] = [], because: [Int64] = [], prompt: Spotted? = nil, at time: Date) throws -> Bool {
        try database.transaction {
            try finish(item)
            let open = try open(item)
            let stamp = SQLite.Value.text(CoreDatabase.timestamp(time))
            try database.execute("""
                INSERT INTO filing_judgements (item_id, model, judged_at, material, chances, reasons, prompt)
                SELECT id, ?, ?, ?, ?, ?, ? FROM items WHERE id = ?
                """, [.text(model), stamp, .text(material), .text(try Self.json(chances)), why.isEmpty ? .null : .text(try Self.json(why)),
                      .optional(prompt.map { $0.chance.map { "\($0)" } ?? "null" }), .integer(item)])
            if !why.isEmpty { try ReasonRecords(database: database).fill(item, with: because, at: time) }
            if open { for category in chosen { try place(item, in: category, by: model, at: time) } }
            guard let chance = prompt?.chance, chance >= Self.sure else { return false }
            return try PromptJobs(database: database).found(item, at: time)
        }
    }

    /// AI 写 GitHub 项目的介绍时一起挑好的分类（GitHub这条线第 08 张）：没问过是非题，不记判断。用户放过、进了废纸篓的不动
    func put(_ item: Int64, in category: Int64, by model: String, at time: Date) throws {
        try database.transaction {
            if try open(item) { try place(item, in: category, by: model, at: time) }
        }
    }

    /// 放进去、记成 AI 放的；分类没了、用户从里面移出过它的跳过
    private func place(_ item: Int64, in category: Int64, by model: String, at time: Date) throws {
        let stamp = SQLite.Value.text(CoreDatabase.timestamp(time))
        try database.execute("""
            INSERT OR IGNORE INTO item_categories (category_id, item_id, added_at) SELECT id, ?, ? FROM categories
            WHERE id = ? AND NOT EXISTS (SELECT 1 FROM filing_refusals WHERE category_id = categories.id AND item_id = ?)
            """, [.integer(item), stamp, .integer(category), .integer(item)])
        guard try database.rows("SELECT changes()")[0][0].integer == 1 else { return }
        try database.execute("INSERT OR REPLACE INTO ai_filings (category_id, item_id, model, filed_at) VALUES (?, ?, ?, ?)",
                             [.integer(category), .integer(item), .text(model), stamp])
    }

    /// 一道题答了几成「是」；没答的是 nil
    struct Answer: Sendable, Equatable {
        /// 分类、原因的编号
        var id: Int64
        var chance: Double?
    }

    static func json(_ answers: [Answer]) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(Dictionary(uniqueKeysWithValues: answers.map { (String($0.id), $0.chance) })), as: UTF8.self)
    }

    // MARK: - 谁放的、移出去过的（ItemCategories 放进、移出、删分类、撤销时顺手改；都在它的那一次写入里）

    /// 用户放进来的：不再算 AI 放的，以前移出去过的那一笔也没了
    func claim(_ item: Int64, in category: Int64) throws {
        try database.execute("DELETE FROM ai_filings WHERE category_id = ? AND item_id = ?", [.integer(category), .integer(item)])
        try forgive(item, in: category)
    }

    /// 用户移出去的：AI 不再放回。「AI 放的」那一行留着，撤销移出时照原样回来；不在分类里的不显示
    func refuse(_ item: Int64, in category: Int64, at time: Date) throws {
        try database.execute("INSERT OR REPLACE INTO filing_refusals (category_id, item_id, refused_at) VALUES (?, ?, ?)",
                             [.integer(category), .integer(item), .text(CoreDatabase.timestamp(time))])
    }

    /// 用户点了「不是」：记下这条不进这个分类。早说过了、已经在里面、没有这条或这个分类的回 false
    func deny(_ item: Int64, in category: Int64, at time: Date) throws -> Bool {
        try database.transaction {
            try database.execute("""
                INSERT OR IGNORE INTO filing_refusals (category_id, item_id, refused_at) SELECT categories.id, items.id, ? FROM categories, items
                WHERE categories.id = ? AND items.id = ?
                AND NOT EXISTS (SELECT 1 FROM item_categories WHERE category_id = categories.id AND item_id = items.id)
                """, [.text(CoreDatabase.timestamp(time)), .integer(category), .integer(item)])
            return try database.rows("SELECT changes()")[0][0].integer == 1
        }
    }

    func forgive(_ item: Int64, in category: Int64) throws {
        try database.execute("DELETE FROM filing_refusals WHERE category_id = ? AND item_id = ?", [.integer(category), .integer(item)])
    }

    /// 两条合成一条（在 other 的分类合过来以前调）：有一边是用户放的就算用户放的；移出去过的跟过来，留下的那条正在里面的除外
    func merge(_ other: Int64, into item: Int64) throws {
        let mine = "SELECT category_id FROM item_categories WHERE item_id = ?"
        try database.execute("""
            DELETE FROM ai_filings WHERE item_id = ? AND category_id IN (\(mine))
            AND category_id NOT IN (SELECT category_id FROM ai_filings WHERE item_id = ?)
            """, [.integer(item), .integer(other), .integer(other)])
        try database.execute("""
            INSERT OR IGNORE INTO ai_filings (category_id, item_id, model, filed_at)
            SELECT category_id, ?, model, filed_at FROM ai_filings WHERE item_id = ? AND category_id NOT IN (\(mine))
            """, [.integer(item), .integer(other), .integer(item)])
        try database.execute("""
            INSERT OR IGNORE INTO filing_refusals (category_id, item_id, refused_at)
            SELECT category_id, ?, refused_at FROM filing_refusals WHERE item_id = ? AND category_id NOT IN (\(mine))
            """, [.integer(item), .integer(other), .integer(item)])
    }

    /// 删掉一个分类以前记下的：里面哪几条是 AI 放的，用户从里面移出去过哪几条
    struct Kept: Codable, Equatable, Sendable {
        struct Mark: Codable, Equatable, Sendable {
            var model: String
            var at: String
        }
        var byAI: [Int64: Mark] = [:]
        var refused: [Int64: String] = [:]

        func without(_ gone: Set<Int64>) -> Kept {
            Kept(byAI: byAI.filter { !gone.contains($0.key) }, refused: refused.filter { !gone.contains($0.key) })
        }
    }

    func kept(in category: Int64) throws -> Kept {
        var kept = Kept()
        for row in try database.rows("SELECT item_id, model, filed_at FROM ai_filings WHERE category_id = ?", [.integer(category)]) {
            if let item = row[0].integer, let model = row[1].text, let at = row[2].text { kept.byAI[item] = .init(model: model, at: at) }
        }
        for row in try database.rows("SELECT item_id, refused_at FROM filing_refusals WHERE category_id = ?", [.integer(category)]) {
            if let item = row[0].integer, let at = row[1].text { kept.refused[item] = at }
        }
        return kept
    }

    /// 撤销删分类：照原样放回；收藏已经没了的跳过
    func putBack(_ kept: Kept, into category: Int64) throws {
        for (item, mark) in kept.byAI {
            try database.execute("INSERT OR IGNORE INTO ai_filings (category_id, item_id, model, filed_at) SELECT ?, id, ?, ? FROM items WHERE id = ?",
                                 [.integer(category), .text(mark.model), .text(mark.at), .integer(item)])
        }
        for (item, at) in kept.refused {
            try database.execute("INSERT OR IGNORE INTO filing_refusals (category_id, item_id, refused_at) SELECT ?, id, ? FROM items WHERE id = ?",
                                 [.integer(category), .text(at), .integer(item)])
        }
    }

    /// 这几条可能是哪几个分类（第 13 张）：照最近一次判断，把握大的在前，一样大的照侧栏的顺序；没有的不写。
    /// 子分类和它的上一层都拿不准时只写子分类；删掉了的分类、用户说过不是的不写。只有一个分类都没进的才来问，由调的人挑
    func maybe(_ items: [Int64]) throws -> [Int64: [Int64]] {
        guard !items.isEmpty else { return [:] }
        let marks = Array(repeating: "?", count: items.count).joined(separator: ","), ids = items.map { SQLite.Value.integer($0) }
        let judged = try database.rows("""
            SELECT item_id, chances FROM filing_judgements
            WHERE id IN (SELECT MAX(id) FROM filing_judgements WHERE chances <> '{}' AND item_id IN (\(marks)) GROUP BY item_id)
            """, ids)
        guard !judged.isEmpty else { return [:] }
        let categories = try database.rows("SELECT id, parent_id FROM categories ORDER BY position, id").compactMap { row in
            row[0].integer.map { (id: $0, parent: row[1].integer) }
        }
        let refused = try database.rows("SELECT item_id, category_id FROM filing_refusals WHERE item_id IN (\(marks))", ids)
            .reduce(into: [Int64: Set<Int64>]()) { all, row in
                if let item = row[0].integer, let category = row[1].integer { all[item, default: []].insert(category) }
            }
        return judged.reduce(into: [:]) { found, row in
            // 哪一条记坏了只是不写它的「可能是」，不连累整页列表
            guard let item = row[0].integer, let text = row[1].text,
                  let chances = try? JSONDecoder().decode([String: Double?].self, from: Data(text.utf8)) else { return }
            let hits = categories.enumerated().compactMap { rank, one -> (id: Int64, parent: Int64?, rank: Int, chance: Double)? in
                guard let chance = chances[String(one.id)] ?? nil, chance >= Self.unsure, refused[item]?.contains(one.id) != true else { return nil }
                return (one.id, one.parent, rank, chance)
            }
            let covered = Set(hits.compactMap(\.parent))
            let best = hits.filter { !covered.contains($0.id) }.sorted { ($1.chance, $0.rank) < ($0.chance, $1.rank) }.prefix(Self.mostMaybe)
            if !best.isEmpty { found[item] = best.map(\.id) }
        }
    }

    /// 这几条各在哪几个分类里是 AI 放的；没有的不写
    func byAI(_ items: [Int64]) throws -> [Int64: Set<Int64>] {
        guard !items.isEmpty else { return [:] }
        let marks = Array(repeating: "?", count: items.count).joined(separator: ",")
        return try database.rows("SELECT item_id, category_id FROM ai_filings WHERE item_id IN (\(marks))", items.map { .integer($0) })
            .reduce(into: [:]) { filed, row in
                if let item = row[0].integer, let category = row[1].integer { filed[item, default: []].insert(category) }
            }
    }
}
