import Foundation

// 读：拆解方向、一个方向下的条目、一个条目的页、一条收藏拆出了什么。
extension KnowledgeStore {
    // MARK: - 方向

    func directionList() throws -> Knowledge.Directions {
        var counts: [String: [String: Int]] = [:]
        for row in try database.rows("""
            SELECT direction, direction_version, COUNT(*) FROM kb_entries WHERE aside_at IS NULL AND removed_at IS NULL GROUP BY direction, direction_version
            """) { if let id = row[0].text, let version = row[1].text { counts[id, default: [:]][version] = Int(row[2].integer ?? 0) } }
        let files = try directions.list(), ideas = try ideas(files)
        return .init(directions: files.map { file in
            let versions = counts[file.id ?? ""] ?? [:], total = versions.values.reduce(0, +), blanks = file.blanks
            let original = BuiltInDirections.all.first { $0.id == file.id }
            let edited: Bool? = original.map { $0.version != file.version } == true ? true : nil
            return .init(id: file.id ?? "", name: file.name, icon: file.icon, when: file["when"] ?? "", whenNot: file["when_not"], use: file.use,
                         group: file["group"], on: file.on, preset: file.preset, settles: file.settles, onTree: file.onTree ? true : nil, label: file.label,
                         builtin: original != nil, edited: edited, version: file.version,
                         body: file.body, blanks: blanks.isEmpty ? nil : blanks, entries: total, outdated: total - (versions[file.version] ?? 0),
                         ideas: ideas[file.id ?? ""])
        }, words: try directions.wordLists().lists)
    }

    // MARK: - 一个方向下的条目

    /// 新拆的在前。用法是「挑」的方向带上 state 就只列这一种：未写的里日子过了的排到最后，已写、已过时的刚标的在前
    func entries(direction id: String, group: String? = nil, state asked: Knowledge.Idea.State? = nil, offset: Int, limit: Int) throws -> Knowledge.Entries {
        let files = try directions.list()
        guard let direction = files.first(where: { $0.id == id }) else { throw Rejection(status: 404, message: "找不到这个拆解方向，可能已被删除") }
        try regroup(direction)
        let state = direction.use == .pick ? asked : nil
        let live = "e.aside_at IS NULL AND e.removed_at IS NULL"
            + (state.map { $0 == .unwritten ? " AND e.status IS NULL" : " AND e.status = '\($0.rawValue)'" } ?? "")
        var groups: [Knowledge.Entries.Group]?
        if direction["group"] != nil {
            let kept = state == nil ? "" : "JOIN kb_entries e ON e.id = g.entry AND \(live)"
            let counted = "SELECT g.name, COUNT(*) FROM kb_entry_groups g \(kept) WHERE g.direction = ? GROUP BY g.name ORDER BY COUNT(*) DESC, g.name"
            groups = try database.rows(counted, [.text(id)]).map { .init(name: $0[0].text ?? "", entries: Int($0[1].integer ?? 0)) }
        }
        let picked = group == nil ? "FROM kb_entries e WHERE direction = ?"
            : "FROM kb_entry_groups g JOIN kb_entries e ON e.id = g.entry WHERE g.direction = ? AND g.name = ?"
        let values = [SQLite.Value.text(id)] + (group.map { [.text($0)] } ?? [])
        let total = try database.rows("SELECT COUNT(*) \(picked) AND \(live)", values)[0][0].integer ?? 0
        let late = state == .unwritten ? try late([id]) : []
        let first = state == .written || state == .passed ? "e.status_at DESC, " : late.isEmpty ? "" : "e.id IN (SELECT value FROM json_each(?)), "
        let rows = try rows("\(picked) AND \(live) ORDER BY \(first)e.made_at DESC, e.id LIMIT ? OFFSET ?",
                            values + (late.isEmpty ? [] : [try Self.json(late.sorted())]) + [.integer(Int64(limit)), .integer(Int64(offset))])
        let heads = try heads(rows, files, whole: false)
        let claims = direction.use == .look ? Dictionary(grouping: try said(entries: heads.map(\.id), files), by: \.entry) : [:]
        return .init(direction: direction.ref, total: Int(total), offset: offset, groups: groups,
                     rows: heads.map { .init($0, .init(claims: direction.use == .look ? (claims[$0.id] ?? []).map(\.said.first) : nil)) })
    }

