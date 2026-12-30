import Foundation

/// 树上的几样小动作。AI 沉淀（KnowledgeStore+Settle）和用户改（+Change）都用这几个，守的规矩一样：
/// 新添的排在同一层最后；用户起的名字放在用户自己那一格；一句说法能放好几页，一页上只放一处；空了的面、空了的待归类自己收掉。
extension KnowledgeTurn {
    typealias Level = Knowledge.Level

    // MARK: - 找

    /// 这一处现在在哪：并进别处的跟过去；拿掉了、没有这个号是 nil
    func home(of id: String) throws -> (id: String, kind: Level, row: Row)? {
        var id = id
        for _ in 0..<50 {
            guard let row = try row(.nodes, id), let kind = row["kind"]?.text.flatMap(Level.init(rawValue:)) else { return nil }
            if row["gone_at"] ?? .null == .null { return (id, kind, row) }
            guard let next = row["gone_to"]?.text else { return nil }
            id = next
        }
        return nil
    }

    /// 提示里怎么称呼要找的那一处
    private static func noun(_ levels: Set<Level>) -> String {
        if levels == [.facet] { return "这个方面" }
        if levels.contains(.topic) { return levels.count > 2 ? "这一项" : "这个主题" }
        return "这个分支"
    }

    /// 要的那一处得在树上、是这几层里的，不然说清楚
    func node(_ id: String?, _ levels: Set<Level>, _ what: String) throws -> (id: String, kind: Level, row: Row) {
        guard let id else { throw Rejection(status: 400, message: "没说\(what)是哪一个") }
        guard let found = try home(of: id) else {
            // AI 想的工夫里用户拿掉了：这一步不做，别的照做
            if hand == .ai, let gone = try row(.nodes, id) { throw Declined(why: "「\(Self.name(gone))」用户已经删除") }
            throw Rejection(status: 404, message: "找不到\(Self.noun(levels))，可能已被删除")
        }
        guard levels.contains(found.kind) else { throw Rejection(status: 400, message: "\(what)的层级不对") }
        return found
    }

    func claim(_ id: String?) throws -> (id: String, row: Row) {
        guard let id, let row = try row(.claims, id) else { throw Rejection(status: 404, message: "找不到这条说法，可能已被删除") }
        guard row["gone_at"] ?? .null == .null else {
            if hand == .ai { throw Declined(why: "\(Self.brief(Self.shown(row)))用户已经删除") }
            throw Rejection(status: 404, message: "找不到这条说法，可能已被删除")
        }
        return (id, row)
    }

    func saying(_ id: String?) throws -> (id: String, row: Row) {
        guard let id, let row = try row(.sayings, id) else { throw Rejection(status: 404, message: "找不到这条说法，可能已被删除") }
        return (id, row)
    }

    /// 名字给用户看的那份
    static func name(_ row: Row) -> String { KnowledgeTable.mine(row["mine"]?.text)["name"] ?? row["name"]?.text ?? "" }
    func name(of id: String) throws -> String { try row(.nodes, id).map(Self.name) ?? "" }

    /// 更新记录里提到一句说法：太长的只写开头
    static func brief(_ text: String) -> String { "「\(KnowledgeWording.head(of: text))」" }
    static func shown(_ row: Row, _ field: String = "text") -> String { KnowledgeTable.mine(row["mine"]?.text)[field] ?? row[field]?.text ?? "" }

    /// 在着的下一层，照先后
    func children(of id: String?, _ kind: Level? = nil) throws -> [(id: String, row: Row)] {
        try database.rows("SELECT id FROM kb_nodes WHERE parent IS ? AND gone_at IS NULL ORDER BY position, id", [id.map(SQLite.Value.text) ?? .null])
            .compactMap { found in
                guard let id = found[0].text, let row = try row(.nodes, id), kind == nil || row["kind"]?.text == kind?.rawValue else { return nil }
                return (id, row)
            }
    }

    /// 同一层里叫这个名字的
    func child(of id: String?, _ kind: Level, named name: String) throws -> String? {
        let name = name.trimmingCharacters(in: .whitespaces)
        return try children(of: id, kind).first { Self.name($0.row) == name }?.id
    }

    func next(_ table: KnowledgeTable, _ column: String, _ value: String?) throws -> SQLite.Value {
        try database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM \(table.rawValue) WHERE \(column) IS ?", [value.map(SQLite.Value.text) ?? .null])[0][0]
    }

    /// 上面几层的名字，从主干往下
    func place(of id: String) throws -> [String] {
        var path: [String] = [], next = try row(.nodes, id)?["parent"]?.text
        while let above = next, let row = try row(.nodes, above), path.count < 8 {
            path.insert(Self.name(row), at: 0)
            next = row["parent"]?.text
        }
        return path
    }

    // MARK: - 添

