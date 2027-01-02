import Foundation

// 一页最上面的「结论」「常见误解」这几样什么时候写、拿什么写（知识库第 35 张）。正文是照表排的一行一件事，来了新的页上当场就有，不等这一步。
// 开着「存进来就读」时才写。没有另存队伍，现查：够了条数还没写过的；写过以后，它引的一句变了的马上写，别的变了一天最多写一回。
// 页上有一句被指出说错了的，不等够条数：听人说的、后来知道不对的，要写进「常见误解」，多半就在没几条的页上（第 17 张）。
extension Library {
    /// 还能算数的一句（kb_claims 里叫 c）放在 t 这一页上的有几句
    private static let count = """
        (SELECT COUNT(*) FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL
          JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL AND c.state IN ('current', 'unsure') WHERE f.parent = t.id AND f.gone_at IS NULL)
        """
    /// t 这一页上有一句说错了的：来了新的才知道它不对，或者标着「有误」
    private static let wrong = """
        EXISTS (SELECT 1 FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
          WHERE f.parent = t.id AND f.gone_at IS NULL AND (c.state = 'wrong' OR COALESCE(json_extract(c.mine, '$.mark'), c.mark) = 'wrong'))
        """
    /// 几节里 AI 写的一段段正文；「结论」「常见误解」等着重写的
    private static let prose = "SELECT g.topic FROM kb_paragraphs g JOIN kb_nodes f ON f.id = g.facet WHERE \(KnowledgeTurn.prose)"
    private static let stale = """
        SELECT g.topic FROM kb_paragraphs g JOIN kb_nodes f ON f.id = g.facet AND f.name IN ('\(KnowledgePage.verdict)', '\(KnowledgePage.myths)')
        WHERE g.stale = 1 AND g.gone_at IS NULL AND json_extract(g.mine, '$.text') IS NULL AND \(KnowledgeStore.isSection)
        """
    /// 该写最上面那几样的一页。三个参数：现在几点（先放着的不算）、一天以前、够几句
    static let topQueue = """
        SELECT t.id FROM kb_nodes t LEFT JOIN kb_tops k ON k.topic = t.id
        WHERE t.kind = 'topic' AND t.gone_at IS NULL AND NOT \(KnowledgeStore.isTalked("t.id")) AND NOT \(SettleStuck.held("t.id", "t.updated_at", "?1")) AND (
          t.id IN (\(stale))
          OR (k.topic IS NULL OR (t.updated_at > k.at AND k.at <= ?2))
            AND \(count) >= CASE WHEN k.verdict = 1 OR \(wrong) THEN 1 WHEN k.topic IS NULL THEN ?3 ELSE k.claims * \(TopQuestion.grown) END
            AND t.id NOT IN (\(prose)))
        ORDER BY t.id IN (\(stale)) DESC, t.updated_at, t.id LIMIT 1
        """
    /// 老页：几节里有一段段的正文等着重写，或者有句子等着写进去。开着「存进来就读」不再写成正文，换成一行一件事
    static let layOutQueue = """
        SELECT x.topic FROM (\(prose) AND g.stale = 1) x WHERE NOT \(KnowledgeStore.isTalked("x.topic")) UNION
          SELECT f.parent FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL JOIN kb_nodes f ON f.id = p.facet AND f.gone_at IS NULL
            JOIN kb_nodes t ON t.id = f.parent AND t.gone_at IS NULL WHERE p.unused IS NULL AND p.gone_at IS NULL
              AND NOT \(KnowledgeStore.isTalked("t.id"))
        LIMIT 1
        """

    func nextToLayOut() throws -> String? { try knowledge.database.rows(Self.layOutQueue).first?[0].text }

    /// 不问 AI，换一下排法
    func layOut(_ topic: String) throws {
        _ = try knowledge.settle(.init(entry: nil, model: "", ops: [.init(op: .rows, topic: topic)]), at: now())
    }

    func nextTop() throws -> String? {
        let now = now()
        return try knowledge.database.rows(Self.topQueue, [
            .text(CoreDatabase.timestamp(now)), .text(CoreDatabase.timestamp(now.addingTimeInterval(-86_400))), .integer(Int64(TopQuestion.least)),
        ]).first?[0].text
    }