    private func rows(_ from: String, _ values: [SQLite.Value]) throws -> [OwnedRow] {
        let columns = KnowledgeTable.entries.columns
        return try database.rows("SELECT \(columns.map { "e." + $0 }.joined(separator: ", ")) \(from)", values).map {
            OwnedRow(Dictionary(uniqueKeysWithValues: zip(columns, $0)))
        }
    }

    /// 几个条目头上那几样
    private func heads(_ rows: [OwnedRow], _ files: [DirectionFile], whole: Bool) throws -> [Knowledge.EntryHead] {
        let items = try items(rows.map { $0.int("item") }), covers = try previews.covers(items.values.compactMap(\.id)),
            topics = try topics(entries: rows.compactMap { $0["id"] })
        return rows.compactMap { row in
            guard let id = row["id"], let item = items[row.int("item")] else { return nil }
            let direction = files.first { $0.id == row["direction"] }, fields = Self.fields(row), cover = item.id.flatMap { covers[$0] }
            return .init(id: id, title: row["title"] ?? "", summary: row["summary"] ?? "", stake: row["stake"].flatMap { $0.isEmpty ? nil : $0 },
                fields: fields,
                         take: direction.flatMap { Self.take($0.use, fields, row["body"] ?? "", whole: whole) }, cover: cover?.url,
                         coverSize: cover.flatMap { $0.size.allSatisfy { $0 > 0 } ? $0.size : nil }, item: item,
                         madeAt: row.date("made_at"), updatedAt: row.date("updated_at"), edited: !Self.edited(row).fields.isEmpty,
                             starred: row.int("starred") == 1,
                         outdated: direction != nil && direction?.version != row["direction_version"], topics: topics[id] ?? [],
                         idea: direction?.use == .pick ? idea(row) : nil)
        }
    }

    /// 几个条目各长进了哪几个主题
    func topics(entries: [String]) throws -> [String: [Knowledge.Ref]] {
        guard !entries.isEmpty else { return [:] }
        var found: [String: [Knowledge.Ref]] = [:]
        for row in try database.rows("""
            SELECT s.entry, f.parent FROM kb_sayings s JOIN kb_sources o ON o.saying = s.id JOIN kb_claims c ON c.id = o.claim AND c.gone_at IS NULL
              JOIN kb_places p ON p.claim = c.id AND p.gone_at IS NULL JOIN kb_nodes f ON f.id = p.facet
            WHERE s.state = 'settled' AND s.entry IN (\(Self.marks(entries.count))) ORDER BY s.entry, s.position, p.rowid
            """, entries.map(SQLite.Value.text)) {
            guard let entry = row[0].text, let topic = try row[1].text.flatMap({ try shape[$0] }),
                found[entry]?.contains(where: { $0.id == topic.id }) != true else {
                continue
            }
            found[entry, default: []].append(.init(id: topic.id, name: topic.name))
        }
        return found
    }

    /// 一条说法（SQL 里叫 c）放着的头一处：一条说法能放好几页，只说得下一页的地方写这一处的
    static let firstPlace = "(SELECT id FROM kb_places WHERE claim = c.id AND gone_at IS NULL ORDER BY rowid LIMIT 1)"

