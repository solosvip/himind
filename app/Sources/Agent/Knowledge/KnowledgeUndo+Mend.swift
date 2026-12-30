import Foundation

/// 退完一回以后的收拾：没地方放的、没依据的、空了的，和要重写的段。
extension KnowledgeUndo {
    /// 退完以后对一遍：段落跟着它那一面走，没依据的说法收掉，待归类里空了的收掉、又有了东西的打开，条目重新归组
    func mend() throws {
        for change in changes where change.spot.table == .nodes && change.before?["parent"] != nil {
            for row in try database.rows("""
                SELECT p.id, n.parent FROM kb_paragraphs p JOIN kb_nodes n ON n.id = p.facet WHERE p.facet = ? AND p.topic != n.parent
                """, [.text(change.spot.key[0])]) {
                if let id = row[0].text { try turn.update(.paragraphs, id, ["topic": row[1]]) }
            }
        }
        try rehouse()
        for row in try database.rows("""
            SELECT id FROM kb_claims c WHERE gone_at IS NULL AND ((checked = '[]' AND NOT EXISTS (SELECT 1 FROM kb_sources WHERE claim = c.id))
              OR NOT EXISTS (SELECT 1 FROM kb_places WHERE claim = c.id AND gone_at IS NULL))
            """) {
            guard let id = row[0].text else { continue }
            keep(Spot(table: .claims, key: [id]))
            try turn.stale(citing: id)
            let places = try turn.places(of: id)
            try turn.update(.claims, id, ["gone_at": .text(turn.stamp)])
            for place in places {
                let topic = try turn.topic(ofFacet: place.facet)
                try turn.sweep(facet: place.facet)
                if let topic { try turn.sweep(topic: topic) }
            }
        }
        for row in try database.rows("""
            SELECT o.saying FROM kb_sources o JOIN kb_claims c ON c.id = o.claim JOIN kb_sayings s ON s.id = o.saying
            WHERE c.gone_at IS NULL AND s.state != 'settled'
            """) {
            if let saying = row[0].text { try turn.update(.sayings, saying, ["state": .text("settled"), "waiting": .null, "why": .null]) }
        }
        try stale()
        // 有几处没退成：放回来的说法写着写进正文了，可引它的那一段后来又换过
        if !kept.isEmpty { for claim in try claims(where: { _ in true }) { try turn.reconsider(ifUncited: claim) } }
        try cells()
        for change in changes {
            if change.spot.table == .entries { try turn.regroup(change.spot.key[0]) }
            if change.spot.table == .directions { try turn.regroup(direction: change.spot.key[0]) }
        }
    }

    /// 回到树上的说法，放它的那一面可能已经并进别处了：跟过去；拿掉了的，还有别的页放着它就只拿掉这一处
    private func rehouse() throws {
        for claim in try claims(where: { _ in true }) {
            guard let row = try turn.row(.claims, claim), row["gone_at"] ?? .null == .null else { continue }
            for place in try turn.places(of: claim) where try turn.row(.nodes, place.facet)?["gone_at"] ?? .null != .null {
                let spot = Spot(table: .places, key: [place.id])
                if let there = try housed(spot, place.row) { try turn.update(.places, place.id, there) } else {
                    keep(spot)
                    try turn.update(.places, place.id, ["gone_at": .text(turn.stamp)])
                }
            }
        }
    }

    /// 这一回动过的说法：它自己的字、放在哪、谁撑着它
    private func claims(where counts: (Change) -> Bool) throws -> [String] {
        var found: [String] = [], seen: Set<String> = []
        for change in changes where [.claims, .places].contains(change.spot.table) && counts(change) {
            let id = change.spot.table == .claims ? change.spot.key[0]
                : try turn.row(.places, key: change.spot.key)?["claim"]?.text ?? change.before?["claim"]?.text
            if let id, seen.insert(id).inserted { found.append(id) }
        }
        return found
    }

    /// 回来了、挪回来了的说法：那一段后来重写过、没引它的，记成要重写；引着别处的说法的几段也是
    private func stale() throws {
        var pages: Set<String> = []
        // 只记了写没写进正文的不算：说法一个字没动
        for claim in try claims(where: { $0.before.map { Array($0.keys) } != ["unused"] }) {
            guard let row = try turn.row(.claims, claim), row["gone_at"] ?? .null == .null else { continue }
            for place in try turn.places(of: claim) {
                if let topic = try turn.topic(ofFacet: place.facet) { pages.insert(topic) }
                for found in try database.rows("SELECT id, text, mine FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL AND updated_at > ?",
                    [.text(place.facet), .text(since)]) {
                    guard let id = found[0].text, KnowledgeTable.mine(found[2].text)["text"] == nil,
                        !KnowledgePage.cited(found[1].text ?? "").contains(claim) else {
                        continue
                    }
                    try turn.update(.paragraphs, id, ["stale": .integer(1)])
                }
            }
        }
        for topic in pages.sorted() { try turn.recheck(page: topic) }
    }

    private func cells() throws {
        func each(_ sql: String, _ body: (String) throws -> Void) throws { for row in try database.rows(sql) { if let id = row[0].text { try body(id) } } }
        try each("SELECT DISTINCT w.id FROM kb_sayings s JOIN kb_waiting w ON w.id = s.waiting WHERE s.waiting IS NOT NULL AND w.done_at IS NOT NULL") {
            try turn.update(.waiting, $0, ["done_at": .null])
        }
        try each("SELECT w.id FROM kb_waiting w WHERE w.kind = 'claims' AND w.done_at IS NULL AND NOT EXISTS (SELECT 1 FROM kb_sayings WHERE waiting = w.id)") {
            try turn.update(.waiting, $0, ["done_at": .text(turn.stamp)])
        }
        // 等的那根主干已经点过头、说过不要了：不用等了
        try each("SELECT w.id FROM kb_waiting w JOIN kb_waiting t ON t.id = w.trunk WHERE w.done_at IS NULL AND t.done_at IS NOT NULL") {
            try turn.update(.waiting, $0, ["trunk": .null])
        }
        try each("""
            SELECT t.id FROM kb_waiting t WHERE t.kind = 'trunk' AND t.done_at IS NULL
              AND NOT EXISTS (SELECT 1 FROM kb_waiting WHERE trunk = t.id AND done_at IS NULL)
            """) {
            try turn.update(.waiting, $0, ["done_at": .text(turn.stamp)])
        }
    }
}
