import Foundation

// 知识库问 AI 花了多少的账本（核心库 kb_spent，知识库第 08 张）：一天、哪种活、哪个模型一行，只往上加。
// 每一件「拆」自己也记着花了多少（ExtractReport），拿它们加不出一共多少：同一条收藏重拆就从头记，收藏彻底删了那一件也没了。设置「统计」照这本账数。
struct KnowledgeSpending {
    enum Work: String {
        /// 拆，设置里的试跑也算
        case split
        /// 归进知识树、查证、写正文
        case settle
        /// 存进来的一条，自己读一遍
        case study
    }

    /// 一共问了几回、其中最近几天几回，发出去和收回来各多少字，接口报了多少钱（一美元的百万分之几；一回都没报过是 nil）
    struct Total: Equatable {
        var asks = 0
        var recent = 0
        var sent = 0
        var got = 0
        var cost: Int64?
        /// 用订阅里的额度问的，照接口价折合多少；没有真收钱，不和 cost 加在一起
        var worth: Int64?
    }

    private let database: SQLite

    init(_ database: SQLite) { self.database = database }

    /// day 是资料库时区里的哪一天（2026-12-24）
    func add(_ spent: ExtractSpent, _ work: Work, model: String, on day: String) throws {
        guard spent.asks > 0 else { return }
        // 这回没报花了多少的，原来记着的不动
        try database.execute("""
            INSERT INTO kb_spent (day, work, model, asks, sent, got, cost, worth) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT (day, work, model) DO UPDATE SET asks = asks + excluded.asks, sent = sent + excluded.sent, got = got + excluded.got,
              cost = CASE WHEN excluded.cost IS NULL THEN cost ELSE COALESCE(cost, 0) + excluded.cost END,
              worth = CASE WHEN excluded.worth IS NULL THEN worth ELSE COALESCE(worth, 0) + excluded.worth END
            """, [.text(day), .text(work.rawValue), .text(model), .integer(Int64(spent.asks)), .integer(Int64(spent.sent)), .integer(Int64(spent.got)),
                  spent.cost.map(SQLite.Value.integer) ?? .null, spent.worth.map(SQLite.Value.integer) ?? .null])
    }

    /// recent 从 day 那一天数起。一天最多几行，记十年也只有几千行，整本加一遍就行
    func total(since day: String) throws -> Total {
        let row = try database.rows("SELECT SUM(asks), SUM(CASE WHEN day >= ? THEN asks ELSE 0 END), SUM(sent), SUM(got), SUM(cost) FROM kb_spent",
                                    [.text(day)])[0]
        let count = { (at: Int) in Int(row[at].integer ?? 0) }
        return Total(asks: count(0), recent: count(1), sent: count(2), got: count(3), cost: row[4].integer)
    }

    /// 写进知识树这件活从 day 那一天起花了多少：读收藏、写最上面那几样都算，拆条目的不算
    func tree(since day: String) throws -> (cost: Int64?, worth: Int64?) {
        let row = try database.rows("""
            SELECT SUM(cost), SUM(worth) FROM kb_spent WHERE day >= ? AND work IN ('\(Work.study.rawValue)', '\(Work.settle.rawValue)')
            """, [.text(day)])[0]
        return (row[0].integer, row[1].integer)
    }
}

extension Library {
    /// 记一笔。和记在那一件上的放在同一次存盘里：一样存成了、另一样没存成，数就对不上了
    func knowledgeSpent(_ spent: ExtractSpent, _ work: KnowledgeSpending.Work, model: String) throws {
        try KnowledgeSpending(knowledge.database).add(spent, work, model: model, on: LocalTime.day(now(), timeZone))
        try keepWeek(spent.week)
    }
}