    /// 条目附带的说法，照写下的先后。收起来的不给；方向不沉淀的，等着的那几句算不上树
    func said(entries: [String] = [], cells: [String] = [], _ files: [DirectionFile]) throws -> [(entry: String, said: Knowledge.Said)] {
        let ids = entries + cells
        guard !ids.isEmpty else { return [] }
        let settling = Set(files.filter(\.settles).compactMap(\.id))
        return try database.rows("""
            SELECT s.entry, s.id, s.text, s.kind, s.origin, s.who, s.quotes, s.state, s.waiting, s.why, o.claim, o.relation, f.parent, e.direction
            FROM kb_sayings s JOIN kb_entries e ON e.id = s.entry LEFT JOIN kb_sources o ON o.saying = s.id AND s.state = 'settled'
              LEFT JOIN kb_claims c ON c.id = o.claim LEFT JOIN kb_places p ON p.id = \(Self.firstPlace) LEFT JOIN kb_nodes f ON f.id = p.facet
            WHERE s.\(cells.isEmpty ? "entry" : "waiting") IN (\(Self.marks(ids.count))) AND s.state != 'aside' ORDER BY e.made_at, e.id, s.position, s.id
            """, ids.map(SQLite.Value.text)).compactMap { row in
            guard let entry = row[0].text, let id = row[1].text, let text = row[2].text, let kind = row[3].text.flatMap(Knowledge.Kind.init(rawValue:)),
                  var state = row[7].text.flatMap(Knowledge.SaidState.init(rawValue:)) else { return nil }
            if state == .pending, !settling.contains(row[13].text ?? "") { state = .skipped }
            let topic = try state == .settled ? row[12].text.flatMap { try shape[$0] }.map { Knowledge.Ref(id: $0.id, name: $0.name) } : nil
            let settled = row[10].text.flatMap { claim in
                row[11].text.flatMap(Knowledge.Relation.init(rawValue:)).map { Knowledge.SaidRest.Settled(claim: claim, relation: $0) }
            }
            return (entry, .init(.init(id: id, text: text, kind: kind, from: row[4].text.flatMap(Knowledge.Origin.init(rawValue:)), who: row[5].text,
                state: state, topic: topic),
                                 .init(quotes: (Self.read([KeptQuote].self, row[6]) ?? []).map(\.shown), settled: settled, waiting: row[8].text,
                                       why: row[9].text.flatMap { $0.isEmpty ? nil : $0 })))
        }
    }

    // MARK: - 一个条目

    func entry(_ id: String) throws -> Knowledge.Entry {
        let files = try directions.list()
        guard let row = try rows("FROM kb_entries e WHERE e.id = ? AND e.removed_at IS NULL", [.text(id)]).first,
            let head = try heads([row], files, whole: true).first else {
            throw Rejection(status: 404, message: "找不到这个条目，可能已被删除")
        }
        let edited = Self.edited(row), kept = Self.read([KeptMedia].self, row.row["media"]) ?? []
        let thumbs = try head.item.id.map { try previews.thumbs(item: $0, urls: kept.map { $0.cover ?? $0.url }) } ?? [:]
        let media = kept.map { Knowledge.Media(kind: $0.kind, n: $0.n, thumb: thumbs[$0.cover ?? $0.url] ?? ($0.n == 1 && thumbs.isEmpty ? head.cover : nil)) }
        return .init(head, .init(
            direction: ref(row["direction"], files), body: row["body"] ?? "", media: media.isEmpty ? nil : media,
            quotes: (Self.read([KeptQuote].self, row.row["quotes"]) ?? []).map(\.shown), claims: try said(entries: [id], files).map(\.said),
            made: .init(directionVersion: row["direction_version"] ?? "", current: !head.outdated, model: row["model"] ?? "", at: row.date("made_at")),
            editedFields: edited.fields, ai: edited.written,
            siblings: try rows("""
                FROM kb_entries e WHERE e.item = ? AND e.id != ? AND e.aside_at IS NULL AND e.removed_at IS NULL ORDER BY e.made_at, e.position, e.id
                """, [.integer(row.int("item")), .text(id)])
                .map { .init(id: $0["id"] ?? "", title: $0["title"] ?? "", direction: ref($0["direction"], files)) },
            near: try near(id, row.int("item"), files)))
    }

    func ref(_ direction: String?, _ files: [DirectionFile]) -> Knowledge.DirectionRef {
        files.first { $0.id == direction }?.ref ?? .init(id: direction ?? "", name: "已删除的方向", icon: "list")
    }

