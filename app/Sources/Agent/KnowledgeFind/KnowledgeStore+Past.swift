import Foundation

// 找到的旧页、旧说法，交给读新来那一份的 AI 时带哪些字（工单 知识库 34）。
// 只给还算数的、说不准的；和给其他 AI 看的同一道关（ReaderGate）：只有「不给其他 AI 看」的收藏撑着的说法、主题不给，它们也撑着的那句换成别人的原话。
extension KnowledgeStore {
    struct PastClaim: Equatable, Sendable {
        var id: String
        var text: String
        var holds, since, until, dated: String?
        var unsure = false
        /// 字或者标记是用户自己定的：AI 不动它
        var own = false
        /// 谁说的，至多三个
        var who: [String] = []
        /// 头一处出处是哪天存的
        var saved: String?
        /// 在哪几页
        var pages: [String] = []

        /// 写给 AI 的那一行，前面的号由用的地方编
        var line: String {
            let days = [since, until].contains { $0 != nil } ? [since ?? "", until ?? ""].joined(separator: "～") : nil
            let notes = [holds.map { "条件：" + $0 }, days.map { (dated == "published" ? "发布的日子：" : "日子：") + $0 },
                         who.isEmpty ? nil : "谁说的：" + who.joined(separator: "、"), saved.map { "存于 " + $0 }].compactMap { $0 }
            return (unsure ? "【说不准】" : "") + text + (notes.isEmpty ? "" : "（" + notes.joined(separator: "；") + "）")
        }
    }

    struct PastPage: Equatable, Sendable {
        var id: String
        var name: String
        var aliases: [String] = []
        var what: String?
        var claims: [PastClaim] = []
        /// 每条在这一页的哪一节（说法的号 → 节名）
        var shelf: [String: String] = [:]
        /// 装不下、没给的还有几条
        var left = 0

        /// 这一页开头那几行
        var head: String {
            [name + (aliases.isEmpty ? "" : "　又叫：" + aliases.joined(separator: "、")), what.map { "是什么：" + $0 }].compactMap { $0 }.joined(separator: "\n")
        }
    }

    static let live = "c.gone_at IS NULL AND c.state IN ('current', 'unsure')"

    /// 库里每一页的名字和别的叫法
    func names() throws -> [(page: String, name: String)] {
        let topics = try rows(.nodes, "WHERE kind = 'topic' AND gone_at IS NULL", []).compactMap { row in row["id"].map { ($0, row["name"] ?? "") } }
        let known = Set(topics.map(\.0))
        return topics + (try rows(.aliases, "WHERE gone_at IS NULL", []).compactMap { row in
            row["topic"].flatMap { known.contains($0) ? ($0, row["name"] ?? "") : nil }
        })
    }

    static func homes(_ count: Int) -> String {
        """
        SELECT p.claim, f.parent FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND \(live)
          JOIN kb_nodes f ON f.id = p.facet AND f.gone_at IS NULL JOIN kb_nodes t ON t.id = f.parent AND t.gone_at IS NULL
        WHERE p.claim IN (\(marks(count))) AND p.gone_at IS NULL ORDER BY p.rowid
        """
    }

    /// 一页上还算数的几条，照页上的先后
    static let onPage = """
        SELECT p.claim, COALESCE(json_extract(f.mine, '$.name'), f.name) FROM kb_nodes f
          JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL JOIN kb_claims c ON c.id = p.claim AND \(live)
        WHERE f.parent = ? AND f.gone_at IS NULL ORDER BY f.position, p.position, p.rowid
        """

    /// 这几条各有哪几处出处，直接这么说的在前；「不给其他 AI 看」的不算
    static func voices(_ count: Int) -> String {
        """
        SELECT o.claim, COALESCE(o.who, k.author), k.saved_at, o.text FROM kb_sources o JOIN kb_items k ON k.id = o.item
        WHERE o.claim IN (\(marks(count))) AND k.withheld = 0 ORDER BY o.claim, o.relation != 'same', o.position, o.id
        """
    }

    /// 这几句说法现在在哪几页；不算数了的、一页都不在的没有
    func homes(of claims: [String]) throws -> [String: [String]] {
        var homes: [String: [String]] = [:]
        for chunk in Self.chunks(Array(Set(claims))) {
            for row in try database.rows(Self.homes(chunk.count), chunk.map(SQLite.Value.text)) {
                guard let claim = row[0].text, let topic = row[1].text, homes[claim]?.contains(topic) != true else { continue }
                homes[claim, default: []].append(topic)
            }
        }
        return homes
    }

    /// 几条旧说法，照给的先后；挡着的、不算数了的没有
    func past(_ claims: [String], _ zone: TimeZone) throws -> [PastClaim] {
        try past(claims, readerGate(), zone)
    }

