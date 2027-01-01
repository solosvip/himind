import Foundation

/// 一页里的 [^s…]：放在那句说法撑着的话后面
enum KnowledgePage {
    /// 引了哪几句，照先后，不重复
    static func cited(_ text: String) -> [String] {
        guard text.contains("[^") else { return [] }
        return text.matches(of: /\[\^([^\]\s]+)\]/).reduce(into: []) { found, match in
            let id = String(match.output.1)
            if !found.contains(id) { found.append(id) }
        }
    }

    /// 只留 kept 里的几句的记号：挪走了、拿掉了的先不画，存着的字不动
    static func keeping(_ kept: Set<String>, in text: String) -> String {
        guard text.contains("[^") else { return text }
        var shown = "", rest = text.startIndex
        for match in text.matches(of: /\[\^([^\]\s]+)\]/) where !kept.contains(String(match.output.1)) {
            shown += text[rest..<match.range.lowerBound]
            rest = match.range.upperBound
        }
        return shown + text[rest...]
    }
}

// 读：一个主题的一页，和主题列表里的一行。
extension KnowledgeStore {
    func topic(_ asked: String) throws -> Knowledge.Topic {
        let id = try home(asked)
        guard let id, let spot = try shape[id], spot.kind == .topic, let row = try row(.nodes, id), let line = try topicRows([spot]).first else {
            throw Rejection(status: 404, message: "找不到这个主题，可能已被删除")
        }
        var facets = try facets(of: [id], sections: true)[id] ?? []
        let rows = try placed(in: facets.map(\.id)), files = Set(rows.filter(\.isLive).map(\.id))
        var paragraphs = try self.rows(.paragraphs, "WHERE topic = ? AND gone_at IS NULL ORDER BY position, id", [.text(id)]).compactMap { row in
            row["id"].map { id in
                Knowledge.Paragraph(id: id, facet: row["facet"], by: row.mine["text"] == nil ? .ai : .user,
                    text: KnowledgePage.keeping(files, in: row["text"] ?? ""),
                    stale: row.int("stale") == 1 ? true : nil, ai: row.written(["text"]))
            }
        }
        // 段照它写的那一面排；用户自己加的、不归哪一面的在最后
        let order = Dictionary(facets.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        paragraphs = paragraphs.enumerated().sorted { a, b in
            (a.element.facet.flatMap { order[$0] } ?? .max, a.offset) < (b.element.facet.flatMap { order[$0] } ?? .max, b.offset)
        }.map(\.element)
        let handy = Self.handy(&facets, &paragraphs)
        let claims = try claims(rows, on: id, told(paragraphs, besides: sections(of: id))), past = try past(rows)
        let aliases = try self.rows(.aliases, "WHERE topic = ? AND gone_at IS NULL ORDER BY rowid", [.text(id)]).compactMap { $0["name"] }
        let items = try items(spot.items), above = try shape.path(to: id).map { (kind: $0.kind, ref: Knowledge.Ref(id: $0.id, name: $0.name)) }
        func some<One>(_ all: [One]) -> [One]? { all.isEmpty ? nil : all }
        return .init(.init(id: id, name: line.name, line: line.line, items: line.items, written: line.written, starred: line.starred, marks: line.marks,
            updatedAt: line.updatedAt),
                     .init(path: above.filter { $0.kind != .topic }.map(\.ref), above: some(above.filter { $0.kind == .topic }.map(\.ref)),
                           below: some(try below(spot, aliases)), aliases: some(aliases),
                           facets: facets,
                           sources: items.values.sorted { ($0.savedAt, $0.key) < ($1.savedAt, $1.key) }, voices: Self.voices(claims, items),
                           verdicts: try verdicts(claims), claims: claims, past: some(past), timeline: some(KnowledgeTimeline(rows).moments),
                           paragraphs: paragraphs, uses: handy,
                           gaps: try self.rows(.gaps, "WHERE topic = ? AND filled_at IS NULL ORDER BY position, id", [.text(id)])
                               .map { .init(id: $0["id"] ?? "", text: $0["text"] ?? "", why: $0["why"] ?? "") },
                           related: try related(id), history: try history(id), editedFields: row.edited(["name", "line"]), ai: row.written(["name", "line"]),
                           trouble: try SettleStuck(database).trouble(id, row["updated_at"] ?? ""), shots: try shots(row["shots"]),
                           together: try together(id)))
    }

    /// 撑着这一页的几个条目各能信多少，照头一回用到它的先后；移出知识库的、没查证过的不在里面
    private func verdicts(_ claims: [Knowledge.Claim]) throws -> [Knowledge.Verdict]? {
        var items: [String: String] = [:], order: [String] = [], found: [String: Knowledge.Verdict] = [:]
        for one in claims.flatMap(\.supports) where one.removed != true && items.updateValue(one.item, forKey: one.entry) == nil { order.append(one.entry) }
        for chunk in Self.chunks(order) {
            for row in try database.rows("SELECT id, verdict, verdict_why FROM kb_entries WHERE verdict != '' AND id IN (\(Self.marks(chunk.count)))",
                                         chunk.map(SQLite.Value.text)) {
                guard let id = row[0].text, let item = items[id], let text = row[1].text else { continue }
                found[id] = .init(item: item, entry: id, text: text, why: row[2].text ?? "")
            }
        }
        return found.isEmpty ? nil : order.compactMap { found[$0] }
    }

    /// 几处来源：转述的算他转的那一位，别的算作者；没写是谁的，一条算一处
    static func voices(_ claims: [Knowledge.Claim], _ items: [Int64: Knowledge.Item]) -> Int {
        let authors = Dictionary(items.values.map { ($0.key, $0.author) }, uniquingKeysWith: { a, _ in a })
        return Set(claims.flatMap(\.supports).map { voice($0.from, $0.who, author: authors[$0.item] ?? "", item: $0.item) }).count
    }

    /// 算谁说的：两处写出来一样，就算一个来源
    static func voice(_ from: Knowledge.Origin?, _ who: String?, author: String, item: String) -> String {
        let who = (from == .relayed ? who : nil) ?? author, name = Speaker.name(who).lowercased().filter { $0.isLetter || $0.isNumber }
        return name.isEmpty || Speaker.isUnknown(who) ? item : name
    }

    /// 并进别处的跟过去；拿掉了、没有这个号是 nil
    func home(_ asked: String) throws -> String? {
        var id = asked
        for _ in 0..<50 {
            if try shape[id] != nil { return id }
            guard let next = try database.rows("SELECT gone_to FROM kb_nodes WHERE id = ?", [.text(id)]).first?[0].text else { return nil }
            id = next
        }
        return nil
    }

    private func row(_ table: KnowledgeTable, _ id: String) throws -> OwnedRow? { try rows(table, "WHERE id = ?", [.text(id)]).first }

    func rows(_ table: KnowledgeTable, _ filter: String, _ values: [SQLite.Value]) throws -> [OwnedRow] {
        try database.rows("SELECT \(table.columns.joined(separator: ", ")) FROM \(table.rawValue) \(filter)", values)
            .map { OwnedRow(Dictionary(uniqueKeysWithValues: zip(table.columns, $0))) }
    }

    /// 几个主题各有哪几面，照先后。sections：连「结论」「常见误解」「有争议」这三节一起要
    private func facets(of topics: [String], sections: Bool) throws -> [String: [Knowledge.Facet]] {
        var found: [String: [Knowledge.Facet]] = [:]
        let which = "AND kind = 'facet' AND gone_at IS NULL" + (sections ? "" : " AND NOT " + Self.isSection)
        for chunk in Self.chunks(topics) {
            for row in try rows(.nodes, "f WHERE parent IN (\(Self.marks(chunk.count))) \(which) ORDER BY parent, position, id", chunk.map(SQLite.Value.text)) {
                if let topic = row["parent"], let id = row["id"] {
                    found[topic, default: []].append(.init(id: id, name: row["name"] ?? "", updatedAt: row.date("updated_at"),
                                                           line: row["line"].flatMap { $0.isEmpty ? nil : $0 }))
                }
            }
        }
        return found
    }

    // MARK: - 页底下的几样

    private func related(_ id: String) throws -> [Knowledge.Related] {
        try database.rows("SELECT CASE WHEN a = ?1 THEN b ELSE a END, why, hand FROM kb_related WHERE a = ?1 OR b = ?1", [.text(id)]).compactMap { row in
            guard let other = try row[0].text.flatMap({ try shape[$0] }) else { return nil }
            return .init(topic: .init(id: other.id, name: other.name), why: row[1].text ?? "", by: row[2].text == Knowledge.Hand.user.rawValue ? .user : .ai)
        }.sorted { ($0.topic.name, $0.topic.id) < ($1.topic.name, $1.topic.id) }
    }

    /// 一回一行，新的在前；退掉的不写。并进来的主题原来的更新也算这一页的
    private func history(_ id: String) throws -> [Knowledge.History] {
        var found: [(turn: String, at: Date, did: [String])] = []
        for row in try database.rows("""
            WITH RECURSIVE was(id) AS (SELECT ?1 UNION SELECT n.id FROM kb_nodes n JOIN was ON n.gone_to = was.id)
            SELECT t.id, t.at, d.text FROM kb_did d JOIN kb_turns t ON t.seq = d.turn
            WHERE d.topic IN (SELECT id FROM was) AND t.undone_at IS NULL ORDER BY t.seq DESC, d.n
            """, [.text(id)]) {
            guard let turn = row[0].text, let text = row[2].text else { continue }
            if found.last?.turn == turn {
                found[found.count - 1].did.append(text)
            } else {
                found.append((turn, Self.date(row[1]), [text]))
            }
        }
        return found.map { .init(turn: $0.turn, at: $0.at, text: KnowledgeWording.did($0.did)) }
    }

    // MARK: - 列表里的一行

    /// 直接归在一页下面的几页
    private func below(_ spot: KnowledgeShape.Spot, _ aliases: [String]) throws -> [Knowledge.Below] {
        let pages = try shape.children(of: spot.id).filter { $0.kind == .topic }
        let shorts = KnowledgeWording.shorts(pages.map { ($0.id, $0.name) }, under: [spot.name] + aliases)
        return pages.map { .init(id: $0.id, name: $0.name, short: shorts[$0.id]) }
    }

    func topicRows(_ spots: [KnowledgeShape.Spot]) throws -> [Knowledge.TopicRow] {
        let ids = spots.map(\.id), facets = try facets(of: ids, sections: false)
        var marks: [String: Knowledge.TopicRow.Marks] = [:], lines: [String: (line: String?, starred: Bool)] = [:]
        var doubts: [String: Int] = [:], aliases: [String: [String]] = [:]
        for chunk in Self.chunks(ids) {
            let asked = chunk.map(SQLite.Value.text), many = Self.marks(chunk.count)
            // 自动读新开的页，开头那句写在 what 里
            for row in try database.rows("SELECT id, COALESCE(NULLIF(line, ''), what), mine, starred FROM kb_nodes WHERE id IN (\(many))", asked) {
                let line = KnowledgeTable.mine(row[2].text)["line"] ?? row[1].text
                if let id = row[0].text { lines[id] = (line?.isEmpty == true ? nil : line, row[3].integer == 1) }
            }
            for row in try database.rows("SELECT topic, name FROM kb_aliases WHERE gone_at IS NULL AND topic IN (\(many)) ORDER BY rowid", asked) {
                if let id = row[0].text, let name = row[1].text { aliases[id, default: []].append(name) }
            }
            for row in try database.rows("""
                SELECT f.parent, COALESCE(json_extract(c.mine, '$.mark'), c.mark), COUNT(*), SUM(c.state = 'unsure')
                FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
                WHERE f.parent IN (\(many)) AND f.gone_at IS NULL AND c.state IN ('current', 'unsure') GROUP BY 1, 2
                """, asked) {
                guard let id = row[0].text, let mark = row[1].text.flatMap(Knowledge.Mark.init(rawValue:)) else { continue }
                let count = Int(row[2].integer ?? 0)
                doubts[id, default: 0] += Int(row[3].integer ?? 0)
                switch mark {
                case .confirmed: marks[id, default: .init()].confirmed = count
                case .single: marks[id, default: .init()].single = count
                case .disputed: marks[id, default: .init()].disputed = count
                case .wrong: marks[id, default: .init()].wrong = count
                case .opinion: marks[id, default: .init()].opinion = count
                }
            }
        }
        return try spots.map { spot in
            let below = try below(spot, aliases[spot.id] ?? []), unsure = doubts[spot.id] ?? 0
            return .init(id: spot.id, name: spot.name, line: lines[spot.id]?.line, below: below.isEmpty ? nil : below, items: spot.items.count,
                  written: spot.written, starred: lines[spot.id]?.starred ?? false, marks: marks[spot.id] ?? .init(), doubts: unsure > 0 ? unsure : nil,
                  facets: (facets[spot.id] ?? []).map { .init(name: $0.name, updatedAt: $0.updatedAt) }, updatedAt: spot.updatedAt)
        }
    }
}
