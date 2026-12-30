import Foundation

// 知识库第 11 张（v0.4.829）：以前「这条收藏就是原始出处」也算已证实，等于作者自己给自己作证。
// 从旧版升级上来的，开资料库时把这几句改成「单一来源」，只改一回，记成一回更新、能撤。
extension KnowledgeStore {
    /// 还没改过的记号（第 65 步写下的），改完划掉
    static let ownWord = "knowledge.own_word"

    /// 一处网页都没查过、又只有一个人这么说的「已证实」。用户自己定的标记不动；不为它重写正文：等那一面来了新的，再一起写
    func unproveOwnWord(at: Date) throws {
        guard try !database.rows("SELECT 1 FROM settings WHERE key = ?", [.text(Self.ownWord)]).isEmpty else { return }
        let proved = try database.rows("""
            SELECT c.id, f.parent FROM kb_claims c JOIN kb_places p ON p.id = \(Self.firstPlace) JOIN kb_nodes f ON f.id = p.facet
            WHERE c.gone_at IS NULL AND c.mark = 'confirmed' AND c.checked = '[]' AND json_extract(c.mine, '$.mark') IS NULL ORDER BY f.parent, p.position, c.id
            """)
        var alone: [(claim: Knowledge.Claim, topic: String)] = [], pages: [String: Knowledge.Topic] = [:]
        for row in proved {
            guard let id = row[0].text, let topic = row[1].text else { continue }
            let page = try pages[topic] ?? self.topic(topic)
            pages[topic] = page
            let authors = Dictionary(page.sources.map { ($0.key, $0.author) }, uniquingKeysWith: { a, _ in a })
            guard let claim = page.claims.first(where: { $0.id == id }) else { continue }
            let voices = claim.supports.filter { $0.relation != .against }.map { Self.voice($0.from, $0.who, author: authors[$0.item] ?? "", item: $0.item) }
            if Set(voices).count < 2 { alone.append((claim, topic)) }
        }
        _ = try turn(.ai, at: at) { turn in
            for (claim, topic) in alone {
                try turn.update(.claims, claim.id, ["mark": .text(Knowledge.Mark.single.rawValue), "updated_at": .text(turn.stamp)])
                try turn.did(topic, .correct, KnowledgeTurn.brief(claim.text) + "改为单一来源")
            }
            try database.execute("DELETE FROM settings WHERE key = ?", [.text(Self.ownWord)])
        }
    }
}
