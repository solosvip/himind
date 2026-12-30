import Foundation

/// 退回「放上树」：那一页回到待归类，后来才归在它下面的几页留在树上，去它原来在的那一处（和删掉它时一样）。
/// 放上树那会儿就在它下面的，照旧跟着它走（待定 286）。
extension KnowledgeUndo {
    /// 退以前：这一回动过的主题，现在各挂在哪下面
    func perches() throws -> [String: String] {
        try changes.reduce(into: [:]) { found, change in
            guard change.spot.table == .nodes, let row = try turn.row(.nodes, key: change.spot.key), row["kind"]?.text == Level.topic.rawValue,
                  row["gone_at"] ?? .null == .null, let above = row["parent"]?.text else { return }
            found[change.spot.key[0]] = above
        }
    }

    /// 退完以后：下了树的几页，后来归在它们下面的提上去。放它的那一处是这一回才添的、跟着没了的，各回自己以前在的地方；以前也不在树上的，跟着它走
    func stayUp(_ was: [String: String]) throws {
        let fresh = Set(changes.filter { $0.spot.table == .nodes && $0.before == nil }.map { $0.spot.key[0] })
        func off(_ id: String) throws -> Bool { try turn.row(.nodes, id).map { $0["parent"] ?? .null == .null } ?? true }
        for (page, above) in was.sorted(by: { $0.key < $1.key }) where try off(page) {
            var above = above
            while let next = was[above], try off(above) { above = next }
            let roof = try !fresh.contains(above) && isOnTree(above) ? above : nil
            var under = [page]
            while let one = under.popLast() {
                for child in try turn.children(of: one, .topic) {
                    if let from = try cameLater(child.id, under: one), let place = try roof ?? stillThere(from) { try turn.hang(child.id, under: place) } else {
                        under.append(child.id)
                    }
                }
            }
        }
    }

    private func stillThere(_ above: String) throws -> String? {
        guard let home = try turn.home(of: above)?.id, try isOnTree(home) else { return nil }
        return home
    }

    private func isOnTree(_ id: String) throws -> Bool {
        var next: String? = id
        for _ in 0..<50 {
            guard let at = next, let row = try turn.row(.nodes, at), row["gone_at"] ?? .null == .null else { return false }
            if row["kind"]?.text == Level.trunk.rawValue { return true }
            next = row["parent"]?.text
        }
        return false
    }

    /// 要退的那一回以后才归到 above 下面的：回它以前挂在哪（那时还没有它、没上树的是空的）。那会儿就在它下面的是 nil
    private func cameLater(_ page: String, under above: String) throws -> String? {
        guard let first = try database.rows("""
            SELECT before IS NULL, json_extract(before, '$.parent') FROM kb_changes
            WHERE turn > ? AND turn != ? AND tab = 'kb_nodes' AND key = ? AND (before IS NULL OR json_type(before, '$.parent') IS NOT NULL)
            ORDER BY turn, n LIMIT 1
            """, [.integer(seq), .integer(turn.seq), .text(page)]).first, first[0].integer == 1 || first[1].text != above else { return nil }
        return first[1].text ?? ""
    }
}