    /// 别的收藏里相近的：撑着同一句说法的最近，再是同一面、同一个主题的
    private func near(_ id: String, _ item: Int64, _ files: [DirectionFile]) throws -> [Knowledge.Near] {
        let found = try database.rows("""
            SELECT s2.entry, SUM(CASE WHEN c2.id = c.id THEN 100 WHEN p2.facet = p.facet THEN 10 ELSE 1 END) AS score
            FROM kb_sayings s JOIN kb_sources o ON o.saying = s.id JOIN kb_claims c ON c.id = o.claim AND c.gone_at IS NULL
              JOIN kb_places p ON p.claim = c.id AND p.gone_at IS NULL JOIN kb_nodes f ON f.id = p.facet JOIN kb_nodes f2 ON f2.parent = f.parent
              JOIN kb_places p2 ON p2.facet = f2.id AND p2.gone_at IS NULL JOIN kb_claims c2 ON c2.id = p2.claim AND c2.gone_at IS NULL
              JOIN kb_sources o2 ON o2.claim = c2.id JOIN kb_sayings s2 ON s2.id = o2.saying JOIN kb_entries e2 ON e2.id = s2.entry
            WHERE s.entry = ? AND e2.item != ? AND e2.aside_at IS NULL AND e2.removed_at IS NULL GROUP BY s2.entry ORDER BY score DESC, s2.entry LIMIT 5
            """, [.text(id), .integer(item)]).compactMap { $0[0].text }
        guard !found.isEmpty else { return [] }
        let rows = try rows("FROM kb_entries e WHERE e.id IN (\(Self.marks(found.count)))", found.map(SQLite.Value.text)),
            items = try items(rows.map { $0.int("item") })
        return found.compactMap { id in
            guard let row = rows.first(where: { $0["id"] == id }), let item = items[row.int("item")] else { return nil }
            return .init(id: id, title: row["title"] ?? "", direction: ref(row["direction"], files), item: item)
        }
    }

    // MARK: - 一条收藏拆出了什么

    /// 是哪条收藏，和它在知识库里的编号；还没拆过的没有编号
    func found(source: String, sourceId: String) throws -> (item: Knowledge.Item, kept: Int64?) {
        let identity = [SQLite.Value.text(source), .text(sourceId)]
        let known = try database.rows("SELECT k.id FROM items i JOIN kb_items k ON k.item_id = i.id WHERE i.source = ? AND i.source_id = ?", identity)
            .first?[0].integer
            ?? database.rows("SELECT id FROM kb_items WHERE item_id IS NULL AND source = ? AND source_id = ? ORDER BY id DESC LIMIT 1", identity)
                .first?[0].integer
        if let known, let item = try items([known])[known] { return (item, known) }
        guard let item = try unsplit(source: source, sourceId: sourceId) else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        return (item, nil)
    }

    /// source/平台编号；还没拆过的也答得上来：几样都空着
    func grown(source: String, sourceId: String) throws -> Knowledge.ItemEntries {
        let (item, kept) = try found(source: source, sourceId: sourceId)
        guard let known = kept else { return .init(item: item, entries: [], none: [], topics: [], waiting: 0) }
        let files = try directions.list()
        let entries = try rows("FROM kb_entries e WHERE e.item = ? AND e.aside_at IS NULL AND e.removed_at IS NULL ORDER BY e.made_at, e.position, e.id",
            [.integer(known)])
        let none = try database.rows("SELECT direction, none, at FROM kb_splits WHERE item = ? AND none IS NOT NULL ORDER BY at, direction", [.integer(known)])
        let says = try says(known, files)
        var grown: [Knowledge.ItemEntries.Grown] = []
        for id in says.compactMap(\.topic) {
            if let at = grown.firstIndex(where: { $0.id == id }) { grown[at].claims += 1 } else if let topic = try shape[id] {
                grown.append(.init(id: id, name: topic.name, path: try shape.path(to: id).map(\.name), claims: 1))
            }
        }
        return .init(item: item, verdict: try ranked(known).first?.verdict, entries: entries.map { row in
            .init(id: row["id"] ?? "", title: row["title"] ?? "", direction: ref(row["direction"], files), madeAt: row.date("made_at"),
                  outdated: files.first { $0.id == row["direction"] }.map { $0.version != row["direction_version"] } ?? false)
        }, none: none.map { .init(direction: ref($0[0].text, files), why: $0[1].text ?? "", at: Self.date($0[2])) }, topics: grown,
            waiting: Set(says.compactMap(\.waiting)).count, says: says.isEmpty ? nil : says)
    }