    /// 添一处，排在最后；first 是排在最前头。用户添的名字、收什么都算用户写的，AI 那几栏空着
    func grow(_ kind: Level, under parent: String?, name: String, takes: String? = nil, excludes: String? = nil, first: Bool = false) throws -> String {
        let id = KnowledgeID.new(kind == .facet ? .facet : .node)
        let words = ["name": name, "takes": takes, "excludes": excludes].compactMapValues { $0 }, above = parent.map(SQLite.Value.text) ?? .null
        let place = try first ? database.rows("SELECT COALESCE(MIN(position), 1) - 1 FROM kb_nodes WHERE parent IS ?", [above])[0][0]
            : next(.nodes, "parent", parent)
        var row: Row = ["id": .text(id), "kind": .text(kind.rawValue), "parent": above, "position": place,
                        "created_at": .text(stamp), "updated_at": .text(stamp)]
        if hand == .user {
            row["name"] = .text("")
            row["mine"] = KnowledgeTable.json(words).map(SQLite.Value.text) ?? .null
        } else {
            row.merge(words.mapValues(SQLite.Value.text)) { $1 }
        }
        try insert(.nodes, row)
        return id
    }

    /// 树上添一句，由条目里的那一句撑着（没有的，靠查到的那几处），放在一面里。mark、why 没给的照类别写
    func plant(_ saying: String?, in facet: String, text: String? = nil, kind: Knowledge.Kind? = nil, mark: Knowledge.Mark? = nil, why: String? = nil,
               checked: [Knowledge.Check] = []) throws -> String {
        let said = try saying.map { try self.saying($0).row } ?? [:]
        let kind = kind ?? said["kind"]?.text.flatMap(Knowledge.Kind.init(rawValue:)) ?? .fact
        let mark = mark ?? (kind == .opinion ? .opinion : saying == nil ? .confirmed : .single)
        let id = KnowledgeID.new(.claim)
        try insert(.claims, [
            "id": .text(id), "text": .text(text ?? said["text"]?.text ?? ""), "kind": .text(kind.rawValue), "mark": .text(mark.rawValue),
            "why": .text(try why ?? reason(for: mark, said)), "checked": try KnowledgeStore.json(checked), "updated_at": .text(stamp), "mine": placed,
        ])
        try put(id, in: facet)
        if let saying { try hold(id, by: saying, .same) }
        return id
    }

    /// 没说凭什么的：看法写是谁的，单一来源写是谁说的
    private func reason(for mark: Knowledge.Mark, _ said: Row) throws -> String {
        guard let entry = said["entry"]?.text else { return "" }
        let author = try database.rows("""
            SELECT CASE WHEN i.id IS NULL THEN k.author ELSE COALESCE(NULLIF(p.author_name, ''), i.author_handle) END
            FROM kb_entries e JOIN kb_items k ON k.id = e.item LEFT JOIN items i ON i.id = k.item_id LEFT JOIN item_previews p ON p.item_id = i.id
            WHERE e.id = ?
            """, [.text(entry)]).first?[0].text ?? ""
        let relayed = said["origin"]?.text == Knowledge.Origin.relayed.rawValue, who = said["who"]?.text
        guard mark == .opinion else { return KnowledgeWording.alone((relayed ? who : nil) ?? author) }
        return KnowledgeWording.opinion(of: author, relayed: relayed, who: who)
    }

    /// 条目里的一句撑着树上的一句：离开待归类，记成长到树上了。以前长在别处、那一处已经拿掉的，挪过来
    func hold(_ claim: String, by saying: String, _ relation: Knowledge.Relation) throws {
        let said = try self.saying(saying).row
        let now: Row = ["claim": .text(claim), "relation": .text(relation.rawValue), "at": .text(stamp), "position": try next(.sources, "claim", claim)]
        if let old = try source(of: saying), let id = old["id"]?.text {
            if let there = old["claim"]?.text, let other = try row(.claims, there), other["gone_at"] ?? .null == .null {
                throw Rejection(status: 409, message: "\(Self.brief(Self.shown(said)))已经归入知识树")
            }
            try update(.sources, id, now)
        } else {
            guard let words = try words(of: saying) else { throw Misuse(what: "\(saying) 没有条目") }
            try insert(.sources, now.merging(words) { $1 }.merging(["id": .text(KnowledgeID.new(.source)), "saying": .text(saying)]) { $1 })
        }
        try move(saying, to: "settled")
    }

    /// 这一面、这个主题动过了：列表照它排「最近动过」
    func bump(facet: String?) throws {
        guard let facet, let topic = try topic(ofFacet: facet) else { return }
        try update(.nodes, facet, ["updated_at": .text(stamp)])
        try bump(topic: topic)
    }

    func bump(topic: String) throws { try update(.nodes, topic, ["updated_at": .text(stamp)]) }

