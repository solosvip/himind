import Foundation

/// 树有没有断：不管怎么改、怎么退，这几条都得成立。退回以后查一遍，断了就整回不退；检查里每乱改一下也查一遍。
enum KnowledgeCheck {
    /// 一句说法（c）没有依据：没有出处、没上网查过，又不是写明了 AI 自己补的
    static let baseless = "(c.own IS NULL AND c.checked = '[]' AND NOT EXISTS (SELECT 1 FROM kb_sources WHERE claim = c.id))"

    private static let rules: [(what: String, sql: String)] = [
        ("上一层不在树上", """
            SELECT n.id FROM kb_nodes n LEFT JOIN kb_nodes u ON u.id = n.parent WHERE n.gone_at IS NULL
              AND CASE WHEN n.kind = 'trunk' THEN n.parent IS NOT NULL WHEN n.kind = 'topic' AND n.parent IS NULL THEN 0
                ELSE u.id IS NULL OR u.gone_at IS NOT NULL END
            """),
        ("放错了层", """
            SELECT n.id FROM kb_nodes n JOIN kb_nodes u ON u.id = n.parent WHERE n.gone_at IS NULL AND NOT CASE n.kind
              WHEN 'branch' THEN u.kind = 'trunk' WHEN 'twig' THEN u.kind = 'branch' WHEN 'topic' THEN u.kind != 'facet'
              WHEN 'facet' THEN u.kind = 'topic' ELSE 0 END
            """),
        ("主题绕着圈挂", """
            WITH RECURSIVE up(id, above, far) AS (
              SELECT n.id, n.parent, 0 FROM kb_nodes n JOIN kb_nodes u ON u.id = n.parent AND u.kind = 'topic' WHERE n.gone_at IS NULL AND n.kind = 'topic'
              UNION ALL SELECT up.id, n.parent, up.far + 1 FROM up JOIN kb_nodes n ON n.id = up.above WHERE n.parent IS NOT NULL AND up.far < 40
            ) SELECT DISTINCT id FROM up WHERE far = 40
            """),
        ("说法没落在哪一面里", """
            SELECT c.id FROM kb_claims c WHERE c.gone_at IS NULL AND NOT EXISTS (SELECT 1 FROM kb_places WHERE claim = c.id AND gone_at IS NULL)
            """),
        ("说法放在一处不在的地方", """
            SELECT p.id FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL JOIN kb_nodes f ON f.id = p.facet
              WHERE p.gone_at IS NULL AND (f.gone_at IS NOT NULL OR f.kind != 'facet')
            """),
        ("一句说法在一页上放了两处", """
            SELECT p.claim FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL JOIN kb_nodes f ON f.id = p.facet
              WHERE p.gone_at IS NULL GROUP BY p.claim, f.parent HAVING COUNT(*) > 1
            """),
        ("说法没有依据", "SELECT id FROM kb_claims c WHERE gone_at IS NULL AND \(baseless)"),
        ("出处和条目里写的对不上", """
            SELECT o.id FROM kb_sources o JOIN kb_sayings s ON s.id = o.saying JOIN kb_entries e ON e.id = s.entry
              WHERE o.item != e.item OR o.text != s.text OR o.quotes != s.quotes OR o.origin IS NOT s.origin OR o.who IS NOT s.who
            """),
        ("条目里的一句说长到树上了，树上没有", """
            SELECT s.id FROM kb_sayings s WHERE s.state = 'settled'
              AND NOT EXISTS (SELECT 1 FROM kb_sources o JOIN kb_claims c ON c.id = o.claim WHERE o.saying = s.id AND c.gone_at IS NULL)
            """),
        ("树上有它，条目里没记", """
            SELECT s.id FROM kb_sources o JOIN kb_claims c ON c.id = o.claim JOIN kb_sayings s ON s.id = o.saying
              WHERE c.gone_at IS NULL AND s.state != 'settled'
            """),
        ("说在待归类，待归类里没有", """
            SELECT s.id FROM kb_sayings s LEFT JOIN kb_waiting w ON w.id = s.waiting WHERE s.state = 'waiting' AND (w.id IS NULL OR w.done_at IS NOT NULL)
            """),
        ("待归类里有一格是空的", "SELECT id FROM kb_waiting w WHERE kind = 'claims' AND done_at IS NULL AND NOT EXISTS (SELECT 1 FROM kb_sayings WHERE waiting = w.id)"),
        ("想添的主干没有等着它的", """
            SELECT id FROM kb_waiting t WHERE kind = 'trunk' AND done_at IS NULL
              AND NOT EXISTS (SELECT 1 FROM kb_waiting WHERE trunk = t.id AND done_at IS NULL)
            """),
        ("等着一根已经定了的主干", "SELECT w.id FROM kb_waiting w JOIN kb_waiting t ON t.id = w.trunk WHERE w.done_at IS NULL AND t.done_at IS NOT NULL"),
        ("段落没有着落", """
            SELECT p.id FROM kb_paragraphs p JOIN kb_nodes t ON t.id = p.topic LEFT JOIN kb_nodes f ON f.id = p.facet WHERE p.gone_at IS NULL
              AND (t.gone_at IS NOT NULL OR t.kind != 'topic' OR (p.facet IS NOT NULL AND (f.parent != p.topic OR f.gone_at IS NOT NULL)))
            """),
        ("还缺的没有着落", """
            SELECT g.id FROM kb_gaps g JOIN kb_nodes t ON t.id = g.topic
              WHERE t.gone_at IS NOT NULL AND g.filled_at IS NULL AND t.gone_to IS NOT NULL
            """),
        ("相关连着不在的主题", """
            SELECT r.a || '/' || r.b FROM kb_related r JOIN kb_nodes a ON a.id = r.a JOIN kb_nodes b ON b.id = r.b
              WHERE r.a >= r.b OR ((a.gone_at IS NOT NULL OR b.gone_at IS NOT NULL) AND (a.gone_to IS NOT NULL OR b.gone_to IS NOT NULL))
            """),
        ("并进了一处不存在的", """
            SELECT n.id FROM kb_nodes n LEFT JOIN kb_nodes t ON t.id = n.gone_to WHERE n.gone_to IS NOT NULL AND (t.id IS NULL OR n.gone_at IS NULL)
            """),
    ]

    /// 哪几条不成立，各是哪几个号
    static func problems(_ database: SQLite) throws -> [String] {
        try rules.compactMap { rule in
            let found = try database.rows(rule.sql + " LIMIT 5").compactMap { $0[0].text }
            return found.isEmpty ? nil : rule.what + "：" + found.joined(separator: "、")
        }
    }
}
