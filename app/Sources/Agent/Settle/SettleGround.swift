import Foundation

/// 「放哪」要看的一份树：从库里一次取出来，后面挑哪几处、怎么拼，都不再碰库。名字、话都是给用户看的那份（用户改过的用用户的）。
struct SettleGround: Sendable {
    /// 主干、分支、下级分支
    struct Limb: Sendable {
        var id: String
        var name: String
        var takes = ""
        var excludes = ""
        var below: [Limb] = []
    }

    struct Facet: Sendable, Equatable {
        var id: String
        var name: String
    }

    struct Topic: Sendable {
        var id: String
        var name: String
        /// 挂在哪一处下面
        var under: String
        var facets: [Facet] = []

        /// 拿来找像不像的字
        var words: String { ([name] + facets.map(\.name)).joined(separator: " ") }
    }

    struct Claim: Sendable, Equatable {
        var id: String
        var text: String
        var kind: Knowledge.Kind
        var facet: String
        var mark: Knowledge.Mark
        /// 标记、字是用户自己定的：不再拿去查证
        var owned = false
    }

    /// 待归类的一格
    struct Cell: Sendable {
        /// 格子里的一句，和它是哪个条目的
        struct Waiting: Sendable {
            var said: Knowledge.Pending.Said
            var entry: String
        }

        var id: String
        var name: String
        /// 等着哪根想添的主干
        var trunk: String?
        var said: [Waiting] = []
    }

    var trunks: [Limb] = []
    /// 照树上的先后
    var topics: [Topic] = []
    var claims: [Claim] = []
    var cells: [Cell] = []
}

extension Knowledge.Origin {
    /// 说明书里的叫法
    func said(by who: String?) -> String {
        switch self {
        case .lived: "亲历"
        case .author: "作者说"
        case .relayed: who.map { "转述：" + $0 } ?? "转述"
        }
    }
}

extension KnowledgeStore {
    /// 「放哪」要看的那份树，一次取齐
    func ground() throws -> SettleGround {
        var facets: [String: [SettleGround.Facet]] = [:], inside: [String: [SettleGround.Claim]] = [:], ground = SettleGround()
        try database.each("""
            SELECT id, parent, name, mine FROM kb_nodes f WHERE kind = 'facet' AND gone_at IS NULL AND NOT \(Self.isSection) ORDER BY position, id
            """) { row in
            guard let id = row[0].text, let topic = row[1].text else { return }
            facets[topic, default: []].append(.init(id: id, name: KnowledgeTable.mine(row[3].text)["name"] ?? row[2].text ?? ""))
        }
        // 放在好几页上的只列头一处：又有一条这么说，认的是这一句，不分哪一页
        try database.each("""
            SELECT c.id, c.text, c.kind, p.facet, c.mark, c.mine FROM kb_claims c JOIN kb_places p ON p.id = \(Self.firstPlace)
            WHERE c.gone_at IS NULL ORDER BY p.position, c.id
            """) { row in
            let mine = KnowledgeTable.mine(row[5].text)
            guard let id = row[0].text, let facet = row[3].text, let kind = (mine["kind"] ?? row[2].text).flatMap(Knowledge.Kind.init(rawValue:)),
                  let mark = (mine["mark"] ?? row[4].text).flatMap(Knowledge.Mark.init(rawValue:)) else { return }
            inside[facet, default: []].append(.init(id: id, text: mine["text"] ?? row[1].text ?? "", kind: kind, facet: facet, mark: mark,
                                                    owned: mine["mark"] != nil || mine["text"] != nil))
        }
        func limb(_ spot: KnowledgeShape.Spot) throws -> SettleGround.Limb {
            .init(id: spot.id, name: spot.name, takes: spot.takes ?? "", excludes: spot.excludes ?? "",
                  below: try shape.children(of: spot.id).filter { $0.kind != .topic }.map(limb))
        }
        let trunks = try shape.children(of: nil)
        ground.trunks = try trunks.map(limb)
        ground.topics = try trunks.flatMap { try shape.topics(under: $0.id) }
            .map { .init(id: $0.id, name: $0.name, under: $0.parent ?? "", facets: facets[$0.id] ?? []) }
        ground.claims = ground.topics.flatMap(\.facets).flatMap { inside[$0.id] ?? [] }
        ground.cells = try cells()
        return ground
    }

    private func cells() throws -> [SettleGround.Cell] {
        var said: [String: [SettleGround.Cell.Waiting]] = [:]
        try database.each("""
            SELECT s.waiting, s.entry, s.id, s.text, s.kind, s.origin, s.who, s.quotes FROM kb_sayings s JOIN kb_entries e ON e.id = s.entry
            WHERE s.waiting IS NOT NULL ORDER BY e.made_at, e.id, s.position, s.id
            """) { row in
            guard let cell = row[0].text, let entry = row[1].text, let one = Knowledge.Pending.Said(Array(row[2...])) else { return }
            said[cell, default: []].append(.init(said: one, entry: entry))
        }
        return try database.rows("""
            SELECT w.id, w.name, t.name FROM kb_waiting w LEFT JOIN kb_waiting t ON t.id = w.trunk AND t.done_at IS NULL
            WHERE w.kind = 'claims' AND w.done_at IS NULL ORDER BY w.added_at, w.id
            """).compactMap { row in
            row[0].text.map { .init(id: $0, name: row[1].text ?? "", trunk: row[2].text, said: said[$0] ?? []) }
        }
    }
}

extension Knowledge.Pending.Said {
    /// 库里的一行：id, text, kind, origin, who, quotes
    init?(_ row: [SQLite.Value]) {
        guard let id = row[0].text, let text = row[1].text, let kind = row[2].text.flatMap(Knowledge.Kind.init(rawValue:)) else { return nil }
        self.init(id: id, text: text, kind: kind, from: row[3].text.flatMap(Knowledge.Origin.init(rawValue:)), who: row[4].text,
                  quotes: (KnowledgeStore.read([KeptQuote].self, row[5]) ?? []).map(\.text))
    }
}
