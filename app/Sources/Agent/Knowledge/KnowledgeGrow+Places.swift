import Foundation

/// 一条说法放在哪几页、谁撑着它。一条能放好几页，一页上只放一处；从最后一页上拿掉，这条说法才算没了。
/// 说法没了的时候它那几处不另记：在不在页上，两样都要看（kb_places.gone_at、kb_claims.gone_at）。
extension KnowledgeTurn {
    /// 一条说法放着的一处
    struct Place {
        let id: String
        let claim: String
        let facet: String
        let row: Row
    }

    /// 放在哪几处，先放的在前
    func places(of claim: String) throws -> [Place] {
        try database.rows("SELECT id FROM kb_places WHERE claim = ? AND gone_at IS NULL ORDER BY rowid", [.text(claim)]).compactMap { found in
            guard let id = found[0].text, let row = try row(.places, id), let facet = row["facet"]?.text else { return nil }
            return Place(id: id, claim: claim, facet: facet, row: row)
        }
    }

    /// 在这一页上的那一处；没说哪一页的是头一处
    func place(of claim: String, on topic: String?) throws -> Place? {
        let all = try places(of: claim)
        guard let topic else { return all.first }
        return try all.first { try self.topic(ofFacet: $0.facet) == topic }
    }

    /// 放在一面里，排在最后。more 是那一处别的几样：短句、时间线那一句、写没写进正文。那一页上已经有它的，还在原来那一处；用户从那一页拿掉过的，AI 不再放
    @discardableResult
    func put(_ claim: String, in facet: String, label: String? = nil, more: Row = [:]) throws -> String {
        let topic = try topic(ofFacet: facet)
        if let topic, let there = try place(of: claim, on: topic) { return there.id }
        if hand == .ai {
            for found in try database.rows("SELECT facet, mine FROM kb_places WHERE claim = ? AND gone_at IS NOT NULL", [.text(claim)])
            where try KnowledgeTable.mine(found[1].text)[Self.place] != nil && self.topic(ofFacet: found[0].text) == topic {
                throw Declined(why: "这一句用户已经从这一页删除")
            }
        }
        let id = KnowledgeID.new(.place)
        try insert(.places, ["id": .text(id), "claim": .text(claim), "facet": .text(facet), "position": try last(in: facet),
                             "label": label.map(SQLite.Value.text) ?? .null, "mine": placed].merging(more) { $1 })
        return id
    }

    /// 从一处拿掉，说法还在别的页上
    func lift(_ place: Place) throws {
        try update(.places, place.id, ["gone_at": .text(stamp), "mine": hand == .user ? placed : place.row["mine"] ?? .null])
    }

    /// 用户放的写在 mine 里：AI 不许再挪
    var placed: SQLite.Value { hand == .user ? .text(KnowledgeTable.json([Self.place: "1"])!) : .null }

    /// 排在这一面的最后是第几
    func last(in facet: String) throws -> SQLite.Value {
        try database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM kb_places WHERE facet = ?", [.text(facet)])[0][0]
    }

    /// 这一面里一条说法都没有了
    func isEmpty(_ facet: String) throws -> Bool {
        try database.rows("""
            SELECT 1 FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL WHERE p.facet = ? AND p.gone_at IS NULL LIMIT 1
            """, [.text(facet)]).isEmpty
    }

    // MARK: - 出处

    /// 条目里的这一句撑着树上哪一句
    func source(of saying: String) throws -> Row? {
        guard let id = try database.rows("SELECT id FROM kb_sources WHERE saying = ?", [.text(saying)]).first?[0].text else { return nil }
        return try row(.sources, id)
    }

    /// 条目里的一句，抄进出处的那几样
    func words(of saying: String) throws -> Row? {
        try database.rows("SELECT e.item, s.text, s.quotes, s.origin, s.who FROM kb_sayings s JOIN kb_entries e ON e.id = s.entry WHERE s.id = ?",
                          [.text(saying)]).first.map { Dictionary(uniqueKeysWithValues: zip(["item", "text", "quotes", "origin", "who"], $0)) }
    }

    /// 条目重新拆过、退回去了：撑着树上的那几句，字和原话跟着换
    func follow(sayings: some Sequence<String>) throws {
        for saying in sayings {
            guard let id = try source(of: saying)?["id"]?.text, let words = try words(of: saying) else { continue }
            try update(.sources, id, words)
        }
    }
}
