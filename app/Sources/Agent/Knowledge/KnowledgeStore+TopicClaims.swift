import Foundation

// 读：一页上放着的说法，算数的一句一行，不算数了的留着当时的样子，和撑着它们的收藏。
extension KnowledgeStore {
    /// 放在这一页上的一处
    struct Placed {
        let row: OwnedRow
        let facet: String
        let label: String?
        /// 给用户看的短句。整句用户改过、短句没跟着改的是 nil
        let short: String?
        /// 时间线上写的那一句
        let event: String?
        /// 空字：不归「写正文」管，或者已经写进去了；nil：等着写；别的：没写进去，为什么
        let unused: String?
        var supports: [Knowledge.Support] = []
        /// 是谁说的：直接这么说的几个，没有就给补充的、说得相反的
        var who: [String] = []
        /// 头一处出处是哪天说的
        var day: String?
        /// 哪条收藏一来，它就不算数了、说不准了、有了新的说法
        var over: String?

        var id: String { row["id"] ?? "" }
        var state: String { row["state"] ?? "current" }
        var isLive: Bool { state == "current" || state == "unsure" }
        /// 有小名字、短句：读收藏时直接写成一行的，不是等着写成正文的那种
        var isNamed: Bool { label != nil || short != nil }

        /// 不算数了：换成了哪一句。became 也可能只是「凭哪一句划掉的」，小名字一样才算是它的新说法
        func turned(into other: Placed) -> Bool {
            row["became"] == other.id && (state != "ended" || (label != nil && label == other.label))
        }
    }