    // MARK: - 要重写

    /// 这一句拿掉了、改了字：它在的每一页，引它的几段记成要重写
    func stale(citing claim: String) throws { for place in try places(of: claim) { try stale(citing: claim, onPageOf: place.facet) } }

    /// 这一句从那一页挪走了、拿掉了：那一页里引它的几段记成要重写
    func stale(citing claim: String, onPageOf facet: String) throws {
        guard let topic = try topic(ofFacet: facet) else { return }
        try stale(page: topic) { $0.contains(claim) }
    }

    /// 这一面来了新的说法：它那一段记成要重写。用户自己写的段不记：AI 不会去重写它
    func stale(facet: String) throws {
        for found in try database.rows("SELECT id, mine FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL", [.text(facet)]) {
            if let id = found[0].text, KnowledgeTable.mine(found[1].text)["text"] == nil { try update(.paragraphs, id, ["stale": .integer(1)]) }
        }
    }

    /// 一页的面搬过以后：引着别的主题里的说法的几段，记成要重写
    func recheck(page topic: String) throws {
        let here = Set(try database.rows("""
            SELECT c.id FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL JOIN kb_claims c ON c.id = p.claim
            WHERE f.parent = ? AND c.gone_at IS NULL AND f.gone_at IS NULL
            """, [.text(topic)]).compactMap { $0[0].text })
        try stale(page: topic) { !here.isSuperset(of: $0) }
    }

    private func stale(page topic: String, _ changed: ([String]) -> Bool) throws {
        for found in try database.rows("SELECT id, text, mine FROM kb_paragraphs WHERE topic = ? AND gone_at IS NULL", [.text(topic)]) {
            guard let id = found[0].text, KnowledgeTable.mine(found[2].text)["text"] == nil, changed(KnowledgePage.cited(found[1].text ?? "")) else { continue }
            try update(.paragraphs, id, ["stale": .integer(1)])
        }
    }

    // MARK: - 写没写进正文（kb_places.unused，一页记一页的）

    /// 那一页现在的字里有没有引着它；own 是只看用户自己写的几段
    func isCited(_ claim: String, onPageOf facet: String?, own: Bool = false) throws -> Bool {
        guard let topic = try topic(ofFacet: facet) else { return false }
        return try database.rows("SELECT text, mine FROM kb_paragraphs WHERE topic = ? AND gone_at IS NULL", [.text(topic)]).contains { found in
            let mine = KnowledgeTable.mine(found[1].text)["text"]
            return KnowledgePage.cited(mine ?? (own ? "" : found[0].text ?? "")).contains(claim)
        }
    }

    /// 没写进正文的一句变了样，原来的理由不算数了，重新轮到写
    func reconsider(_ claim: String) throws {
        for place in try places(of: claim) {
            if let unused = place.row["unused"]?.text, !unused.isEmpty { try update(.places, place.id, ["unused": .null]) }
        }
    }

    /// 写着写进正文了，可那一页哪一段都没引它的，重新轮到写。那一节没有写成正文、一行一件事摆着的，它自己就是一行，不用
    func reconsider(ifUncited claim: String) throws {
        guard let row = try row(.claims, claim), row["gone_at"] ?? .null == .null else { return }
        for place in try places(of: claim) where place.row["unused"] == .text("") {
            guard try !database.rows("""
                SELECT 1 FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL AND json_extract(mine, '$.text') IS NULL LIMIT 1
                """, [.text(place.facet)]).isEmpty else { continue }
            if try !isCited(claim, onPageOf: place.facet) { try update(.places, place.id, ["unused": .null]) }
        }
    }

    /// 用户挪过来的一句：这一面还没写过它，重新轮到写。用户自己写的段里已经引着的不用
    func reconsider(moved place: Place, to facet: String) throws {
        try update(.places, place.id, ["unused": isCited(place.claim, onPageOf: facet, own: true) ? .text("") : .null])
    }

    /// 用户自己写的一段里引着的几句：就算写进去了
    func used(_ text: String, on topic: String?) throws {
        guard let topic else { return }
        for claim in KnowledgePage.cited(text) {
            guard let row = try row(.claims, claim), row["gone_at"] ?? .null == .null, let place = try place(of: claim, on: topic) else { continue }
            try update(.places, place.id, ["unused": .text("")])
        }
    }

    // MARK: - 待归类

    /// 条目里的一句换个去处：放进哪一格、长到树上、放回去重新归、不上树。离开的那一格空了就收掉
    func move(_ saying: String, to state: String, cell: String? = nil, why: String? = nil) throws {
        let old = try self.saying(saying).row["waiting"]?.text
        try update(.sayings, saying, ["state": .text(state), "waiting": cell.map(SQLite.Value.text) ?? .null, "why": why.map(SQLite.Value.text) ?? .null])
        if let old, old != cell { try close(ifEmpty: old) }
    }

