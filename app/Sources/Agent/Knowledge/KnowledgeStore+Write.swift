import Foundation

// 写正文：哪几个主题、主题里哪几面等着写；退回一回时，照着它写的正文怎么跟着退。
extension KnowledgeStore {
    /// 这一页是和助手聊着写成的：只在聊的时候改，别的都不来重写它
    static func isTalked(_ topic: String) -> String { "EXISTS (SELECT 1 FROM kb_keep_pages h WHERE h.topic = \(topic))" }

    /// 一面（f）等不等着写：AI 那一段记着要重写，或者有说法还没轮到写。用户把 AI 那一段删了的不再写（KnowledgeSettling.write 也不收）
    private static let waits = """
        NOT \(isTalked("f.parent"))
        AND (EXISTS (SELECT 1 FROM kb_paragraphs WHERE facet = f.id AND +stale = 1 AND gone_at IS NULL AND json_extract(mine, '$.text') IS NULL)
          OR (EXISTS (SELECT 1 FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
                WHERE p.facet = f.id AND p.unused IS NULL AND p.gone_at IS NULL)
            AND (NOT EXISTS (SELECT 1 FROM kb_paragraphs WHERE facet = f.id AND text != '' AND json_extract(mine, '$.place') IS NOT NULL)
              OR EXISTS (SELECT 1 FROM kb_paragraphs WHERE facet = f.id AND text != '' AND gone_at IS NULL AND json_extract(mine, '$.text') IS NULL))))
        """

    /// 一个主题（t）等不等着写
    static let unwritten = """
        t.gone_at IS NULL AND t.id IN (
            SELECT topic FROM kb_paragraphs WHERE stale = 1
            UNION SELECT n.parent FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL JOIN kb_nodes n ON n.id = p.facet
              WHERE p.unused IS NULL AND p.gone_at IS NULL)
          AND EXISTS (SELECT 1 FROM kb_nodes f WHERE f.parent = t.id AND f.gone_at IS NULL AND \(waits))
        """
    /// 等着写的主题，先动的在前
    static let unwrittenTopics = "SELECT t.id FROM kb_nodes t WHERE \(unwritten) ORDER BY t.updated_at, t.id LIMIT ?"
    /// 现在能写的主题，等得久的在前：从上回写过以后头一回动它算起，一直有新的归进来也不会一直往后排。没写成、先放着的不在里面。
    /// 两个参数：现在几点、最多几个
    static let nextTopics = """
        SELECT t.id, COALESCE((
            SELECT MIN(k.at) FROM kb_did d JOIN kb_turns k ON k.seq = d.turn
            WHERE d.topic = t.id AND k.undone_at IS NULL AND k.kind != 'write' AND d.turn > COALESCE((
              SELECT MAX(w.seq) FROM kb_did x JOIN kb_turns w ON w.seq = x.turn WHERE x.topic = t.id AND w.kind = 'write' AND w.undone_at IS NULL), 0)
          ), t.updated_at) AS since
        FROM kb_nodes t WHERE \(unwritten) AND NOT \(SettleStuck.held("t")) ORDER BY since, t.id LIMIT ?
        """
    /// 一个主题里等着写的几面
    static let unwrittenFacets = "SELECT f.id FROM kb_nodes f WHERE f.parent = ? AND f.gone_at IS NULL AND \(waits)"

    func unwritten(limit: Int) throws -> [String] {
        try database.rows(Self.unwrittenTopics, [.integer(Int64(limit))]).compactMap { $0[0].text }
    }

    func unwritten(in topic: String) throws -> Set<String> {
        Set(try database.rows(Self.unwrittenFacets, [.text(topic)]).compactMap { $0[0].text })
    }

    /// AI 写的几段原样：显示给用户的那份，拿掉了的说法的记号已经去掉了，写的时候要知道哪一句没了依据
    func bodies(of topic: String) throws -> [String: String] {
        try database.rows("SELECT id, text FROM kb_paragraphs WHERE topic = ? AND gone_at IS NULL AND text != ''", [.text(topic)])
            .reduce(into: [:]) { if let id = $1[0].text { $0[id] = $1[1].text } }
    }

    // MARK: - 退回时

    /// 一个主题后来又有过哪几回
    static let laterTurns = """
        SELECT DISTINCT t.seq, t.kind FROM kb_did d JOIN kb_turns t ON t.seq = d.turn WHERE d.topic = ? AND d.turn > ? AND t.undone_at IS NULL
        """

    /// 退一回，照着它写的正文一起退：它动过说法的主题，后来只写过正文、没再来别的，正文退回原来的样子，不用再问一回 AI。
    /// 后来又动过别的，正文留着现在的，退完照剩下的说法重写。新的先退
    func writings(after seq: Int64, _ changes: [KnowledgeUndo.Change]) throws -> [Int64] {
        var found: Set<Int64> = []
        for topic in try pages(of: changes) {
            let later = try database.rows(Self.laterTurns, [.text(topic), .integer(seq)])
            if later.allSatisfy({ $0[1].text == "write" }) { found.formUnion(later.compactMap { $0[0].integer }) }
        }
        return found.sorted(by: >)
    }

    /// 一回动了哪几个主题的说法：正文是照说法写的。只多了一处来源、只换了先后、只写了原来那句差在哪的不算
    private func pages(of changes: [KnowledgeUndo.Change]) throws -> Set<String> {
        let quiet: Set<String> = ["updated_at", "checked", "why"]
        var facets: Set<String> = [], topics: Set<String> = []
        func add(_ asked: String, _ id: String) throws { for row in try database.rows(asked, [.text(id)]) { row[0].text.map { _ = facets.insert($0) } } }
        for change in changes {
            let id = change.spot.key[0], whole = change.before == nil || change.after == nil, columns = Set(change.before?.keys.map { $0 } ?? [])
            switch change.spot.table {
            case .claims where whole || !columns.isSubset(of: quiet):
                try add("SELECT facet FROM kb_places WHERE claim = ? AND gone_at IS NULL", id)
            case .places where whole || !columns.isSubset(of: KnowledgeTable.places.quiet):
                change.before?["facet"]?.text.map { _ = facets.insert($0) }
                try add("SELECT facet FROM kb_places WHERE id = ?", id)
            case .sources where whole || !columns.isSubset(of: KnowledgeTable.sources.quiet):
                try add("""
                    SELECT p.facet FROM kb_sources o JOIN kb_places p ON p.claim = o.claim AND p.gone_at IS NULL WHERE o.id = ? AND o.relation != 'same'
                    """, id)
            case .nodes where KnowledgeID.kind(of: id) == .facet && (whole || !columns.isDisjoint(with: ["parent", "gone_at"])):
                facets.insert(id)
                change.before?["parent"]?.text.map { _ = topics.insert($0) }
            default: continue
            }
        }
        for facet in facets { try rows(.nodes, "WHERE id = ?", [.text(facet)]).first?["parent"].map { _ = topics.insert($0) } }
        return topics
    }
}
