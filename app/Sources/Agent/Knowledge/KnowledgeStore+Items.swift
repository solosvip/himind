import Foundation

// 收藏那头有动静时，知识库跟着做什么：几条并成一条、彻底删除。
// 重新抓取、换来源、放进最近删除不用管：条目认的是收藏在核心库里那一行，样子每回现看；原文改了，原话等有人看到时再对（KnowledgeStore+Split 的 recheck）。
extension KnowledgeStore {
    /// 一条收藏彻底删掉以后，它拆出来的怎么办
    enum AfterPurge {
        /// 条目和树都留着，来历写「原文已删」（建表时的触发器把作者、标题、网址留下来）
        case keep
        /// 条目移出知识库；树上靠它撑着的话照旧留着，写「已移出知识库」
        case remove
    }

    /// 先照留着写，用户定了要换，改这一个字就行
    static let afterPurge = AfterPurge.keep

    /// 这几条收藏就要彻底删掉了（ItemTrash.delete 之前叫）
    func purging(_ items: [Int64], _ rule: AfterPurge = afterPurge, at: Date) throws {
        guard rule == .remove else { return }
        for chunk in Self.chunks(items) {
            let entries = try database.rows("""
                SELECT e.id FROM kb_entries e JOIN kb_items k ON k.id = e.item
                WHERE k.item_id IN (\(Self.marks(chunk.count))) AND e.removed_at IS NULL ORDER BY e.made_at, e.id
                """, chunk.map(SQLite.Value.integer)).compactMap { $0[0].text }
            guard !entries.isEmpty else { continue }
            _ = try turn(.user, at: at) { turn in for entry in entries { _ = try KnowledgeEditing(turn).run(.init(op: .remove, id: entry)) } }
        }
    }

    /// 两条收藏并成一条（CoreDatabase.refresh：补全时才知道是同一段对话）：other 拆出来的算 item 的。在 other 那一行删掉之前叫
    func merge(_ other: Int64, into item: Int64) throws {
        guard let from = try enrolled(other) else { return }
        defer { shape.reset() }
        guard let to = try enrolled(item) else {
            try database.execute("UPDATE kb_items SET item_id = ?, checked = NULL, filed = NULL WHERE id = ?", [.integer(item), .integer(from)])
            return
        }
        try database.execute("UPDATE kb_entries SET item = ? WHERE item = ?", [.integer(to), .integer(from)])
        // 同一个方向两条都拆过的，留着并进去的那条自己的
        try database.execute("UPDATE OR IGNORE kb_splits SET item = ? WHERE item = ?", [.integer(to), .integer(from)])
        try database.execute("DELETE FROM kb_items WHERE id = ?", [.integer(from)])
        try database.execute("UPDATE kb_items SET checked = NULL, filed = NULL WHERE id = ?", [.integer(to)])
    }
}
