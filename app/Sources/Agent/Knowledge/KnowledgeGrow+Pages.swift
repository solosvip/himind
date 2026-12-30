import Foundation

/// 一页挂在哪：主干、分支下面，也能挂在别的页下面（一个人、一样东西归在它那一类下）。没有上一层的，是还没上树。
extension KnowledgeTurn {
    /// 换个上一层，排在最后
    func hang(_ page: String, under above: String?) throws {
        guard try row(.nodes, page)?["parent"]?.text != above else { return }
        try update(.nodes, page, ["parent": above.map(SQLite.Value.text) ?? .null, "position": next(.nodes, "parent", above)])
    }

    /// from 要并进 into：挂在 from 下面的几页改挂过去。into 自己就在 from 下面的，先提到 from 原来那一层；from 上了树、into 没上的，也占它的位置
    func rehang(_ from: String, onto into: String) throws {
        let there = try row(.nodes, from)?["parent"]?.text
        if try row(.nodes, into)?["parent"] ?? .null == .null || isInside(into, of: from) { try hang(into, under: there == into ? nil : there) }
        for page in try children(of: from, .topic) where page.id != into { try hang(page.id, under: into) }
    }

    /// page 在不在 above 底下（隔几层也算）
    func isInside(_ page: String, of above: String) throws -> Bool {
        var next = try row(.nodes, page)?["parent"]?.text, far = 0
        while let id = next, far < 50 {
            if id == above { return true }
            (next, far) = (try row(.nodes, id)?["parent"]?.text, far + 1)
        }
        return false
    }

    // MARK: - 同一样东西的两页

    /// 并进来的那一页原来叫什么，也记成一个叫法：照旧名字搜得到
    func call(_ page: String, _ name: String) throws {
        let key = PageNames.key(name)
        guard try !key.isEmpty && key != PageNames.key(self.name(of: page)),
              try database.rows("SELECT 1 FROM kb_aliases WHERE topic = ? AND key = ?", [.text(page), .text(key)]).isEmpty else { return }
        try insert(.aliases, ["id": .text(KnowledgeID.new(.alias)), "topic": .text(page), "name": .text(name), "key": .text(key), "item": .null,
                              "said": .integer(1)])
    }

    /// mine 里的一样：用户说过和哪几页不是同一样（几个号，空格隔开）
    static let apart = "apart"

    func areApart(_ a: String, _ b: String) throws -> Bool {
        func said(_ one: String, _ other: String) throws -> Bool {
            try Self.apart(row(.nodes, one)).contains { try home(of: $0)?.id == other }
        }
        return try said(a, b) || said(b, a)
    }

    static func apart(_ row: Row?) -> [String] { KnowledgeTable.mine(row?["mine"]?.text)[apart]?.split(separator: " ").map(String.init) ?? [] }

    // MARK: - 上树

    /// 没上树、够得上的几页都上树；上去了一页，等着它的也跟上来。只有一两条的先不上：名字、说法照样搜得到，树上不多一片叶子
    func climb() throws {
        var rose = true
        while rose {
            rose = false
            let heaps = try KnowledgeLoose(database).heaps(), names = try limbs(for: heaps)
            for heap in heaps {
                let above: String? = switch heap.aim {
                case .tree(let id)?: id
                case .words(let words)?: names[PageNames.key(words)]
                case .page?, nil: nil
                }
                guard let above, above != heap.top, try !isInside(above, of: heap.top) else { continue }
                // 用户放过的，AI 不挪
                guard try hand == .user || KnowledgeTable.mine(row(.nodes, heap.top)?["mine"]?.text)[Self.place] == nil else { continue }
                try hang(heap.top, under: above)
                if hand == .user { try did(heap.top, .move, "移动到「\(place(of: heap.top).joined(separator: " › "))」") }
                rose = true
            }
        }
    }

    /// 想放的地方只有几个字的，树上哪一处叫这个名字；重名的取上面那一层的。
    /// 名字对不上的，看以前想放在那儿的几页去了哪：主干改过名、用户把整摞放到了别处，以后的也跟过去
    private func limbs(for heaps: [KnowledgeLoose.Heap]) throws -> [String: String] {
        let wanted = Set(heaps.compactMap { heap in if case .words(let words)? = heap.aim { PageNames.key(words) } else { nil } })
        guard !wanted.isEmpty else { return [:] }
        // 几万个名字一个个换写法太慢：长短都不一样的不用比
        let lengths = Set(wanted.map(\.count))
        var found: [String: String] = [:]
        for row in try database.rows(Self.named) + database.rows(Self.followed) {
            guard let name = row[1].text, lengths.contains(name.count(where: { !$0.isWhitespace })) else { continue }
            let key = PageNames.key(name)
            if wanted.contains(key), found[key] == nil { found[key] = row[0].text }
        }
        return found
    }

    static let named = """
        SELECT id, COALESCE(json_extract(mine, '$.name'), name) FROM kb_nodes
        WHERE gone_at IS NULL AND (kind IN ('trunk', 'branch', 'twig') OR (kind = 'topic' AND parent IS NOT NULL))
        ORDER BY CASE kind WHEN 'trunk' THEN 0 WHEN 'branch' THEN 1 WHEN 'twig' THEN 2 ELSE 3 END, position, id
        """

    /// 自己上了树的，和用户整摞放过去的（leads）；他单独挪走的一页不算
    static let followed = """
        SELECT n.parent, n.wants FROM kb_nodes n JOIN kb_nodes u ON u.id = n.parent AND u.gone_at IS NULL
        WHERE n.wants IS NOT NULL AND n.kind = 'topic' AND n.gone_at IS NULL
          AND (json_extract(n.mine, '$.leads') IS NOT NULL OR (json_extract(n.mine, '$.place') IS NULL AND u.kind != 'topic'))
        ORDER BY json_extract(n.mine, '$.leads') IS NULL, n.created_at DESC, n.id
        """

    /// mine 里的一样：和它想放在一处的几页都放在这儿了，以后的也跟过来
    static let leads = "leads"
}
