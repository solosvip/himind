import Foundation
import Shared

// 自己读收藏要花额度：看得见读了几条、花了多少，关得掉；一次进来太多的先停住问一声；以前收的用户点了才补（知识库第 39 张）。
// 用户点了要读的（补以前的、存到知识库的小窗里勾了的）记在 kb_study_asked，读完一条去掉一条，停下就把剩下的去掉。
extension Library {
    /// 窗口里先不亮出来：真的模型考过（第 17 张）再打开
    static let studyOffered = false
    /// 一次进来超过这么多条，先停住等用户点头
    static let studyMost = 30
    /// 刚存进来的歇这么久再读：一大批正一条条进来时，头几条别先读掉了
    static let studyCalm: TimeInterval = 20
    /// 读一条大约花多少，照最近这么多条算
    private static let studyRecent = 50

    /// 进来太多的那几批，用户点了「开始」的：到这一刻为止存的都能读
    private static let studyAllowed = "knowledge.study.allowed"
    private static let studyWeek = "knowledge.study.week"
    private static let studyPicked = "knowledge.study.picked"
    /// 说一声「读收藏那边动了」用的号：j 开头的是进度，知识库的内容不用跟着重取
    private static let studySign = "j-study"

    func studySaid() { changes.recordKnowledge([Self.studySign]) }

    // MARK: - 一次进来太多

    /// 到哪一刻为止存的能直接读
    func studyAllowed() throws -> Date? { try database.setting(Self.studyAllowed).flatMap(CoreDatabase.date(from:)) }

    /// 试过几回都没读成、等用户点重试的（i 是 items 那一行）
    private static let lost = """
        EXISTS (SELECT 1 FROM kb_stuck h WHERE h.what = '\(SettleStuck.item)' || i.id AND h.seen = i.updated_at AND h.tries > 0 AND h.again_at IS NULL)
        """
    /// 从哪一刻起存的里头，还等着自己读的：点了名要读的、没读成的不算
    static let studyFresh = """
        SELECT COUNT(*) FROM items i WHERE i.saved_at >= ?1 AND i.saved_at > ?2 AND \(unread) AND NOT \(lost)
          AND NOT EXISTS (SELECT 1 FROM kb_study_asked a WHERE a.item = i.id)
        """

    private func studyFresh(_ since: Date, after: Date?) throws -> Int {
        let values = [since, after ?? .distantPast].map { SQLite.Value.text(CoreDatabase.timestamp($0)) }
        return Int(try knowledge.database.rows(Self.studyFresh, values)[0][0].integer ?? 0)
    }

    /// 等着用户点头的几条；没超过的是 0
    func studyHeld(_ since: Date) throws -> Int {
        let count = try studyFresh(since, after: studyAllowed())
        return count > Self.studyMost ? count : 0
    }

    /// 等着自己读的几条、其中停住等用户点头的几条
    func studyLine() throws -> [Int] {
        guard let since = try studySince() else { return [] }
        return [try studyFresh(since, after: nil), try studyHeld(since)]
    }

    // MARK: - 用户点的

    func study(_ act: Knowledge.StudyAct) throws {
        switch act.action {
        case .on: try setStudies(true)
        case .off: try setStudies(false)
        case .start: try database.setSetting(Self.studyAllowed, CoreDatabase.timestamp(now()))
        case .skip: try skipHeld()
        case .fill:
            try needsStudies()
            let pick = Knowledge.StudyOlder.Pick(sources: act.sources ?? [], categories: act.categories ?? [])
            let (from, values) = try olderItems(pick.sources, pick.categories)
            try KnowledgeStore.json(pick).text.map { try database.setSetting(Self.studyPicked, $0) }
            try knowledge.database.execute("INSERT OR IGNORE INTO kb_study_asked (item, at) SELECT i.id, ? \(from)",
                                           [.text(CoreDatabase.timestamp(now()))] + values)
        case .stop: try stopFilling()
        case .read:
            try needsStudies()
            guard let keys = act.keys, !keys.isEmpty else { throw Rejection(status: 400, message: "要写明读哪几条") }
            for key in keys {
                guard let item = try extractItem(key) else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
                try knowledge.database.execute("""
                    INSERT OR IGNORE INTO kb_study_asked (item, at) SELECT i.id, ?2 FROM items i WHERE i.id = ?1 AND \(Self.unread)
                    """, [.integer(item), .text(CoreDatabase.timestamp(now()))])
                // 以前没读成的：点了就再来一回
                try knowledge.database.execute("DELETE FROM kb_stuck WHERE what = ?", [.text(SettleStuck.item + String(item))])
            }
        case .retry: try knowledge.database.execute("DELETE FROM kb_stuck WHERE tries > 0 AND what LIKE '\(SettleStuck.item)%'")
        }
        studySaid()
        settleBell.ring()
    }

