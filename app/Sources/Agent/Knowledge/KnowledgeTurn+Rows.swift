import Foundation

// 正文是一行一件事的页（知识库第 35 张）：行照表排，AI 只写每节收着时的一句、补没有的小名字和短句；老页从一段段的正文换过来。
extension KnowledgeTurn {
    /// 更新记录里怎么说
    static let laidOut = "换成一行一件事的排法"

    /// 换排法时要收掉的一段（kb_paragraphs 叫 g，它那一节叫 f）
    static let prose = """
        (g.gone_at IS NULL AND g.text != '' AND json_extract(g.mine, '$.text') IS NULL
          AND (NOT \(KnowledgeStore.isSection) OR (f.name = '\(KnowledgePage.clashes)' AND g.stale = 1)))
        """

    /// 一节收着的时候写的那一句
    func brief(_ facet: String, _ text: String) throws {
        if try update(.nodes, facet, ["line": .text(text)]) { try bump(facet: facet) }
    }

    /// 一行的小名字、短句：只补没有的
    func label(_ place: Place, _ label: String?, _ short: String?) throws {
        var values: Row = [:]
        for (column, text) in [("label", label), ("short", short)] {
            if let text, !text.isEmpty, place.row[column]?.text?.isEmpty ?? true { values[column] = .text(text) }
        }
        try update(.places, place.id, values)
    }

    /// 用户在一页上改过一行（kb_rewords）：整句，和别的页上的短句，跟着改成一样的意思，写在用户那一格里。他自己改的那一页不碰
    func reword(_ claim: String, on topic: String?, _ text: String) throws -> String {
        guard try !database.rows("SELECT 1 FROM kb_rewords WHERE claim = ?", [.text(claim)]).isEmpty else { throw Declined(why: "用户没有在改这一句") }
        func write(_ table: KnowledgeTable, _ key: String, _ field: String) throws {
            var mine = KnowledgeTable.mine(try row(table, key)?["mine"]?.text)
            mine[field] = text
            try update(table, key: [key], ["mine": KnowledgeTable.json(mine).map(SQLite.Value.text) ?? .null], handed: true)
        }
        if let topic {
            guard let place = try place(of: claim, on: topic), KnowledgeTable.mine(place.row["mine"]?.text)["short"] == nil else {
                throw Declined(why: "这一页上的不用改")
            }
            try write(.places, place.id, "short")
        } else { try write(.claims, claim, "text") }
        for place in try places(of: claim) { if let topic = try self.topic(ofFacet: place.facet) { try did(topic, .edit, "照你改的，跟着改成一样的意思") } }
        return claim
    }

    /// 两页并成一页，两边都有的一句只留 there 那一处：他在拿掉的那一处改过这一行、那边没改过的，改的字跟过去
    func lift(_ place: Place, for there: Place) throws {
        let mine = KnowledgeTable.mine(place.row["mine"]?.text)
        if hand == .user, let short = mine["short"], KnowledgeTable.mine(there.row["mine"]?.text)["short"] == nil {
            try own(.places, there.id, "short", short, written: there.row["short"]?.text)
        }
        try lift(place)
    }

    /// 一页换成一行一件事：几节里 AI 写的一段段收掉，用户改过的留着；每句说法都算有着落，不再等着写成正文。回有没有真换掉什么。
    /// 「有争议」以前写的那段还对的留着，等着重写的也收掉：那几句在自己那一节里各有一行，标着有争议
    @discardableResult
    func layOut(_ topic: String) throws -> Bool {
        var changed = false
        for row in try database.rows("""
            SELECT g.id FROM kb_paragraphs g JOIN kb_nodes f ON f.id = g.facet
            WHERE g.topic = ? AND \(Self.prose)
            """, [.text(topic)]) {
            guard let id = row[0].text else { continue }
            changed = try update(.paragraphs, id, ["gone_at": .text(stamp)]) || changed
        }
        for row in try database.rows("""
            SELECT p.id FROM kb_places p JOIN kb_nodes f ON f.id = p.facet
            WHERE f.parent = ? AND f.gone_at IS NULL AND p.gone_at IS NULL AND (p.unused IS NULL OR p.unused != '')
            """, [.text(topic)]) {
            guard let id = row[0].text else { continue }
            changed = try update(.places, id, ["unused": .text("")]) || changed
        }
        // 光有正文、没有说法的一节（「从哪开始」），它讲的下面都有一行：跟着收掉
        for facet in try children(of: topic, .facet) where try database.rows("""
            SELECT 1 FROM kb_nodes f WHERE f.id = ?1 AND (\(KnowledgeStore.isSection)
              OR EXISTS (SELECT 1 FROM kb_paragraphs WHERE facet = ?1 AND gone_at IS NULL))
            """, [.text(facet.id)]).isEmpty { try sweep(facet: facet.id) }
        return changed
    }
}
