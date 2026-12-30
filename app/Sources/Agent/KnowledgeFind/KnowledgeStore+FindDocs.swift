import Foundation

// 「找」的索引要从知识库抄什么（工单 知识库 06）。给用户看的那一份（用户改过的用用户的）。
// 进向量的几样（和定下做法时量的那次一样，实测的百分数才对得上）：
// - 主题：名称、一句话、「是什么」、各个方面的名称和那一句话、别的叫法、正文一段一段。树上的说法另算一样，比主题时取它的说法里最像的那句。
// - 树上的说法：那一句，连它什么情况下算数。
// - 条目：标题加一句摘要、附带的每一句说法、正文一段一段。
// 按字找比的是一样东西的全部字（主题的连它的说法）。
extension KnowledgeStore {
    typealias FindKey = KnowledgeIndex.Key

    // MARK: 改到哪了

    /// 最后一回；一回都没有是第 0 回
    func findHead() throws -> KnowledgeIndex.Mark {
        guard let row = try database.rows("SELECT seq, id FROM kb_turns ORDER BY seq DESC LIMIT 1").first,
              let seq = row[0].integer, let id = row[1].text else { return .init(seq: 0, turn: "") }
        return .init(seq: seq, turn: id)
    }

    /// mark 是不是这个库里走过的一回（从备份还原过的、换过库的不是）
    func findFollows(_ mark: KnowledgeIndex.Mark) throws -> Bool {
        guard mark.seq > 0 else { return true }
        return try database.rows("SELECT id FROM kb_turns WHERE seq = ?", [.integer(mark.seq)]).first?[0].text == mark.turn
    }

    /// 现在全部能找到的几样
    func findKeys() throws -> [FindKey] {
        let asked: [(KnowledgeIndex.Kind, String)] = [
            (.topic, "SELECT id FROM kb_nodes WHERE kind = 'topic' AND gone_at IS NULL"),
            (.claim, "SELECT id FROM kb_claims WHERE gone_at IS NULL"),
            (.entry, "SELECT id FROM kb_entries WHERE aside_at IS NULL AND removed_at IS NULL"),
        ]
        return try asked.flatMap { kind, select in try database.rows(select).compactMap { $0[0].text.map { FindKey(kind: kind, id: $0) } } }
    }

    /// 第 seq 回以后动过的行，换算成要重做哪几样。owners：这个孩子上回算在谁的字里（挪走了、没了的照它找回原来那一样）
    func findChanged(after seq: Int64, owners: ([String]) throws -> [FindKey]) throws -> [FindKey] {
        var keys: Set<FindKey> = []
        var children: [String] = []
        for row in try database.rows("SELECT DISTINCT tab, key FROM kb_changes WHERE turn > ?", [.integer(seq)]) {
            guard let table = row[0].text.flatMap(KnowledgeTable.init(rawValue:)), let id = row[1].text else { continue }
            switch table {
            case .entries: keys.insert(FindKey(kind: .entry, id: id))
            case .sayings:
                children.append(id)
                if let entry = try one("SELECT entry FROM kb_sayings WHERE id = ?", id) { keys.insert(FindKey(kind: .entry, id: entry)) }
            case .nodes:
                children.append(id)
                let node = try database.rows("SELECT kind, parent FROM kb_nodes WHERE id = ?", [.text(id)]).first
                if node?[0].text == "facet", let topic = node?[1].text {
                    keys.insert(FindKey(kind: .topic, id: topic))
                    // 方面挪到别的主题：上面的说法跟着换主题
                    for claim in try database.rows("SELECT claim FROM kb_places WHERE facet = ?", [.text(id)]) {
                        if let claim = claim[0].text { keys.insert(FindKey(kind: .claim, id: claim)) }
                    }
                } else {
                    keys.insert(FindKey(kind: .topic, id: id))  // 不是主题的照样记：重做时看它是什么，不是主题的当没有
                    // 整个主题移掉、挪回来：它底下的说法跟着
                    for claim in try database.rows("SELECT p.claim FROM kb_places p JOIN kb_nodes f ON f.id = p.facet WHERE f.parent = ?", [.text(id)]) {
                        if let claim = claim[0].text { keys.insert(FindKey(kind: .claim, id: claim)) }
                    }
                }
            case .claims, .places:
                // 放到别的页、从一页上拿掉：那一句和那几页都要重做
                guard let claim = try table == .claims ? id : one("SELECT claim FROM kb_places WHERE id = ?", id) else { break }
                children.append(claim)
                keys.insert(FindKey(kind: .claim, id: claim))
                for page in try database.rows("SELECT DISTINCT f.parent FROM kb_places p JOIN kb_nodes f ON f.id = p.facet WHERE p.claim = ?", [.text(claim)]) {
                    if let topic = page[0].text { keys.insert(FindKey(kind: .topic, id: topic)) }
                }
            case .paragraphs:
                children.append(id)
                if let topic = try one("SELECT topic FROM kb_paragraphs WHERE id = ?", id) { keys.insert(FindKey(kind: .topic, id: topic)) }
            case .aliases:
                if let topic = try one("SELECT topic FROM kb_aliases WHERE id = ?", id) { keys.insert(FindKey(kind: .topic, id: topic)) }
            case .sources, .gaps, .related, .waiting, .dropped, .directions: break
            }
        }
        keys.formUnion(try owners(children))
        return Array(keys)
    }

