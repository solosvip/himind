import Foundation

// 「找」排出先后以后，每一样给窗口看的那几个字（工单 知识库 06）。照给的先后；刚没了的跳过。
extension KnowledgeStore {
    func findHits(topics: [String], claims: [String], entries: [String]) throws -> Knowledge.Found {
        .init(topics: try topicHits(topics), claims: try claimHits(claims), entries: try entryHits(entries))
    }

    private func byId(_ table: KnowledgeTable, _ ids: [String], _ filter: String) throws -> [String: OwnedRow] {
        guard !ids.isEmpty else { return [:] }
        let found = try rows(table, "WHERE id IN (\(Self.marks(ids.count))) AND \(filter)", ids.map(SQLite.Value.text))
        return Dictionary(found.compactMap { row in row["id"].map { ($0, row) } }, uniquingKeysWith: { a, _ in a })
    }

    private func topicHits(_ ids: [String]) throws -> [Knowledge.Found.TopicHit] {
        let found = try byId(.nodes, ids, "gone_at IS NULL")
        return try ids.compactMap { id in
            guard let row = found[id] else { return nil }
            return .init(id: id, name: row["name"] ?? "", line: row["line"].flatMap { $0.isEmpty ? nil : $0 },
                         path: try shape.path(to: id).map { .init(id: $0.id, name: $0.name) })
        }
    }

    private func claimHits(_ ids: [String]) throws -> [Knowledge.Found.ClaimHit] {
        let found = try byId(.claims, ids, "gone_at IS NULL")
        let over = try items(found.values.compactMap { $0.row["turned_by"]?.integer })
        return try ids.compactMap { id in
            // 放在好几页上的，写头一处那一页
            guard let row = found[id], let mark = row["mark"].flatMap(Knowledge.Mark.init(rawValue:)),
                  let parent = try database.rows("""
                      SELECT f.parent FROM kb_claims c JOIN kb_places p ON p.id = \(Self.firstPlace) JOIN kb_nodes f ON f.id = p.facet WHERE c.id = ?
                      """, [.text(id)]).first?[0].text,
                  let topic = try shape[parent] else { return nil }
            let struck = try row["state"].flatMap(Knowledge.Past.State.init(rawValue:)).map { state in
                Knowledge.Found.Struck(state: state, until: row["until"], why: row["because"] ?? "", now: try now(insteadOf: row),
                                       over: row.row["turned_by"]?.integer.flatMap { over[$0]?.key })
            }
            return .init(id: id, text: row["text"] ?? "", mark: mark, topic: .init(id: topic.id, name: topic.name), struck: struck)
        }
    }

    /// 换成了、凭哪一句划掉的：那一句后来也换了，就一直找到还算数的
    private func now(insteadOf row: OwnedRow) throws -> Knowledge.Found.Now? {
        var next = row["became"], seen: Set<String> = []
        while let id = next, seen.insert(id).inserted, let there = try byId(.claims, [id], "gone_at IS NULL")[id] {
            if there["state"] == "current" || there["state"] == "unsure" {
                return there["mark"].flatMap(Knowledge.Mark.init(rawValue:)).map { .init(id: id, text: there["text"] ?? "", mark: $0) }
            }
            next = there["became"]
        }
        return nil
    }

    private func entryHits(_ ids: [String]) throws -> [Knowledge.Found.EntryHit] {
        let found = try byId(.entries, ids, "aside_at IS NULL AND removed_at IS NULL")
        let files = try directions.list(), grown = try topics(entries: Array(found.keys))
        return ids.compactMap { id in
            guard let row = found[id] else { return nil }
            return .init(id: id, title: row["title"] ?? "", summary: row["summary"] ?? "", direction: ref(row["direction"], files),
                         topics: grown[id] ?? [])
        }
    }
}
