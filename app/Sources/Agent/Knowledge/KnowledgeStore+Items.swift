import Foundation

// 收藏那头有动静时，知识库跟着做什么。只有「几条并成一条」要动手：
// 重新抓取、换来源、放进最近删除，条目认的是收藏在核心库里那一行，样子每回现看；原文改了，原话等有人看到时再对（KnowledgeStore+Split 的 recheck）。
// 彻底删除不动条目、不动树上的话（用户 2026-12-23 定）：建表时的触发器把作者、标题、网址留下来，来历写「原文已删」，点不回去。
extension KnowledgeStore {
    /// 两条收藏并成一条（CoreDatabase.refresh：补全时才知道是同一段对话）：other 拆出来的算 item 的。在 other 那一行删掉之前叫
    func merge(_ other: Int64, into item: Int64) throws {
        guard let from = try enrolled(other) else { return }
        defer { shape.reset() }
        guard let to = try enrolled(item) else {
            try database.execute("UPDATE kb_items SET item_id = ?, checked = NULL, filed = NULL WHERE id = ?", [.integer(item), .integer(from)])
            return
        }
        try database.execute("UPDATE kb_entries SET item = ? WHERE item = ?", [.integer(to), .integer(from)])
        try database.execute("UPDATE kb_sources SET item = ? WHERE item = ?", [.integer(to), .integer(from)])
        try database.execute("UPDATE kb_aliases SET item = ? WHERE item = ?", [.integer(to), .integer(from)])
        try database.execute("UPDATE kb_turns SET item = ? WHERE item = ?", [.integer(to), .integer(from)])
        try database.execute("UPDATE kb_claims SET turned_by = ? WHERE turned_by = ?", [.integer(to), .integer(from)])
        try database.execute("UPDATE kb_keeps SET item = ? WHERE item = ?", [.integer(to), .integer(from)])
        for row in try database.rows("SELECT id, shots FROM kb_nodes WHERE shots IS NOT NULL") {
            guard let id = row[0].text, let shots = Self.read([Int64].self, row[1]), shots.contains(from) else { continue }
            var had: Set<Int64> = []
            let moved = shots.map { $0 == from ? to : $0 }.filter { had.insert($0).inserted }
            try database.execute("UPDATE kb_nodes SET shots = ? WHERE id = ?", [try Self.json(moved), .text(id)])
        }
        // 同一个方向两条都拆过的，留着并进去的那条自己的
        try database.execute("UPDATE OR IGNORE kb_splits SET item = ? WHERE item = ?", [.integer(to), .integer(from)])
        try database.execute("DELETE FROM kb_items WHERE id = ?", [.integer(from)])
        try database.execute("UPDATE kb_items SET checked = NULL, filed = NULL WHERE id = ?", [.integer(to)])
    }
}
