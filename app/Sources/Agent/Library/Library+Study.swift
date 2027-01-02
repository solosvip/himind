import Foundation

// 每存一条，自己读一遍，写进知识树（知识库第 15 张）：队伍也是现查的，没有另存一张——开着以后存的、还没读过的就是。真正读的是 Student，叫它的是 Settler。
// 导入的、点星标一大批进来的，存下的日子是旧的，不在里面；以前收的要补读，另外点（Library+StudyDesk）。
extension Library {
    /// 要读的一条
    struct ToStudy: Sendable, Equatable {
        let item: Int64
        /// 取它的那一刻它是什么时候改的（items.updated_at）；那时候几段视频还没有文字
        let seen: String
        let unheard: Int

        /// 队伍里怎么叫它：没成的记在 kb_stuck，和条目 e…、主题 n… 分得开
        var what: String { SettleStuck.item + String(item) }
    }

    enum NextStudy: Sendable, Equatable {
        case ready(ToStudy)
        /// 眼下没有能读的；有等着的（还在下载、转文字，刚拖进来不到十分钟），什么时候再看
        case none(again: Date?)
    }

    /// 给 AI 读的那一份
    struct StudySource: Sendable {
        let item: Int64
        /// 来源/平台编号
        let key: String
        let title: String
        /// 开头几行：来源、作者、哪天发的、标题、网址；其中作者那一行
        let head: String
        let byline: String
        /// 正文；整理出来的提示词换成一句话
        let body: String
        /// 原话在这里面找
        let quotable: String
        let version: String
        /// 哪天存的
        let saved: String
        let hasWords: Bool

        /// 大半是外文
        var isForeign: Bool { body.count { $0.isASCII && $0.isLetter } * 2 > body.count }
    }

    /// 读了一条，记下的几样（kb_studied.report）
    struct StudyReport: Codable, Equatable, Sendable {
        var model: String?
        /// 没收下的几条，各是为什么
        var dropped: [String]?
        /// 几张图不在这台电脑上、没读到
        var unseen: Int?
        /// 找旧页时只按字找的
        var wordsOnly: Bool?
        var asks: Int?
        var sent: Int?
        var got: Int?
        /// 一美元的百万分之几：接口报的真要付的；用订阅里的额度问的，照接口价折合多少
        var cost: Int64?
        var worth: Int64?
    }

    /// 自己拖进来的文件等这么久再读：这中间能标「不给其他 AI 看」
    static let studyWait: TimeInterval = 600
    /// 归分类、整理提示词还排着的，最多等它们这么久
    static let studyPatience: TimeInterval = 1800
    /// 还在下载、转文字的，隔这么久再看
    static let studyPoll: TimeInterval = 60

    // MARK: - 开关

    static let studySince = "knowledge.study"

    /// 从哪一刻起存的才读；关着是 nil
    func studySince() throws -> Date? { try database.setting(Self.studySince).flatMap(CoreDatabase.date(from:)) }

    /// 开：从这一刻起存的。关了再开，中间存的不补；关了，点过要补读的也不读了
    func setStudies(_ on: Bool) throws {
        guard try (studySince() != nil) != on else { return }
        try database.setSetting(Self.studySince, on ? CoreDatabase.timestamp(now()) : "")
        if !on { try stopFilling() }
        settleBell.ring()
    }

    // MARK: - 下一条

