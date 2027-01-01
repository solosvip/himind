import Foundation

// 主题页上的「结论」「常见误解」「有争议」三节（知识库第 12、32 张）：讲的是各个方面里的说法，自己一句都没有，所以不算一个方面。
// 「拿去用」（知识库第 42 张）也是：装着一份能直接发给别人、发给 AI 的，页上画在「相关资源」里。
// 认的是 AI 起的那个名字，用户改了名还是它；里头装着说法的，就是普通的一面。
extension KnowledgePage {
    static let verdict = "结论", myths = "常见误解", clashes = "有争议", handy = "拿去用"
    static let sections = [verdict, myths, clashes, handy]
    /// 早先开头写的是它，现在不写了：重写到那一页时收掉
    static let old = "要点"
}

extension KnowledgeStore {
    /// 一面（SQL 里叫 f）是不是这样的一节：树上数几面、挑哪几面放说法，都不算它
    static let isSection = """
        (f.name IN (\((KnowledgePage.sections + [KnowledgePage.old]).map { "'\($0)'" }.joined(separator: ", ")))
          AND NOT EXISTS (SELECT 1 FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL WHERE p.facet = f.id AND p.gone_at IS NULL))
        """

    /// 一页上是这样的一节的几面：号 → 叫什么
    func sections(of topic: String) throws -> [String: String] {
        try database.rows("SELECT id, name FROM kb_nodes f WHERE parent = ? AND kind = 'facet' AND gone_at IS NULL AND \(Self.isSection)", [.text(topic)])
            .reduce(into: [:]) { if let id = $1[0].text { $0[id] = $1[1].text } }
    }

    /// 一节现在怎么样。用户改过、删过的不再写，是 nil；用户拿这个名字叫了别的一面，也是
    func section(_ name: String, in page: Knowledge.Topic, _ bodies: [String: String]) throws -> WriteQuestion.Section? {
        let there = try database.rows("""
            SELECT f.id, f.gone_at, \(Self.isSection) FROM kb_nodes f
            WHERE f.parent = ? AND f.kind = 'facet' AND f.name = ? ORDER BY f.gone_at IS NOT NULL LIMIT 1
            """, [.text(page.id), .text(name)]).first
        guard !page.facets.contains(where: { $0.name == name && $0.id != there?[0].text }) else { return nil }
        guard let there, let id = there[0].text else { return .init() }
        guard there[1] == .null, there[2].integer == 1 else { return nil }
        let here = page.paragraphs.filter { $0.facet == id }, written = here.filter { $0.by == .ai }
        guard written.isEmpty else {
            return .init(id: id, state: written.contains { $0.stale == true } ? .must : .may,
                         text: written.compactMap { bodies[$0.id] }.joined(separator: "\n\n"))
        }
        let dropped = "SELECT 1 FROM kb_paragraphs WHERE facet = ? AND json_extract(mine, '$.\(KnowledgeTurn.place)') IS NOT NULL LIMIT 1"
        return try here.isEmpty && database.rows(dropped, [.text(id)]).isEmpty ? .init(id: id) : nil
    }
}