    private func needsStudies() throws {
        guard try studySince() != nil else { throw Rejection(status: 409, message: "尚未打开自动读取，请在设置的「知识库」中打开") }
    }

    /// 等着点头的那一批不读了，算作以前收的；点过头、还没读完的接着读
    private func skipHeld() throws {
        guard let since = try studySince() else { return }
        if let allowed = try studyAllowed(), allowed >= since {
            try knowledge.database.execute("""
                INSERT OR IGNORE INTO kb_study_asked (item, at) SELECT i.id, ?1 FROM items i WHERE i.saved_at >= ?2 AND i.saved_at <= ?3 AND \(Self.unread)
                """, [now(), since, allowed].map { .text(CoreDatabase.timestamp($0)) })
        }
        try database.setSetting(Self.studySince, CoreDatabase.timestamp(now()))
    }

    func stopFilling() throws { try knowledge.database.execute("DELETE FROM kb_study_asked") }

    /// 这几条里还没读过的几条；没开是 nil
    func studyUnread(_ items: [Int64]) throws -> Int? {
        guard try studySince() != nil, !items.isEmpty else { return nil }
        let rows = try knowledge.database.rows("SELECT COUNT(*) FROM items i WHERE i.id IN (\(KnowledgeStore.marks(items.count))) AND \(Self.unread)",
                                               items.map(SQLite.Value.integer))
        return rows[0][0].integer.map(Int.init)
    }

    // MARK: - 以前收的

    /// 没读过、能读的（i 是 items 那一行）
    private static let unread = """
        i.trashed_at IS NULL AND i.withheld = 0 AND i.needs_completion = 0 AND NOT EXISTS (SELECT 1 FROM kb_studied s WHERE s.item = i.id)
        """
    /// 单独的图片不认里面的字，读不出什么，不列
    private static let older = "FROM items i WHERE i.saved_at < ? AND i.source != '\(Source.image.id)' AND \(unread)"
        + " AND NOT EXISTS (SELECT 1 FROM kb_study_asked a WHERE a.item = i.id)"

    /// 开着以前存的、还没读过、没排上的；空的来源、分类是都要。回 FROM 往后的半句和它要的几个值
    private func olderItems(_ sources: [String], _ categories: [Int64]) throws -> (from: String, values: [SQLite.Value]) {
        var from = Self.older, values: [SQLite.Value] = [.text(CoreDatabase.timestamp(try studySince() ?? now().addingTimeInterval(1)))]
        if !sources.isEmpty {
            from += " AND i.source IN (\(KnowledgeStore.marks(sources.count)))"
            values += sources.map(SQLite.Value.text)
        }
        if !categories.isEmpty {
            let marks = KnowledgeStore.marks(categories.count)
            from += """
                 AND i.id IN (SELECT ic.item_id FROM item_categories ic JOIN categories c ON c.id = ic.category_id
                   WHERE c.id IN (\(marks)) OR c.parent_id IN (\(marks)))
                """
            values += (categories + categories).map(SQLite.Value.integer)
        }
        return (from, values)
    }

    func studyOlder(_ sources: [String], _ categories: [Int64]) throws -> Knowledge.StudyOlder {
        let chosen = try olderItems(sources, categories), all = try olderItems([], [])
        let count = Int(try knowledge.database.rows("SELECT COUNT(*) \(chosen.from)", chosen.values)[0][0].integer ?? 0)
        let bySource = try knowledge.database.rows("SELECT i.source, COUNT(*) \(all.from) GROUP BY i.source", all.values)
        // 放在子分类里的，也算在它的上一层
        let byCategory = try knowledge.database.rows("""
            SELECT c.id, COUNT(DISTINCT ic.item_id) FROM categories c JOIN categories d ON d.id = c.id OR d.parent_id = c.id
              JOIN item_categories ic ON ic.category_id = d.id WHERE ic.item_id IN (SELECT i.id \(all.from)) GROUP BY c.id ORDER BY c.position, c.id
            """, all.values)
        let counted = bySource.reduce(into: [String: Int]()) { $0[$1[0].text ?? ""] = Int($1[1].integer ?? 0) }
        return .init(count: count, sources: Source.all.compactMap { source in counted[source.id].map { .init(id: source.id, count: $0) } },
                     categories: byCategory.compactMap { row in row[0].integer.map { .init(id: $0, count: Int(row[1].integer ?? 0)) } },
                     picked: try database.setting(Self.studyPicked).flatMap { KnowledgeStore.read(Knowledge.StudyOlder.Pick.self, .text($0)) })
    }