    /// 空了的一格收掉；等着的几格都没了，那根想添的主干也收掉
    func close(ifEmpty cell: String) throws {
        guard let row = try row(.waiting, cell), row["done_at"] ?? .null == .null else { return }
        let inside = row["kind"]?.text == "trunk" ? "SELECT 1 FROM kb_waiting WHERE trunk = ? AND done_at IS NULL LIMIT 1"
            : "SELECT 1 FROM kb_sayings WHERE waiting = ? LIMIT 1"
        guard try database.rows(inside, [.text(cell)]).isEmpty else { return }
        try update(.waiting, cell, ["done_at": .text(stamp)])
        if let trunk = row["trunk"]?.text { try close(ifEmpty: trunk) }
    }

    /// 这一格里的几句，照放进来的先后
    func sayings(in cell: String) throws -> [String] {
        try database.rows("SELECT s.id FROM kb_sayings s JOIN kb_entries e ON e.id = s.entry WHERE s.waiting = ? ORDER BY e.made_at, e.id, s.position",
            [.text(cell)])
            .compactMap { $0[0].text }
    }

    // MARK: - 收

    /// 说法都走了的一面收掉：AI 写的那段跟着走；用户自己写的段留在页上，不再归哪一面。用户起过名字的，AI 不收
    func sweep(facet: String, into: String? = nil) throws {
        guard let row = try row(.nodes, facet), row["gone_at"] ?? .null == .null else { return }
        guard try isEmpty(facet) else { return }
        if hand == .ai, row["mine"] ?? .null != .null { return }
        for found in try database.rows("SELECT id, mine FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL", [.text(facet)]) {
            guard let id = found[0].text else { continue }
            if KnowledgeTable.mine(found[1].text)["text"] == nil { try update(.paragraphs, id, ["gone_at": .text(stamp)]) } else {
                // 用户写过的段，AI 的一回里不动它：这一面就先留着
                guard hand == .user else { return }
                try update(.paragraphs, id, ["facet": .null])
            }
        }
        try update(.nodes, facet, ["gone_at": .text(stamp), "gone_to": into.map(SQLite.Value.text) ?? .null])
        // 整页一句说法都没有了：本来就不装说法的几面（「从哪开始」）跟着收掉，它讲的都没了
        guard let topic = row["parent"]?.text, try database.rows("""
            SELECT 1 FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
            WHERE f.parent = ? AND f.gone_at IS NULL LIMIT 1
            """, [.text(topic)]).isEmpty else { return }
        for other in try children(of: topic, .facet) { try sweep(facet: other.id) }
    }

    /// 面都走了、用户又没在上面写过什么的主题收掉。into：东西去了哪个主题，还缺的、连着的跟过去
    func sweep(topic: String, into: String? = nil) throws {
        guard let row = try row(.nodes, topic), row["gone_at"] ?? .null == .null, row["name"]?.text?.isEmpty == false else { return }
        guard try children(of: topic).isEmpty,
              try database.rows("SELECT 1 FROM kb_paragraphs WHERE topic = ? AND gone_at IS NULL LIMIT 1", [.text(topic)]).isEmpty else { return }
        try update(.nodes, topic, ["gone_at": .text(stamp), "gone_to": into.map(SQLite.Value.text) ?? .null])
        if let into { try follow(topic: topic, into: into) }
    }

    /// 一个主题整个去了另一个（并进去、分出去、挪空了）：它还缺的、别的叫法、和别处连着的跟过去，不留在一个不在的主题上
    func follow(topic from: String, into: String) throws {
        for found in try database.rows("SELECT id FROM kb_aliases WHERE topic = ? ORDER BY rowid", [.text(from)]) {
            if let id = found[0].text { try update(.aliases, id, ["topic": .text(into)]) }
        }
        for found in try database.rows("SELECT id FROM kb_gaps WHERE topic = ? ORDER BY position, id", [.text(from)]) {
            guard let id = found[0].text else { continue }
            let last = try database.rows("SELECT COALESCE(MAX(position), -1) + 1 FROM kb_gaps WHERE topic = ?", [.text(into)])[0][0]
            try update(.gaps, id, ["topic": .text(into), "position": last])
        }
        for row in try database.rows("SELECT a, b, why, hand FROM kb_related WHERE a = ?1 OR b = ?1", [.text(from)]) {
            guard let a = row[0].text, let b = row[1].text else { continue }
            try delete(.related, key: [a, b])
            let pair = [a == from ? into : a, b == from ? into : b].sorted()
            guard try pair[0] != pair[1] && self.row(.related, key: pair) == nil else { continue }
            try insert(.related, ["a": .text(pair[0]), "b": .text(pair[1]), "why": row[2], "hand": row[3]])
        }
    }
}