    /// 写它要看的
    func pageForTop(_ topic: String) throws -> TopQuestion.Page {
        let page = try knowledgeTopic(topic), bodies = try knowledge.bodies(of: page.id), sections = try knowledge.sections(of: page.id)
        let here = Set(page.claims.map(\.id)), items = Dictionary(page.sources.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var asked = TopQuestion.Page(id: page.id, name: page.name, place: (page.path + (page.above ?? [])).map(\.name).joined(separator: " › "),
                                     what: page.line ?? "", voices: page.voices)
        asked.facets = page.facets.filter { sections[$0.id] == nil }.map { facet in
            .init(id: facet.id, name: facet.name, line: facet.line, rows: page.claims.filter { $0.facet == facet.id }.map { Self.row($0, items, timeZone) })
        }.filter { !$0.rows.isEmpty }
        asked.struck = (page.past ?? []).prefix(30).map { one in
            .init(text: one.text, isWrong: one.state == .wrong, why: one.why, became: one.became.flatMap { here.contains($0) ? $0 : nil })
        }
        asked.gaps = page.gaps.map { .init(id: $0.id, text: $0.text) }
        asked.verdict = try knowledge.section(KnowledgePage.verdict, in: page, bodies)
        asked.myths = try knowledge.section(KnowledgePage.myths, in: page, bodies)
        // 从没写过、上回判过用不着的，这一回要给个准话
        if asked.verdict?.text.isEmpty == true { asked.verdict?.state = .must }
        asked.hasProse = page.paragraphs.contains { $0.by == .ai && $0.facet.map { sections[$0] == nil } ?? false }
        return asked
    }

    private static func row(_ claim: Knowledge.Claim, _ items: [String: Knowledge.Item], _ zone: TimeZone) -> TopQuestion.Row {
        let direct = claim.supports.filter { $0.relation == .same }, supports = direct.isEmpty ? claim.supports : direct
        func some(_ all: [String?]) -> [String] { all.compactMap { $0 }.reduce(into: []) { if !$1.isEmpty, !$0.contains($1), $0.count < 3 { $0.append($1) } } }
        return .init(id: claim.id, label: claim.label, short: claim.short, text: claim.text, holds: claim.holds, since: claim.since, doubt: claim.doubt,
                     mark: claim.mark, why: claim.why, spots: KnowledgeWording.isHazy(claim.why) ? Set(direct.map(\.item)).count : nil,
                     who: some(supports.map { Speaker.name(($0.from == .relayed ? $0.who : nil) ?? items[$0.item]?.author ?? "") }),
                     day: supports.first.flatMap { items[$0.item]?.publishedAt }.map { LocalTime.day($0, zone) }, stakes: some(claim.supports.map(\.stake)),
                     needsName: (claim.label == nil || claim.short == nil) && !claim.editedFields.contains("text"))
    }

    enum KeptTop { case kept, moved, refused }

    /// 写好的存回去。moved：问的这会儿那一页动过，没存。refused：存是存了，等着重写的那一节还在等（用户刚动过它），
    /// 不当作写好了，不然会一遍遍地问。有一节没写成的不记写过，照「没成的」过一会儿再来
    func finishTop(_ result: Topper.Result, asked page: TopQuestion.Page) throws -> KeptTop {
        guard (try? pageForTop(page.id)) == page else { return .moved }
        let at = now()
        // settle 自己是一整笔，外面不能再套一层
        if !result.steps.isEmpty { _ = try knowledge.settle(.init(entry: nil, model: result.model, ops: result.steps), at: at) }
        if result.failed.isEmpty {
            try knowledge.database.execute("INSERT OR REPLACE INTO kb_tops (topic, at, verdict, claims) VALUES (?, ?, ?, ?)", [
                .text(page.id), .text(CoreDatabase.timestamp(at)), .integer(result.hasVerdict ? 1 : 0), .integer(Int64(page.rows.count)),
            ])
        }
        return try knowledge.database.rows("SELECT 1 WHERE ? IN (\(Self.stale))", [.text(page.id)]).isEmpty ? .kept : .refused
    }
}