    // MARK: - 读到哪了、花了多少

    static let studyAsked = "SELECT COUNT(*) FROM kb_study_asked a JOIN items i ON i.id = a.item WHERE \(unread) AND NOT \(lost)"
    static let studyFailed = """
        SELECT COUNT(*) FROM kb_stuck h JOIN items i ON i.id = CAST(substr(h.what, 2) AS INTEGER) AND i.updated_at = h.seen
        WHERE h.what > '\(SettleStuck.item)' AND h.what < '\(SettleStuck.item):' AND h.tries > 0 AND h.again_at IS NULL AND i.trashed_at IS NULL
        """

    func studyState() throws -> Knowledge.StudyState {
        let database = knowledge.database, since = try studySince(), now = now()
        func count(_ sql: String, _ values: [SQLite.Value] = []) throws -> Int { Int(try database.rows(sql, values)[0][0].integer ?? 0) }
        func read(from day: Date) throws -> Int {
            try count("SELECT COUNT(*) FROM kb_studied WHERE at >= ? AND outcome != 'skipped'", [.text(CoreDatabase.timestamp(day))])
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: now), month = calendar.dateInterval(of: .month, for: now)?.start ?? today
        let filling = try count(Self.studyAsked), held = try since.map(studyHeld) ?? 0, failed = try count(Self.studyFailed)
        let fresh = try since.map { try studyFresh($0, after: nil) } ?? 0
        let older = try olderItems([], [])
        let spent = try KnowledgeSpending(database).tree(since: LocalTime.day(month, timeZone))
        let week = try self.database.setting(Self.studyWeek).flatMap { KnowledgeStore.read(Knowledge.StudyState.Week.self, .text($0)) }
        return .init(on: since != nil, offered: Self.studyOffered || since != nil, today: try read(from: today), waiting: filling + fresh - held,
                     filling: filling, held: held, failed: failed, older: try count("SELECT COUNT(*) \(older.from)", older.values),
                     month: .init(items: try read(from: month), money: Self.money(spent.cost, spent.worth)), each: try studyEach(),
                     week: week.flatMap { $0.resets > now ? $0 : nil }, stopped: try settleStopped())
    }

    private static func money(_ paid: Int64?, _ worth: Int64?) -> Knowledge.StudyMoney? {
        func dollars(_ millionths: Int64?) -> Double? { millionths.map { Double($0) / 1_000_000 } }
        return paid == nil && worth == nil ? nil : .init(paid: dollars(paid), worth: dollars(worth))
    }

    /// 最近问过 AI 的几条，平均一条多少
    private func studyEach() throws -> Knowledge.StudyMoney? {
        let reports = try knowledge.database.rows("SELECT report FROM kb_studied WHERE outcome != 'skipped' ORDER BY at DESC LIMIT \(Self.studyRecent)")
            .compactMap { KnowledgeStore.read(StudyReport.self, $0[0]) }.filter { ($0.asks ?? 0) > 0 }
        func mean(_ all: [Int64]) -> Int64? { all.isEmpty ? nil : all.reduce(0, +) / Int64(all.count) }
        return Self.money(mean(reports.compactMap(\.cost)), mean(reports.compactMap(\.worth)))
    }

    /// 订阅这一周的额度用到哪了：它每回答一问都说一声，记最近那一回的
    func keepWeek(_ week: AIClient.Reply.Plan.Week?) throws {
        guard let week, let text = try KnowledgeStore.json(Knowledge.StudyState.Week(used: week.used, resets: week.resets)).text else { return }
        try database.setSetting(Self.studyWeek, text)
    }
}