    private func one(_ select: String, _ id: String) throws -> String? {
        try database.rows(select, [.text(id)]).first?[0].text
    }

    // MARK: 一样东西的字

    func findDoc(_ key: FindKey) throws -> KnowledgeIndex.Doc? {
        switch key.kind {
        case .topic: try findTopic(key)
        case .claim: try findClaim(key)
        case .entry: try findEntry(key)
        }
    }

    private func findTopic(_ key: FindKey) throws -> KnowledgeIndex.Doc? {
        guard let topic = try rows(.nodes, "WHERE id = ? AND kind = 'topic' AND gone_at IS NULL", [.text(key.id)]).first else { return nil }
        let name = topic["name"] ?? "", line = topic["line"] ?? ""
        let facets = try rows(.nodes, "WHERE parent = ? AND kind = 'facet' AND gone_at IS NULL ORDER BY position, id", [.text(key.id)])
        var claims: [OwnedRow] = []
        for chunk in Self.chunks(facets.compactMap { $0["id"] }) {
            let columns = KnowledgeTable.claims.columns
            claims += try database.rows("""
                SELECT \(columns.map { "c." + $0 }.joined(separator: ", ")) FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
                WHERE p.facet IN (\(Self.marks(chunk.count))) AND p.gone_at IS NULL ORDER BY p.facet, p.position, c.id
                """, chunk.map(SQLite.Value.text)).map { OwnedRow(Dictionary(uniqueKeysWithValues: zip(columns, $0))) }
        }
        let paragraphs = try rows(.paragraphs, "WHERE topic = ? AND gone_at IS NULL ORDER BY position, id", [.text(key.id)])
        let aliases = try rows(.aliases, "WHERE topic = ? AND gone_at IS NULL ORDER BY rowid", [.text(key.id)]).compactMap { $0["name"] }
        // 头两段要是名称和说它是什么的那一句（KnowledgeIndex.likeness 照这个取）
        var heads: [String] = [name, line] + (topic["what"].map { [$0] } ?? [])
        heads += facets.map { Self.joined($0["name"] ?? "", $0["line"] ?? "") } + (aliases.isEmpty ? [] : [aliases.joined(separator: "、")])
        let body: [String] = paragraphs.map { Self.plainText($0["text"] ?? "") }
        let words: [String] = heads + claims.map { $0["text"] ?? "" } + body
        var pieces: [KnowledgeIndex.Piece] = heads.filter { !$0.isEmpty }.map { .init(text: $0) }
        pieces += body.flatMap(Passages.split).map { .init(text: $0, paragraph: true) }
        let children: [String] = (facets + claims + paragraphs).compactMap { $0["id"] }
        return .init(key: key, name: name, words: words, pieces: pieces, children: children)
    }

    private func findClaim(_ key: FindKey) throws -> KnowledgeIndex.Doc? {
        // 放在好几页上的，算在头一处那一页名下
        guard let claim = try rows(.claims, "WHERE id = ? AND gone_at IS NULL", [.text(key.id)]).first,
              let topic = try database.rows("""
                  SELECT t.id FROM kb_places p JOIN kb_nodes f ON f.id = p.facet AND f.gone_at IS NULL JOIN kb_nodes t ON t.id = f.parent AND t.gone_at IS NULL
                  WHERE p.claim = ? AND p.gone_at IS NULL ORDER BY p.rowid LIMIT 1
                  """, [.text(key.id)]).first?[0].text else { return nil }
        let text = Self.joined(claim["text"] ?? "", claim["holds"] ?? "")
        return .init(key: key, topic: topic, words: [text], pieces: [.init(text: text)])
    }

    private func findEntry(_ key: FindKey) throws -> KnowledgeIndex.Doc? {
        guard let entry = try rows(.entries, "WHERE id = ? AND aside_at IS NULL AND removed_at IS NULL", [.text(key.id)]).first else { return nil }
        let title = entry["title"] ?? "", summary = entry["summary"] ?? "", body = Self.plainText(entry["body"] ?? "")
        let sayings = try rows(.sayings, "WHERE entry = ? AND state != 'aside' ORDER BY position, id", [.text(key.id)])
        let said: [String] = sayings.map { $0["text"] ?? "" }
        let fields: [String] = Self.fields(entry).map { Self.joined($0.name, $0.text) }
        var words: [String] = [title, summary, entry["stake"] ?? "", body]
        words += fields + said
        var pieces: [KnowledgeIndex.Piece] = ([Self.joined(title, summary)] + said).filter { !$0.isEmpty }.map { .init(text: $0) }
        pieces += Passages.split(body).map { .init(text: $0) }
        return .init(key: key, name: title, words: words, pieces: pieces, children: sayings.compactMap { $0["id"] })
    }

    /// 「名称。一句话」；缺一样就只写有的那样
    private static func joined(_ name: String, _ line: String) -> String {
        [name, line].filter { !$0.isEmpty }.joined(separator: "。")
    }

    /// 正文里的来源记号、排版记号去掉
    private static func plainText(_ text: String) -> String {
        text.replacing(/\[\^[^\]\s]+\]/, with: "").replacing(/[*`>#]/, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
