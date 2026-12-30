import Foundation

// 开场名单（知识库第 36 张）：其他 AI 一接上，说明后面就带着「库里有什么」，一行一大块，只写名字。
// 不带名单时，它以为自己本来就会的事不会来查。名单由程序从表里排，不问 AI；跟着每一次对话走，变了也要对方新开对话才换。
enum ReaderRoster {
    /// 一个主题：叫什么、挂在哪一大块、几条说法
    struct Page: Equatable, Sendable {
        var name: String
        /// 大块是哪一个（号，没有号的写名字）、叫什么
        var block: String
        var blockName: String
        var count: Int
    }

    static let head = "用户的库里有下面这些，一行一块。问到其中任何一样，先用 read 写它的名字打开那一页再答，不凭自己知道的答："

    /// Claude Code 一份说明最多收这么多个字符（按 UTF-16 数），多的截掉；留一点余量
    static let most = 4096 - 60

    /// 条数多的先列，装到 room 个字符为止；没列的只写还有几个。一个都没有、连一个都装不下的是 nil
    static func text(_ pages: [Page], room: Int) -> String? {
        let pages = pages.filter { $0.count > 0 }.sorted { ($0.count, $1.name) > ($1.count, $0.name) }
        func left(_ count: Int) -> String { "（还有 \(count) 个没列，用 search 找）" }
        var used = head.utf16.count + 1 + left(pages.count).utf16.count, blocks: [String: (total: Int, names: [String])] = [:], order: [String] = [], listed = 0
        for page in pages {
            let fresh = blocks[page.block] == nil, size = page.name.utf16.count + 1 + (fresh ? page.blockName.utf16.count + 4 : 0)
            guard used + size <= room else { break }
            used += size
            listed += 1
            if fresh { order.append(page.block) }
            blocks[page.block, default: (0, [])].total += page.count
            blocks[page.block]?.names.append(page.name)
        }
        guard listed > 0 else { return nil }
        let names = Dictionary(pages.map { ($0.block, $0.blockName) }, uniquingKeysWith: { a, _ in a })
        // 一样多的照头一个主题的先后
        let sorted = order.enumerated().sorted { (blocks[$0.element]!.total, $1.offset) > (blocks[$1.element]!.total, $0.offset) }.map(\.element)
        let lines = sorted.map { "- \(names[$0] ?? "")：\(blocks[$0]!.names.joined(separator: "、"))" }
        return ([head] + lines + (listed < pages.count ? [left(pages.count - listed)] : [])).joined(separator: "\n")
    }
}

extension KnowledgeStore {
    /// 几条还算数的说法：一个主题底下各节加起来
    private static let rosterCounts = """
        SELECT f.parent, COUNT(DISTINCT c.id) FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL
          JOIN kb_claims c ON c.id = p.claim AND \(live)
        WHERE f.kind = 'facet' AND f.gone_at IS NULL GROUP BY f.parent
        """

    /// 每个主题一行。大块是它在树上最近的那根枝（下级分支、分支、主干）；归在别的主题下面的，跟着上面那个走；还没上树的，照 AI 说的大类。
    /// 只有「不给其他 AI 看」的收藏撑着的不在里面
    func roster() throws -> [ReaderRoster.Page] {
        let hidden = try readerGate().hidden, counts = try database.rows(Self.rosterCounts).reduce(into: [String: Int]()) { found, row in
            if let id = row[0].text { found[id] = Int(row[1].integer ?? 0) }
        }
        struct Spot { var name: String, kind: String, above: String? }
        let spots = try rows(.nodes, "WHERE kind != 'facet' AND gone_at IS NULL", []).reduce(into: [String: Spot]()) { found, row in
            guard let id = row["id"] else { return }
            found[id] = Spot(name: Self.flat(row["name"] ?? ""), kind: row["kind"] ?? "", above: row["parent"] ?? row["wants"])
        }
        let topic = Knowledge.Level.topic.rawValue
        // AI 说的大类和树上哪根枝同名的，就是那根枝
        let limbs = Dictionary(spots.filter { $0.value.kind != topic }.map { (PageNames.key($0.value.name), $0.key) }, uniquingKeysWith: min)
        return spots.filter { $0.value.kind == topic && !hidden.contains($0.key) }.map { id, spot in
            var at = spot.above ?? "", far = 0
            while let there = spots[at], there.kind == topic, far < 50 { (at, far) = (there.above ?? "", far + 1) }
            if spots[at] == nil { at = limbs[PageNames.key(at)] ?? at }
            let block = spots[at].map(\.name) ?? (at.isEmpty || KnowledgeID.isValid(at, .node) ? "还没归类" : Self.flat(at))
            return ReaderRoster.Page(name: spot.name, block: spots[at] == nil ? block : at, blockName: block, count: counts[id] ?? 0)
        }
    }

    private static func flat(_ name: String) -> String { name.split(whereSeparator: \.isNewline).joined(separator: " ") }
}