    private func past(_ ids: [String], _ gate: ReaderGate, _ zone: TimeZone) throws -> [PastClaim] {
        let homes = try homes(of: ids)
        var found: [String: PastClaim] = [:]
        for chunk in Self.chunks(ids.filter { homes[$0] != nil && (!gate.claims.contains($0) || gate.open.contains($0)) }) {
            for row in try rows(.claims, "WHERE id IN (\(Self.marks(chunk.count)))", chunk.map(SQLite.Value.text)) {
                guard let id = row["id"] else { continue }
                found[id] = PastClaim(id: id, text: row["text"] ?? "", holds: row["holds"], since: row["since"], until: row["until"], dated: row["dated"],
                                      unsure: row["state"] == "unsure", own: !row.edited(["text", "mark"]).isEmpty,
                                      pages: (homes[id] ?? []).filter { !gate.hidden.contains($0) })
            }
            for row in try database.rows(Self.voices(chunk.count), chunk.map(SQLite.Value.text)) {
                guard let id = row[0].text, var claim = found[id] else { continue }
                if claim.saved == nil {
                    claim.saved = LocalTime.day(Self.date(row[2]), zone)
                    if gate.claims.contains(id) { (claim.text, claim.holds) = (row[3].text ?? "", nil) }
                }
                if let who = row[1].text, !who.isEmpty, claim.who.count < 3, !claim.who.contains(who) { claim.who.append(who) }
                found[id] = claim
            }
        }
        return ids.compactMap { found[$0] }
    }

    /// 几页旧的，照给的先后。best 是和新来那一份最像的几条说法，最像的在前：一页至多 most 条、加起来 room 个字，装不下时先留它们，再留新存的
    func past(pages: [String], best: [String], most: Int = 60, room: Int = 12_000, _ zone: TimeZone) throws -> [PastPage] {
        let gate = try readerGate(), pages = pages.filter { !gate.hidden.contains($0) }
        let nodes = Dictionary(try rows(.nodes, "WHERE kind = 'topic' AND gone_at IS NULL AND id IN (\(Self.marks(pages.count)))", pages.map(SQLite.Value.text))
            .compactMap { row in row["id"].map { ($0, row) } }, uniquingKeysWith: { a, _ in a })
        // 只有「不给其他 AI 看」的那条这么叫过它的，也不给
        let aliases = Dictionary(grouping: try rows(.aliases, """
            WHERE gone_at IS NULL AND topic IN (\(Self.marks(pages.count)))
              AND NOT EXISTS (SELECT 1 FROM kb_items k WHERE k.id = kb_aliases.item AND k.withheld = 1) ORDER BY rowid
            """, pages.map(SQLite.Value.text))) { $0["topic"] ?? "" }
        let rank = Dictionary(best.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        var used = 0, shelves: [[String: String]] = [], whole: [(page: PastPage, claims: [PastClaim])] = []
        for id in pages {
            guard let node = nodes[id] else { continue }
            let page = PastPage(id: id, name: node["name"] ?? "", aliases: (aliases[id] ?? []).compactMap { $0["name"] },
                                what: gate.topics.contains(id) ? nil : node["what"] ?? node["line"].flatMap { $0.isEmpty ? nil : $0 })
            guard used + page.head.count < room else { break }
            used += page.head.count
            let on = try database.rows(Self.onPage, [.text(id)]).compactMap { row in row[0].text.map { (claim: $0, section: row[1].text ?? "") } }
            whole.append((page, try past(on.map(\.claim), gate, zone)))
            shelves.append(Dictionary(on.map { ($0.claim, $0.section) }, uniquingKeysWith: { a, _ in a }))
        }
        // 先轮到最像的那几条，再一页一页往下装，新存的在前
        var kept: [Set<String>] = whole.map { _ in [] }
        func keep(_ index: Int, _ claim: PastClaim) {
            guard kept[index].count < most, !kept[index].contains(claim.id), used + claim.line.count < room else { return }
            used += claim.line.count
            kept[index].insert(claim.id)
        }
        let alike = whole.indices.flatMap { index in whole[index].claims.compactMap { claim in rank[claim.id].map { (rank: $0, index: index, claim: claim) } } }
        for one in alike.sorted(by: { ($0.rank, $0.index) < ($1.rank, $1.index) }) { keep(one.index, one.claim) }
        for index in whole.indices { for claim in whole[index].claims.sorted(by: { ($0.saved ?? "", $0.id) > ($1.saved ?? "", $1.id) }) { keep(index, claim) } }
        return whole.indices.map { index in
            var page = whole[index].page
            page.claims = whole[index].claims.filter { kept[index].contains($0.id) }
            page.shelf = shelves[index].filter { kept[index].contains($0.key) }
            page.left = whole[index].claims.count - page.claims.count
            return page
        }
    }
}
