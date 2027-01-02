import Foundation
import Shared

// 读：和助手一起整理出来的一页比别的页多的几样——「整理时的选择」、原图、「拿去用」（知识库第 42 张）。
extension KnowledgeStore {
    /// 一起整理过的几回，新的在前。整回撤了的、用户删掉了这份记录的不写；并进来的那一页原来的也算这一页的
    func together(_ topic: String) throws -> [Knowledge.Together]? {
        let rows = try database.rows("""
            WITH RECURSIVE was(id) AS (SELECT ?1 UNION SELECT n.id FROM kb_nodes n JOIN was ON n.gone_to = was.id)
            SELECT k.id, k.at, k.item, CASE WHEN k.picks = '{}' THEN NULL ELSE k.told END, p.makes, k.picked, k.said, k.passed, p.left
            FROM kb_keep_pages p JOIN kb_keeps k ON k.id = p.keep JOIN kb_turns t ON t.id = k.turn
            WHERE p.topic IN (SELECT id FROM was) AND t.undone_at IS NULL AND NOT \(Self.isForgotten) ORDER BY k.id DESC
            """, [.text(topic)])
        let items = try items(rows.compactMap { $0[2].integer })
        let found = rows.compactMap { row -> Knowledge.Together? in
            guard let id = row[0].integer, let item = row[2].integer.flatMap({ items[$0] }) else { return nil }
            let passed = Self.read([String].self, row[7]) ?? [], left = Self.read([KeepTurn.Left].self, row[8]) ?? []
            return .init(turn: "k\(id)", at: Self.date(row[1]), item: item.key, title: item.title, what: row[3].text?.orNil, makes: row[4].text?.orNil,
                         picked: Self.read([Knowledge.Chosen].self, row[5]) ?? [], said: row[6].text?.orNil, passed: passed.isEmpty ? nil : passed,
                         left: left.isEmpty ? nil : left.map { .init(title: $0.title, why: $0.why.orNil) })
        }
        return found.isEmpty ? nil : found
    }

    /// 用户把这份记录（SQL 里叫 k）删掉了；那一回又撤了的不算
    static let isForgotten = "EXISTS (SELECT 1 FROM kb_turns f WHERE f.id = k.dropped_by AND f.undone_at IS NULL)"

    /// 页上带着的原图：列表里的那张小图，有下好的片子的带上它
    func shots(_ json: String?) throws -> [Knowledge.Shot]? {
        guard let ids = Self.read([Int64].self, json.map(SQLite.Value.text)), !ids.isEmpty else { return nil }
        let items = try items(ids), covers = try previews.covers(items.values.compactMap(\.id))
        let found = try ids.compactMap { id -> Knowledge.Shot? in
            guard let item = items[id], let here = item.id, item.state != .deleted, let cover = covers[here] else { return nil }
            let size = cover.size.count == 2 && cover.size.allSatisfy { $0 > 0 } ? cover.size : [4, 3]
            return .init(item: item.key, thumb: cover.url, film: try previews.film(here), width: size[0], height: size[1])
        }
        return found.isEmpty ? nil : found
    }

    /// 「拿去用」那一节不当一节画：摘出来放进「相关资源」，和拆出来的模板一个样子。用户改得认不出的，照旧是一段
    static func handy(_ facets: inout [Knowledge.Facet], _ paragraphs: inout [Knowledge.Paragraph]) -> [Knowledge.Uses]? {
        let homes = Set(facets.filter { $0.name == KnowledgePage.handy }.map(\.id))
        guard !homes.isEmpty else { return nil }
        var rows: [Knowledge.Uses.One] = []
        paragraphs.removeAll { one in
            guard let facet = one.facet, homes.contains(facet), let handed = KnowledgePage.handed(one.text) else { return false }
            rows.append(.init(id: one.id, title: handed.title, summary: handed.note, take: .init(text: handed.text)))
            return true
        }
        let left = Set(paragraphs.compactMap(\.facet))
        facets.removeAll { homes.contains($0.id) && !left.contains($0.id) }
        return rows.isEmpty ? nil : [.init(direction: .init(id: KnowledgePage.handy, name: "模板", icon: "copy"), use: .copy, rows: rows)]
    }
}

extension KnowledgeEditing {
    /// 删掉一回「整理时的选择」：记下是哪一回删的，那一回撤了它就回来（KnowledgeStore.isForgotten）；过三十天真的删（KeepRecords.sweep）
    func forget(_ change: Change) throws {
        guard let keep = change.turn.flatMap({ $0.hasPrefix("k") ? Int64($0.dropFirst()) : nil }) else { throw Rejection(status: 400, message: "没说删哪一回") }
        let found = "SELECT p.topic FROM kb_keep_pages p JOIN kb_keeps k ON k.id = p.keep WHERE k.id = ? AND NOT \(KnowledgeStore.isForgotten)"
        let pages = try database.rows(found, [.integer(keep)]).compactMap { $0[0].text }
        guard !pages.isEmpty else { throw Rejection(status: 404, message: "找不到这份记录，可能已被删除") }
        try database.execute("UPDATE kb_keeps SET dropped_by = ? WHERE id = ?", [.text(turn.id), .integer(keep)])
        for page in pages { turn.touch(try turn.home(of: page)?.id ?? page) }
    }
}
