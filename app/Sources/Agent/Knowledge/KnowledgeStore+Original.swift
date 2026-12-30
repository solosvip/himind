import Foundation

// 读：一条收藏的原文，长在树上的几句标在字上。
extension KnowledgeStore {
    /// 一处出处（SQL 里叫 o，撑着的说法叫 c）是改成新说法时从旧的那句抄过来的：他说的是旧的那句，新的不算在他头上
    static let isInherited = """
        (o.saying IS NULL AND o.relation = 'adds' AND EXISTS (
          SELECT 1 FROM kb_claims b JOIN kb_sources x ON x.claim = b.id AND x.item = o.item WHERE b.became = c.id AND b.state = 'changed'))
        """
    /// 一条收藏里长到树上的几句，和它们长成的那一句：经过条目的（移出去的、收起来的条目不算），和直接从收藏读出来的（原话找得到的才算）
    static let grownSayings = """
        SELECT COALESCE(s.entry, o.id), o.text, o.quotes, o.relation, o.fault, o.note, c.id, c.mark, c.mine, c.why, c.checked, p.unused, f.name, f.mine,
          f.parent,
          c.state, c.because
        FROM kb_sources o JOIN kb_claims c ON c.id = o.claim AND c.gone_at IS NULL JOIN kb_places p ON p.id = \(firstPlace) JOIN kb_nodes f ON f.id = p.facet
          LEFT JOIN kb_sayings s ON s.id = o.saying LEFT JOIN kb_entries e ON e.id = s.entry
        WHERE o.item = ? AND CASE WHEN o.saying IS NULL THEN o.quotes != '[]' AND NOT \(isInherited)
          ELSE s.state = 'settled' AND e.aside_at IS NULL AND e.removed_at IS NULL END
        ORDER BY o.saying IS NULL, e.made_at, e.position, e.id, s.position, s.id, o.rowid
        """
    /// 一条收藏拆出来的几份，先看哪一份：查证过的在前，再看哪份长到树上的句子多
    static let rankedEntries = """
        SELECT e.id, e.title, e.summary, e.mine, e.verdict, e.verdict_why, e.direction
        FROM kb_entries e LEFT JOIN kb_sayings s ON s.entry = e.id AND s.state = 'settled'
          LEFT JOIN kb_sources o ON o.saying = s.id LEFT JOIN kb_claims c ON c.id = o.claim AND c.gone_at IS NULL
        WHERE e.item = ? AND e.aside_at IS NULL AND e.removed_at IS NULL GROUP BY e.id
        ORDER BY COALESCE(e.verdict, '') = '', COUNT(c.id) DESC, e.made_at, e.position, e.id
        """

    /// text 是现在的全文；没有原文了是 nil。kept 是它在知识库里的编号，没拆过的没有
    func original(_ item: Knowledge.Item, kept: Int64?, text: KnowledgeText?) throws -> Knowledge.Original {
        let body = text.map(OriginalText.init)
        return .init(item: item, entries: try kept.map(ranked) ?? [], text: body?.blocks, media: try text.flatMap { try pictures($0, of: item) },
                     notes: try kept.map { try notes($0, body) } ?? [])
    }

    func ranked(_ kept: Int64) throws -> [Knowledge.Original.One] {
        let onTree = try directions.onTree()
        return try database.rows(Self.rankedEntries, [.integer(kept)]).compactMap { row in
            guard let id = row[0].text else { return nil }
            let mine = KnowledgeTable.mine(row[3].text), verdict = row[4].text.flatMap { $0.isEmpty ? nil : $0 }
            return .init(id: id, title: mine["title"] ?? row[1].text ?? "", summary: mine["summary"] ?? row[2].text ?? "",
                         verdict: verdict, why: verdict == nil ? nil : row[5].text, onTree: row[6].text == onTree ? true : nil)
        }
    }

    /// 这几条收藏（核心库里的号）各能信多少：和窗口里详情最底下写的是同一份。没查证过的不在里面
    func reviews(of items: [Int64]) throws -> [Int64: Knowledge.Original.One] {
        var found: [Int64: Knowledge.Original.One] = [:]
        for item in items {
            if let kept = try enrolled(item), let first = try ranked(kept).first, first.verdict != nil { found[item] = first }
        }
        return found
    }

