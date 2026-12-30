import Foundation
import Shared

// 设置「统计」里「知识库」那一组（StatsAPI.Knowledge，知识库第 08 张）。主题、条目、待归类几个和左栏、知识树上写的是同一个数；问 AI 花了多少照账本。
extension KnowledgeStore {
    /// 一次都没拆过是 nil。day 是最近 30 天从哪一天起
    func stats(since day: String) throws -> StatsAPI.Knowledge? {
        let spent = try KnowledgeSpending(database).total(since: day), items = try shape.savedDates().count
        guard spent.asks > 0 || items > 0 else { return nil }
        // 底下有主题的才算「分在几个主干下」
        let trunks = try shape.trunks().map { try shape.topics(under: $0.id).count }.filter { $0 > 0 }
        return .init(topics: trunks.reduce(0, +), trunks: trunks.count, entries: try entryCount(), items: items, waiting: try waitingCount(),
                     asks: spent.asks, recentAsks: spent.recent, sent: spent.sent, got: spent.got, cost: spent.cost.map { Double($0) / 1_000_000 })
    }

    /// 几个条目：移出去的、重拆时放到一边的不算
    func entryCount() throws -> Int {
        Int(try database.rows("SELECT COUNT(*) FROM kb_entries WHERE aside_at IS NULL AND removed_at IS NULL")[0][0].integer ?? 0)
    }

    /// 几项等着归类：没归的几格、没地方放的几摞、可能是同一样的几对
    func waitingCount() throws -> Int {
        let cells = Int(try database.rows("SELECT COUNT(*) FROM kb_waiting WHERE done_at IS NULL AND kind = 'claims'")[0][0].integer ?? 0)
        return try cells + stackCount() + twinPairs().count
    }
}