    /// 一份里有几句说法
    func said(in entry: String) throws -> Int {
        Int(try database.rows("SELECT COUNT(*) FROM kb_sayings WHERE entry = ? AND state != 'aside'", [.text(entry)])[0][0].integer ?? 0)
    }

    /// 一条收藏拆出的每一句，和它长成的那一句
    static let saidOfItem = """
        SELECT s.id, s.text, s.state, s.waiting, s.why, o.relation, o.fault, COALESCE(json_extract(c.mine, '$.mark'), c.mark), f.parent, e.direction
        FROM kb_entries e JOIN kb_sayings s ON s.entry = e.id AND s.state != 'aside' LEFT JOIN kb_sources o ON o.saying = s.id AND s.state = 'settled'
          LEFT JOIN kb_claims c ON c.id = o.claim AND c.gone_at IS NULL LEFT JOIN kb_places p ON p.id = \(firstPlace) LEFT JOIN kb_nodes f ON f.id = p.facet
        WHERE e.item = ? AND e.aside_at IS NULL AND e.removed_at IS NULL ORDER BY e.made_at, e.position, e.id, s.position, s.id
        """
    /// 没经过条目、直接从收藏读出来的每一句（KnowledgeStore+Study）
    static let readOfItem = """
        SELECT o.id, o.text, 'settled', NULL, NULL, o.relation, COALESCE(o.fault, CASE c.state WHEN 'wrong' THEN 'wrong' WHEN 'ended' THEN 'outdated'
          WHEN 'changed' THEN 'outdated' END), COALESCE(json_extract(c.mine, '$.mark'), c.mark), f.parent, NULL
        FROM kb_sources o JOIN kb_claims c ON c.id = o.claim AND c.gone_at IS NULL JOIN kb_places p ON p.id = \(firstPlace) JOIN kb_nodes f ON f.id = p.facet
        WHERE o.item = ? AND o.saying IS NULL AND NOT \(isInherited) ORDER BY o.rowid
        """

    /// 长到树上的写着长进了哪个主题；没长上去的，AI 写了为什么就带着。不沉淀的方向拆出的不算：它们不等着长到树上
    private func says(_ kept: Int64, _ files: [DirectionFile]) throws -> [Knowledge.ItemEntries.Say] {
        let settling = Set(files.filter(\.settles).compactMap(\.id))
        return try (database.rows(Self.saidOfItem, [.integer(kept)]) + database.rows(Self.readOfItem, [.integer(kept)])).compactMap { row in
            guard let id = row[0].text, let text = row[1].text, let state = row[2].text.flatMap(Knowledge.SaidState.init(rawValue:)) else { return nil }
            if state == .pending, !settling.contains(row[9].text ?? "") { return nil }
            let topic = try row[8].text.flatMap { try shape[$0]?.id }
            let mark = row[7].text.flatMap(Knowledge.Mark.init(rawValue:)).map { mark in
                Knowledge.Standing(fault: row[6].text.flatMap(Knowledge.Fault.init(rawValue:)), mark: mark,
                                   relation: row[5].text.flatMap(Knowledge.Relation.init(rawValue:)) ?? .same)
            }
            return .init(id: id, text: text, state: state, topic: topic, mark: mark, waiting: state == .waiting ? row[3].text : nil,
                         why: state == .skipped ? row[4].text.flatMap { $0.isEmpty ? nil : $0 } : nil)
        }
    }

    /// 收藏里有、还没拆过的
    private func unsplit(source: String, sourceId: String) throws -> Knowledge.Item? {
        try database.rows("""
            SELECT id, COALESCE(NULLIF(author_name, ''), author_handle), COALESCE(lead_translated, lead), saved_at, url,
              (trashed_at IS NOT NULL) + (archived IS NOT NULL), published_at
            FROM items LEFT JOIN item_previews ON item_id = id WHERE source = ? AND source_id = ?
            """, [.text(source), .text(sourceId)]).first.map { row in
            .init(key: source + "/" + sourceId, id: row[0].integer, source: source, sourceId: sourceId, author: row[1].text ?? "",
                  title: Self.title(row[2].text ?? ""), savedAt: Self.date(row[3]), publishedAt: Self.published(row[6], saved: Self.date(row[3])),
                  url: row[4].text ?? "", state: Self.state(row[5]))
        }
    }
}