    /// 自己拖进来的那几栏
    private static let own = "(" + Source.all.filter(\.local).map { "'\($0.id)'" }.joined(separator: ", ") + ")"
    private static let readable = "i.trashed_at IS NULL AND i.withheld = 0 AND i.needs_completion = 0"
    private static let rested = "NOT \(SettleStuck.held("'\(SettleStuck.item)' || i.id", "i.updated_at", "?"))"
    /// 读过、那时候有几段视频还没有文字的，后来又变过：多半是转出来了
    static let studyAgain = """
        SELECT i.id, i.updated_at, i.saved_at, s.unheard FROM kb_studied s JOIN items i ON i.id = s.item
        WHERE s.unheard > 0 AND i.updated_at > s.seen AND \(readable) AND \(rested) ORDER BY s.item LIMIT 100
        """
    /// 开着以后存的、还没读过的，照存的先后；自己拖进来的另外等
    static let studyQueue = """
        SELECT i.id, i.updated_at, i.saved_at, NULL FROM items i
        WHERE i.saved_at >= ? AND i.saved_at <= ? AND (i.source NOT IN \(own) OR i.saved_at <= ?) AND \(readable)
          AND NOT EXISTS (SELECT 1 FROM kb_studied s WHERE s.item = i.id) AND \(rested) ORDER BY i.saved_at, i.id LIMIT 100
        """
    /// 用户点了要读的，也照存的先后：先说的先读，后来改了的才认得出
    static let studyAskedQueue = """
        SELECT i.id, i.updated_at, i.saved_at, NULL FROM kb_study_asked a JOIN items i ON i.id = a.item
        WHERE \(readable) AND NOT EXISTS (SELECT 1 FROM kb_studied s WHERE s.item = i.id) AND \(rested) ORDER BY i.saved_at, i.id LIMIT 100
        """
    static let studyLocal = "SELECT MIN(saved_at) FROM items WHERE source IN \(own) AND saved_at > ? AND trashed_at IS NULL AND withheld = 0"
    static let studyNew = "SELECT MIN(saved_at) FROM items WHERE saved_at > ? AND trashed_at IS NULL AND withheld = 0"
    static let studyOthers = """
        SELECT 1 FROM filing_queue WHERE item_id = ?1 AND due IS NOT NULL AND problem IS NULL
          UNION ALL SELECT 1 FROM prompt_jobs WHERE item_id = ?1 AND state = 'queued' LIMIT 1
        """

    /// calm：刚存进来的歇多久再读
    func nextToStudy(calm: TimeInterval = 0) throws -> NextStudy {
        guard let since = try studySince() else { return .none(again: nil) }
        let now = now(), stamp = { SQLite.Value.text(CoreDatabase.timestamp($0)) }
        var again: Date?
        // 还没到时候的，最早什么时候到
        func wait(_ sql: String, _ long: TimeInterval) throws {
            guard long > 0, let first = try knowledge.database.rows(sql, [stamp(max(since, now.addingTimeInterval(-long)))]).first?[0].text
                .flatMap(CoreDatabase.date(from:)) else { return }
            again = min(again ?? .distantFuture, first.addingTimeInterval(long))
        }
        try wait(Self.studyLocal, Self.studyWait)
        try wait(Self.studyNew, calm)

        var queues: [(String, [SQLite.Value])] = [(Self.studyAgain, [stamp(now)])]
        // 一次进来太多的停着：点过头的那几批照读
        let until = try studyHeld(since) > 0 ? studyAllowed() ?? .distantPast : now.addingTimeInterval(-calm)
        if until >= since { queues.append((Self.studyQueue, [since, until, now.addingTimeInterval(-Self.studyWait), now].map(stamp))) }
        queues.append((Self.studyAskedQueue, [stamp(now)]))
        for (sql, values) in queues {
            for row in try knowledge.database.rows(sql, values) {
                switch try readyToStudy(row, now) {
                case .read(let one): return .ready(one)
                case .wait: again = min(again ?? .distantFuture, now.addingTimeInterval(Self.studyPoll))
                case .pass: continue
                }
            }
        }
        return .none(again: again)
    }

    private enum Ready { case read(ToStudy), wait, pass }

    private func readyToStudy(_ row: [SQLite.Value], _ now: Date) throws -> Ready {
        guard let item = row[0].integer, let seen = row[1].text, let saved = row[2].text.flatMap(CoreDatabase.date(from:)) else { return .pass }
        let unheard: Int
        switch try extractReady(item) {
        case .gone: return .pass
        case .downloading, .transcribing: return .wait
        case .untranscribed(let many), .ready(let many): unheard = many
        }
        // 读过的：多听到了一段才再读，别的改动不算
        if let before = row[3].integer, unheard >= Int(before) {
            try knowledge.database.execute("UPDATE kb_studied SET seen = ? WHERE item = ?", [.text(seen), .integer(item)])
            return .pass
        }
        if now.timeIntervalSince(saved) < Self.studyPatience, try !knowledge.database.rows(Self.studyOthers, [.integer(item)]).isEmpty { return .wait }
        return .read(.init(item: item, seen: seen, unheard: unheard))
    }

