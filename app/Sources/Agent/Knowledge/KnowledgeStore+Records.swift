import Foundation

// 读：待归类、最近更新。
extension KnowledgeStore {
    /// 等着主干的几格在前，同一根的挨着；别的新放进来的在前
    func waiting(offset: Int, limit: Int) throws -> Knowledge.Waiting {
        let trunks = try rows(.waiting, "WHERE kind = 'trunk' AND done_at IS NULL ORDER BY added_at DESC, id", [])
        let counts = try database.rows("SELECT trunk, COUNT(*) FROM kb_waiting WHERE trunk IS NOT NULL AND done_at IS NULL GROUP BY trunk")
            .reduce(into: [String: Int]()) { if let id = $1[0].text { $0[id] = Int($1[1].integer ?? 0) } }
        let total = try database.rows("SELECT COUNT(*) FROM kb_waiting WHERE kind = 'claims' AND done_at IS NULL")[0][0].integer ?? 0
        let cells = try rows(.waiting, """
            AS w LEFT JOIN (SELECT id AS tid, added_at AS tat FROM kb_waiting) ON tid = w.trunk WHERE kind = 'claims' AND done_at IS NULL
            ORDER BY w.trunk IS NULL, tat DESC, w.trunk, added_at DESC, id LIMIT ? OFFSET ?
            """, [.integer(Int64(limit)), .integer(Int64(offset))])
        let files = try directions.list(), ids = cells.compactMap { $0["id"] }
        let said = Dictionary(grouping: try said(cells: ids, files)) { $0.said.waiting ?? "" }
        let entries = try titles(said.values.flatMap { $0.map(\.entry) }), items = try items(entries.values.map(\.item))
        let first = offset == 0
        return .init(total: Int(total), offset: offset, trunks: trunks.map { row in
            .init(id: row["id"] ?? "", name: row["name"] ?? "", takes: row["takes"] ?? "", excludes: row["excludes"] ?? "", why: row["why"] ?? "",
                  rows: counts[row["id"] ?? ""] ?? 0, addedAt: row.date("added_at"))
        }, stacks: try first ? stacks() : [], twins: try first ? twins() : [], rows: try cells.map { row in
            let claims = (said[row["id"] ?? ""] ?? []).compactMap { one -> Knowledge.Waiting.Sentence? in
                guard let entry = entries[one.entry], let item = items[entry.item] else { return nil }
                return .init(one.said, .init(entry: .init(id: one.entry, title: entry.title), item: item.key))
            }
            let keys = Set(claims.map(\.item))
            let near = try (Self.read([String].self, row.row["near"]) ?? []).compactMap { try around($0) }
            return .init(id: row["id"] ?? "", name: row["name"] ?? "", why: row["why"] ?? "", addedAt: row.date("added_at"),
                         sources: items.values.filter { keys.contains($0.key) }.sorted { ($0.savedAt, $0.key) < ($1.savedAt, $1.key) }, claims: claims,
                             near: near, trunk: row["trunk"])
        })
    }

    private func titles(_ entries: [String]) throws -> [String: (title: String, item: Int64)] {
        var found: [String: (String, Int64)] = [:]
        for chunk in Self.chunks(Array(Set(entries))) {
            for row in try database.rows("SELECT id, title, mine, item FROM kb_entries WHERE id IN (\(Self.marks(chunk.count)))",
                chunk.map(SQLite.Value.text)) {
                if let id = row[0].text, let item = row[3].integer { found[id] = (KnowledgeTable.mine(row[2].text)["title"] ?? row[1].text ?? "", item) }
            }
        }
        return found
    }

    /// 树上的一处和上面几层的名字；并进别处的跟过去
    func place(_ asked: String) throws -> Knowledge.Place? {
        guard let id = try home(asked), let spot = try shape[id] else { return nil }
        return .init(id: spot.id, name: spot.name, path: try shape.path(to: spot.id).map(\.name))
    }

    /// 像树上哪一处，带上它是哪一层
    private func around(_ asked: String) throws -> Knowledge.Waiting.Near? {
        guard let place = try place(asked), let spot = try shape[place.id] else { return nil }
        return .init(place, .init(kind: spot.kind))
    }

    /// 动过树的一回一回，新的在前
    func recent(offset: Int, limit: Int) throws -> Knowledge.Recent {
        let total = try database.rows("SELECT COUNT(*) FROM kb_turns WHERE kind = 'tree'")[0][0].integer ?? 0
        let turns = try database.rows("""
            SELECT seq, id, at, hand, entry, undone_at, item FROM kb_turns WHERE kind = 'tree' ORDER BY seq DESC LIMIT ? OFFSET ?
            """, [.integer(Int64(limit)), .integer(Int64(offset))])
        let entries = try titles(turns.compactMap { $0[4].text }), items = try items(entries.values.map(\.item) + turns.compactMap { $0[6].integer })
        return .init(total: Int(total), offset: offset, rows: try turns.map { row in
            let entry = row[4].text.flatMap { id in entries[id].map { (id: id, title: $0.title, item: $0.item) } }
            let did = try database.rows("SELECT topic, what, text FROM kb_did WHERE turn = ? ORDER BY n", [row[0]])
                .compactMap { step -> Knowledge.Recent.Step? in
                guard let topic = step[0].text, let what = step[1].text.flatMap(Knowledge.Recent.Did.init(rawValue:)),
                    let place = try place(topic) ?? was(topic) else {
                    return nil
                }
                return .init(what: what, topic: place, text: step[2].text ?? "")
            }
            let hand: Knowledge.Hand = row[3].text == Knowledge.Hand.user.rawValue ? .user : .ai
            return .init(id: row[1].text ?? "", at: Self.date(row[2]), by: hand, kind: hand == .ai ? .settle : .edit,
                         item: (entry?.item ?? row[6].integer).flatMap { items[$0] },
                         entry: entry.map { .init(id: $0.id, title: $0.title) }, canUndo: row[5] == .null, undoneAt: row[5] == .null ? nil : Self.date(row[5]),
                             did: did)
        })
    }

    /// 拿掉了的主题：名字和当时的位置还说得出来
    private func was(_ id: String) throws -> Knowledge.Place? {
        guard let row = try rows(.nodes, "WHERE id = ?", [.text(id)]).first else { return nil }
        var path: [String] = [], next = row["parent"]
        while let above = next, path.count < 8, let row = try rows(.nodes, "WHERE id = ?", [.text(above)]).first {
            path.insert(row["name"] ?? "", at: 0)
            next = row["parent"]
        }
        return .init(id: id, name: row["name"] ?? "", path: path)
    }
}