    /// 几面里放着的，照先后；小名字一样的挨着放
    func placed(in facets: [String]) throws -> [Placed] {
        guard !facets.isEmpty else { return [] }
        let columns = KnowledgeTable.claims.columns, own = columns.count
        var found: [Placed] = []
        for row in try database.rows("""
            SELECT \(columns.map { "c." + $0 }.joined(separator: ", ")), p.facet, p.unused, p.label, p.short, p.event, p.mine
            FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
            WHERE p.facet IN (\(Self.marks(facets.count))) AND p.gone_at IS NULL ORDER BY p.position, c.id
            """, facets.map(SQLite.Value.text)) {
            let claim = OwnedRow(Dictionary(uniqueKeysWithValues: zip(columns, row)))
            func text(_ at: Int) -> String? { row[own + at].text.flatMap { $0.isEmpty ? nil : $0 } }
            guard let facet = row[own].text else { continue }
            let short = KnowledgeTable.mine(row[own + 5].text)["short"] ?? (claim.mine["text"] == nil ? text(3) : nil)
            found.append(.init(row: claim, facet: facet, label: text(2), short: short,
                               event: text(4), unused: row[own + 1].text))
        }
        let backing = try backing(of: found.map(\.id)), over = try over(found)
        for at in found.indices {
            let all = backing[found[at].id] ?? [], direct = all.filter { $0.support.relation == .same }
            (found[at].supports, found[at].day) = (all.map(\.support), all.first?.day)
            found[at].who = (direct.isEmpty ? all : direct).map(\.who).filter { !$0.isEmpty }
            found[at].over = over[found[at].id]
        }
        var first: [String: Int] = [:]
        let rank = found.enumerated().map { at, one -> Int in
            guard let label = one.label else { return at }
            let key = one.facet + "\n" + label
            if first[key] == nil { first[key] = at }
            return first[key] ?? at
        }
        let order = Dictionary(facets.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return found.indices.sorted { a, b in
            (order[found[a].facet] ?? 0, rank[a], a) < (order[found[b].facet] ?? 0, rank[b], b)
        }.map { found[$0] }
    }

    /// 算数的几句。told 是正文里已经讲着的；rows 是这一页各节都没有写成正文，一句一行摆着
    func claims(_ placed: [Placed], on topic: String, _ told: (claims: Set<String>, rows: Bool)) throws -> [Knowledge.Claim] {
        let live = placed.filter(\.isLive), also = try also(live.map(\.id), besides: topic), here = Set(live.map(\.id))
        let rows = told.rows && live.contains { $0.unused == "" || $0.isNamed }
        return live.compactMap { one in
            let row = one.row, fields = ["text", "kind", "mark"]
            guard let kind = row["kind"].flatMap(Knowledge.Kind.init(rawValue:)),
                  let mark = row["mark"].flatMap(Knowledge.Mark.init(rawValue:)) else { return nil }
            let newer = row["because"].map { why in Knowledge.Newer(why: why, claim: row["became"].flatMap { here.contains($0) ? $0 : nil }) }
            let isRow = !told.claims.contains(one.id) && (rows || (one.isNamed && one.unused?.isEmpty ?? true))
            // 用户自己定的标记，AI 写的凭什么就对不上了
            return .init(id: one.id, facet: one.facet, kind: kind, text: row["text"] ?? "", mark: mark,
                         why: row.mine["mark"] == nil ? row["why"] ?? "" : "手动标记",
                         supports: one.supports, checked: Self.read([Knowledge.Check].self, row.row["checked"]) ?? [], editedFields: row.edited(fields),
                         ai: row.written(fields), unused: one.unused.flatMap { $0.isEmpty ? nil : $0 }, row: isRow ? true : nil,
                         label: one.label, short: one.short,
                         holds: row["holds"], since: row["since"], until: row["until"], doubt: one.state == "unsure" ? row["because"] ?? "" : nil,
                         newer: one.state == "current" ? newer : nil,
                         over: one.over, whole: row.int("whole") == 1 ? true : nil, was: Self.was(one, placed), also: also[one.id])
        }
    }

    /// 正文里已经讲着的几句，和是不是一节都没写成正文。「结论」「常见误解」引过的不算：它讲的那几句，在自己那一节里照样有一行
    func told(_ paragraphs: [Knowledge.Paragraph], besides sections: [String: String]) -> (claims: Set<String>, rows: Bool) {
        let body = paragraphs.filter { one in one.facet.map { sections[$0] == nil } ?? true }
        return (Set(body.flatMap { KnowledgePage.cited($0.text) }), !body.contains { $0.by == .ai && $0.facet != nil })
    }

    /// 这一句原来是哪几句，一直往前找，新的在前
    private static func was(_ one: Placed, _ all: [Placed]) -> [String]? {
        var found: [String] = [], next = [one]
        while let now = next.first {
            next.removeFirst()
            for old in all where !old.isLive && old.turned(into: now) && !found.contains(old.id) {
                found.append(old.id)
                next.append(old)
            }
        }
        return found.isEmpty ? nil : found
    }

    /// 不算数了的几句，后来划掉的在前
    func past(_ placed: [Placed]) throws -> [Knowledge.Past] {
        placed.enumerated().filter { !$1.isLive }.sorted { a, b in
            (a.element.row["updated_at"] ?? "", b.offset) > (b.element.row["updated_at"] ?? "", a.offset)
        }.compactMap { _, one in
            guard let state = Knowledge.Past.State(rawValue: one.state), let mark = one.row["mark"].flatMap(Knowledge.Mark.init(rawValue:)) else { return nil }
            return .init(id: one.id, facet: one.facet, label: one.label, text: one.row["text"] ?? "", short: one.short, mark: mark, state: state,
                         until: one.row["until"], why: one.row["because"] ?? "", became: one.row["became"], over: one.over,
                         support: one.supports.first, day: one.day)
        }
    }

    // MARK: - 别的几页

    private func also(_ claims: [String], besides topic: String) throws -> [String: [Knowledge.Ref]] {
        var found: [String: [Knowledge.Ref]] = [:]
        for (claim, pages) in try homes(of: claims) {
            let others = try pages.filter { $0 != topic }.compactMap { try shape[$0] }.map { Knowledge.Ref(id: $0.id, name: $0.name) }
            if !others.isEmpty { found[claim] = others }
        }
        return found
    }

    /// 变过的几句，各是哪条收藏一来就变的
    private func over(_ placed: [Placed]) throws -> [String: String] {
        let by = Dictionary(placed.compactMap { one in one.row.row["turned_by"]?.integer.map { (one.id, $0) } }, uniquingKeysWith: { a, _ in a })
        let items = try items(by.values)
        return by.compactMapValues { items[$0]?.key }
    }

    // MARK: - 撑着它们的收藏

    /// 没经过条目、直接从收藏读出来的（KnowledgeStore+Study），条目那几样照收藏写：号是它的出处的，标题是收藏的
    private func backing(of claims: [String]) throws -> [String: [(day: String?, who: String, support: Knowledge.Support)]] {
        var found: [String: [(item: Int64, day: String?, support: Knowledge.Support)]] = [:], seen: Set<Int64> = []
        let onTree = try directions.onTree()
        for chunk in Self.chunks(claims) {
            for row in try database.rows("""
                SELECT o.claim, s.id, s.entry, o.text, o.origin, o.who, o.quotes, o.relation, e.title, e.stake, e.mine, o.item, e.removed_at, o.fault, o.note,
                  e.direction, o.id, o.day, \(Self.isInherited)
                FROM kb_sources o JOIN kb_claims c ON c.id = o.claim LEFT JOIN kb_sayings s ON s.id = o.saying LEFT JOIN kb_entries e ON e.id = s.entry
                WHERE o.claim IN (\(Self.marks(chunk.count))) ORDER BY o.position, o.id
                """, chunk.map(SQLite.Value.text)) {
                guard let claim = row[0].text, let source = row[16].text, let item = row[11].integer else { continue }
                let saying = row[1].text ?? source, entry = row[2].text ?? source
                let mine = KnowledgeTable.mine(row[10].text), stake = mine["stake"] ?? row[9].text
                seen.insert(item)
                found[claim, default: []].append((item, row[17].text, .init(
                    claim: saying, entry: entry, title: mine["title"] ?? row[8].text ?? "", item: "",
                        relation: row[7].text.flatMap(Knowledge.Relation.init(rawValue:)) ?? .same,
                    text: row[3].text ?? "", from: row[4].text.flatMap(Knowledge.Origin.init(rawValue:)), who: row[5].text,
                        stake: stake?.isEmpty == true ? nil : stake,
                    quotes: (Self.read([KeptQuote].self, row[6]) ?? []).map(\.shown), fault: row[13].text.flatMap(Knowledge.Fault.init(rawValue:)),
                        note: row[14].text, removed: row[12] == .null ? nil : true, onTree: row[1] == .null || row[15].text == onTree ? true : nil,
                        was: row[18].integer == 1 ? true : nil)))
            }
        }
        let items = try items(seen)
        return found.mapValues { all in
            all.compactMap { one in
                items[one.item].map { item in
                    var support = one.support
                    support.item = item.key
                    if support.title.isEmpty { support.title = item.title }
                    return (one.day, Speaker.name((support.from == .relayed ? support.who : nil) ?? item.author), support)
                }
            }
        }
    }
}