    // MARK: - 给它读的

    func studySource(_ item: Int64) throws -> StudySource {
        guard let row = try database.extracts.item(item), let saved = try database.detailItem(item)?.savedAt else {
            throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除")
        }
        var material = try knowledgeMaterial(item, studied: true)
        // 多少人看过、存了，和这份讲了什么没关系
        (material.head.views, material.head.likes, material.head.saves) = (nil, nil, nil)
        let prompts = try knowledge.database.rows("SELECT text FROM prompts WHERE item_id = ? ORDER BY length(text) DESC", [.integer(item)])
        let body = Self.without(prompts.compactMap { $0[0].text }, material.text.reading)
        let words = try Self.said(in: body, original(item)).replacing(Self.promptNote, with: "").replacing(/〔(?:图|视频) \d+〕/, with: "")
        return .init(item: item, key: row.key, title: material.text.title, head: material.head.text, byline: material.head.author, body: body,
                     quotable: material.text.quotable, version: material.text.version, saved: LocalTime.day(saved, timeZone),
                     hasWords: words.contains { $0.isLetter || $0.isNumber })
    }

    /// 真说了话的那几行：电脑上拖进来的，正文头一行是文件名，读不出字的下面写着为什么，都不算
    private static func said(in body: String, _ kept: Original) -> String {
        guard kept.source.local, let record = try? LocalFileRecord(kept.raw) else { return body }
        return body.components(separatedBy: "\n").dropFirst().filter { $0 != record.reading.trouble }.joined(separator: "\n")
    }

    static let promptNote = "（这里是一段提示词，另外收着，略）"

    /// 整理出来的提示词原文不读：它是拿来用的，不是说法
    static func without(_ prompts: [String], _ body: String) -> String {
        prompts.reduce(body) { body, prompt in
            guard prompt.count > 1, let span = QuoteFinder(body).span(prompt) else { return body }
            let scalars = body.unicodeScalars, from = scalars.index(scalars.startIndex, offsetBy: span.lowerBound)
            return String(scalars[..<from]) + promptNote + String(scalars[scalars.index(from, offsetBy: span.count)...])
        }
    }

    /// 库里的名字和别的叫法各是哪几页。只有「不给其他 AI 看」的收藏撑着的几页不算：说了重名，等于告诉它有这一页
    func studyNames() throws -> [String: [String]] {
        let hidden = try knowledge.readerGate().hidden
        return try knowledge.names().reduce(into: [:]) { found, one in
            if !hidden.contains(one.page) { found[PageNames.key(one.name), default: []].append(one.page) }
        }
    }

    /// 用过的大类：树上的主干、分支、下级分支，和它给以前几页写过的，用得多的在前
    func studyKinds(most: Int) throws -> [String] {
        let hidden = try knowledge.readerGate().hidden
        var counts: [String: Int] = [:], names: [String] = []
        for level in [Knowledge.Level.trunk, .branch, .twig] {
            names += try knowledge.shape.all(level).sorted { ($0.position, $0.id) < ($1.position, $1.id) }.map(\.name)
        }
        for row in try knowledge.database.rows("""
            SELECT n.id, n.wants FROM kb_nodes n WHERE n.wants IS NOT NULL AND n.gone_at IS NULL AND NOT EXISTS (SELECT 1 FROM kb_nodes u WHERE u.id = n.wants)
            """) {
            if let id = row[0].text, !hidden.contains(id), let name = row[1].text { counts[name, default: 0] += 1 }
        }
        names += counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
        var seen: Set<String> = []
        return Array(names.filter { seen.insert(PageNames.key($0)).inserted }.prefix(most))
    }

    /// 几条旧说法，和它们在的那几页叫什么
    func studyClaims(_ ids: [String]) throws -> (claims: [KnowledgeStore.PastClaim], pages: [String: String]) {
        let claims = try knowledgePast(claims: ids)
        return (claims, try Set(claims.flatMap(\.pages)).reduce(into: [:]) { $0[$1] = try knowledge.shape[$1]?.name })
    }