    /// 一份条目的总评；没查证过的是 nil
    func review(entry id: String) throws -> Knowledge.Original.One? {
        guard let kept = try database.rows("SELECT item FROM kb_entries WHERE id = ?", [.text(id)]).first?[0].integer else { return nil }
        return try ranked(kept).first { $0.id == id && $0.verdict != nil }
    }

    private func notes(_ kept: Int64, _ body: OriginalText?) throws -> [Knowledge.Original.Note] {
        var found: [Knowledge.Original.Note] = [], quotes: [[Knowledge.Quote]] = []
        for row in try database.rows(Self.grownSayings, [.integer(kept)]) {
            guard let entry = row[0].text, let claim = row[6].text, let topic = try row[14].text.flatMap({ try shape[$0] }) else { continue }
            let mine = KnowledgeTable.mine(row[8].text), said = (Self.read([KeptQuote].self, row[2]) ?? []).map(\.shown)
            let past = row[15].text.flatMap(Knowledge.Past.State.init(rawValue:))
            let mark = Knowledge.Standing(fault: row[4].text.flatMap(Knowledge.Fault.init(rawValue:)) ?? past?.fault,
                                          mark: (mine["mark"] ?? row[7].text).flatMap(Knowledge.Mark.init(rawValue:)) ?? .single,
                                          relation: row[3].text.flatMap(Knowledge.Relation.init(rawValue:)) ?? .same)
            // 差在哪的那句最说得清；没差的，照树上那一句凭什么这么标
            let why = row[5].text.flatMap { $0.isEmpty ? nil : $0 } ?? (past == nil ? nil : row[16].text) ?? (mine["mark"] == nil ? row[9].text ?? "" : "手动标记")
            if let same = found.firstIndex(where: { $0.claim == claim && $0.mark == mark && $0.why == why }) {
                quotes[same] += said.filter { !quotes[same].contains($0) }
                continue
            }
            quotes.append(said)
            found.append(.init(claim: claim, entry: entry, mark: mark, text: row[1].text ?? "", why: why,
                               checked: Self.read([Knowledge.Check].self, row[10]) ?? [], topic: .init(id: topic.id, name: topic.name),
                               facet: KnowledgeTable.mine(row[13].text)["name"] ?? row[12].text ?? "", unused: row[11].text.flatMap { $0.isEmpty ? nil : $0 },
                               quotes: [], at: []))
        }
        for index in found.indices { (found[index].quotes, found[index].at) = (quotes[index].map(\.text), body?.places(quotes[index]) ?? []) }
        // 照在原文里的先后；同一处的长的在前，圈得大的先画
        func rank(_ at: Int) -> (Int, Int, Int, Int) { found[at].at.first.map { ($0.block, $0.from, -$0.to, at) } ?? (.max, 0, 0, at) }
        return found.indices.sorted { rank($0) < rank($1) }.map { found[$0] }
    }

    private func pictures(_ text: KnowledgeText, of item: Knowledge.Item) throws -> [Knowledge.Media]? {
        guard let id = item.id, !text.media.isEmpty else { return nil }
        var thumbs: [String: String] = [:]
        for chunk in Self.chunks(Array(Set(text.media.map { $0.cover ?? $0.url }))) { thumbs.merge(try previews.thumbs(item: id, urls: chunk)) { $1 } }
        let shown = text.media.compactMap { one in thumbs[one.cover ?? one.url].map { Knowledge.Media(kind: one.kind, n: one.n, thumb: $0) } }
        return shown.isEmpty ? nil : shown
    }
}

extension Knowledge.Past.State {
    /// 后来不算数了的一句，在说它的那条收藏里怎么标
    var fault: Knowledge.Fault { self == .wrong ? .wrong : .outdated }
}

extension Knowledge.Standing {
    /// fault 是查出来他那句差在哪；mark 是树上那一句的标记，relation 是他那句怎么撑着它
    init(fault: Knowledge.Fault?, mark: Knowledge.Mark, relation: Knowledge.Relation) {
        self = switch (fault, relation == .against ? mark.opposite : mark) {
        case (.missing?, _): .missing
        case (.wrong?, _): .wrong
        case (.outdated?, _): .outdated
        case (nil, .confirmed): .confirmed
        case (nil, .single): .single
        case (nil, .disputed): .disputed
        case (nil, .wrong): .wrong
        case (nil, .opinion): .opinion
        }
    }
}
