import Foundation

/// 一页挂在哪：主干、分支下面，也能挂在别的页下面（一个人、一样东西归在它那一类下）。没有上一层的，是还没上树。
extension KnowledgeTurn {
    /// 一页上有几条还算数的，才上树
    static let grown = 3

    /// 还没上树、想归在这一页下面的
    static let wanting = "SELECT id FROM kb_nodes WHERE wants = ? AND kind = 'topic' AND parent IS NULL AND gone_at IS NULL ORDER BY position, id"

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

    // MARK: - 上树

    /// 这几页，和想归在它们下面的几页，够得上的都上树。只有一两条的先不上：名字、说法照样搜得到，树上不多一片叶子
    func climb(_ pages: [String]) throws {
        var names: [String: String]?
        for page in pages {
            _ = try rise(page, &names)
            for found in try database.rows(Self.wanting, [.text(page)]) {
                if let below = found[0].text { _ = try rise(below, &names) }
            }
        }
    }

    /// 回在不在树上了。asked：有够得上的一页要归在它下面，它自己没几条也上；came 是从哪几页找过来的
    private func rise(_ asked: String, _ names: inout [String: String]?, needed: Bool = false, came: Set<String> = []) throws -> Bool {
        guard let page = try home(of: asked), !came.contains(page.id), came.count < 6 else { return false }
        guard page.kind == .topic else { return true }
        let came = came.union([page.id])
        if let above = page.row["parent"]?.text { return try rise(above, &names, needed: true, came: came) }
        guard let wants = page.row["wants"]?.text, try needed || count(on: page.id) >= Self.grown else { return false }
        let above: String?
        if try row(.nodes, wants) != nil { above = try home(of: wants)?.id } else {
            if names == nil { names = try limbs() }
            above = names?[PageNames.key(wants)]
        }
        guard let above, above != page.id, try rise(above, &names, needed: true, came: came) else { return false }
        try hang(page.id, under: above)
        return true
    }

    /// 这一页上还算数的几条
    private func count(on page: String) throws -> Int {
        Int(try database.rows("""
            SELECT COUNT(*) FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL JOIN kb_claims c ON c.id = p.claim
            WHERE f.parent = ? AND f.gone_at IS NULL AND \(KnowledgeStore.live)
            """, [.text(page)])[0][0].integer ?? 0)
    }

    /// 树上的主干、分支、下级分支，和已经上了树的主题，各叫什么；重名的取上面那一层的
    private func limbs() throws -> [String: String] {
        try database.rows("""
            SELECT id, COALESCE(json_extract(mine, '$.name'), name) FROM kb_nodes
            WHERE gone_at IS NULL AND (kind IN ('trunk', 'branch', 'twig') OR (kind = 'topic' AND parent IS NOT NULL))
            ORDER BY CASE kind WHEN 'trunk' THEN 0 WHEN 'branch' THEN 1 WHEN 'twig' THEN 2 ELSE 3 END, position, id
            """).reduce(into: [:]) { found, row in
            let key = PageNames.key(row[1].text ?? "")
            if found[key] == nil { found[key] = row[0].text }
        }
    }
}