    // MARK: - 读完

    /// 读好的写进知识树。读的这会儿删了、标了不给看、关了开关的，不算数
    func finishStudy(_ one: ToStudy, _ read: Student.Read, from source: StudySource, unseen: Int) throws {
        guard try stillStudies(one) else { return }
        let report = StudyReport(model: read.model, dropped: read.dropped.isEmpty ? nil : read.dropped, unseen: unseen > 0 ? unseen : nil,
                                 wordsOnly: read.wordsOnly ? true : nil)
        // 读的这会儿原文没变过：以前拆出来的几句，原话也照这一版对过了
        let text = try? knowledgeMaterial(one.item).text, from = try studied(from: one.item, byline: source.byline, text: source.quotable)
        _ = try knowledge.study(read.draft, from: from, model: read.model, at: now()) { turn in
            if let text, text.version == source.version, let kept = try knowledge.enrolled(one.item) { try knowledge.recheck(kept, text) }
            try studied(one, turn == nil ? "nothing" : "read", turn: turn, report)
        }
    }

    /// 写进树时要的几样：是谁写的、哪天发的、哪天存的
    func studied(from item: Int64, byline: String, text: String) throws -> KnowledgeStore.Studied {
        let row = try knowledge.database.rows("""
            SELECT COALESCE(NULLIF(p.author_name, ''), i.author_handle), i.published_at, i.saved_at
            FROM items i LEFT JOIN item_previews p ON p.item_id = i.id WHERE i.id = ?
            """, [.integer(item)]).first
        let saved = row.map { KnowledgeStore.date($0[2]) }
        let day = row.flatMap { KnowledgeStore.published($0[1], saved: KnowledgeStore.date($0[2])) }.map { LocalTime.day($0, timeZone) }
        return .init(item: item, author: row?[0].text ?? "", byline: byline, day: day, saved: saved.map { LocalTime.day($0, timeZone) }, text: text)
    }

    /// 没有字可读的
    func skipStudy(_ one: ToStudy) throws { if try stillStudies(one) { try studied(one, "skipped", turn: nil, .init()) } }

    private func stillStudies(_ one: ToStudy) throws -> Bool {
        guard try studySince() != nil else { return false }
        return try !knowledge.database.rows("SELECT 1 FROM items WHERE id = ? AND trashed_at IS NULL AND withheld = 0", [.integer(one.item)]).isEmpty
    }

    private func studied(_ one: ToStudy, _ outcome: String, turn: String?, _ report: StudyReport) throws {
        try knowledge.database.execute("""
            INSERT OR REPLACE INTO kb_studied (item, seen, unheard, outcome, turn, at, report) VALUES (?, ?, ?, ?, ?, ?, ?)
            """, [.integer(one.item), .text(one.seen), .integer(Int64(one.unheard)), .text(outcome), turn.map(SQLite.Value.text) ?? .null,
                  .text(CoreDatabase.timestamp(now())), KnowledgeStore.json(report)])
        try knowledge.database.execute("DELETE FROM kb_study_asked WHERE item = ?", [.integer(one.item)])
        studySaid()
    }

    /// 读一条问 AI 花了的：记进账本；读成了的，也记在它自己那一行上
    func studySpent(_ item: Int64, _ spent: ExtractSpent, model: String) throws {
        guard spent.asks > 0 else { return }
        try database.together {
            try knowledgeSpent(spent, .study, model: model)
            guard let row = try knowledge.database.rows("SELECT report FROM kb_studied WHERE item = ?", [.integer(item)]).first else { return }
            var report = KnowledgeStore.read(StudyReport.self, row[0]) ?? .init()
            (report.asks, report.sent, report.got) = ((report.asks ?? 0) + spent.asks, (report.sent ?? 0) + spent.sent, (report.got ?? 0) + spent.got)
            if let cost = spent.cost { report.cost = (report.cost ?? 0) + cost }
            if let worth = spent.worth { report.worth = (report.worth ?? 0) + worth }
            try knowledge.database.execute("UPDATE kb_studied SET report = ? WHERE item = ?", [KnowledgeStore.json(report), .integer(item)])
        }
    }
}
