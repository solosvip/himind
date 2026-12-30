import Foundation

/// 树的样子，记在内存里：每一处在哪、底下几个主题、来自几条收藏。三万条时从库里现数一遍要零点几秒，一边沉淀一边开着窗口会卡，
/// 所以数过一遍就记着，每一回动了哪几处只重取哪几处（forget）。
final class KnowledgeShape {
    /// 主干、分支、下级分支、主题各一处（方面不在这里）
    struct Spot {
        let id: String
        let kind: Knowledge.Level
        let parent: String?
        let position: Int64
        let name: String
        let takes: String?
        let excludes: String?
        let updatedAt: Date
        /// 主题：写好了没有、来自哪几条收藏（kb_items 的编号）
        var written = false
        var items: [Int64] = []
    }

    private let database: SQLite
    private var spots: [String: Spot] = [:]
    private var loaded = false
    /// 动过的几处，下回看之前重取
    private var stale: Set<String> = []
    /// 上一层 → 下面几处，照先后；有一处变了就重排
    private var below: [String?: [String]]?
    /// 拆过的收藏各是什么时候存的
    private var saved: [Int64: Date] = [:]

    init(_ database: SQLite) { self.database = database }

    /// 这几处动过（KnowledgeTurn.touched；不是树上的号不碍事）
    func forget(_ ids: [String]) { if loaded { stale.formUnion(ids) } }

    /// 全部重数：一回没做成、并了收藏的时候
    func reset() {
        spots = [:]
        saved = [:]
        below = nil
        stale = []
        loaded = false
    }

    // MARK: - 看

    subscript(id: String) -> Spot? { get throws { try fresh()[id] } }

    /// 直接挂在 parent 底下的几处，照先后；nil 是几根主干
    func children(of parent: String?) throws -> [Spot] {
        let all = try fresh()
        if below == nil {
            below = Dictionary(grouping: all.values, by: \.parent).mapValues { $0.sorted { ($0.position, $0.id) < ($1.position, $1.id) }.map(\.id) }
        }
        return below?[parent]?.compactMap { all[$0] } ?? []
    }

    /// 上面几层，从主干往下
    func path(to id: String) throws -> [Spot] {
        let all = try fresh()
        var path: [Spot] = [], next = all[id]?.parent
        while let id = next, let spot = all[id], path.count < 8 {
            path.insert(spot, at: 0)
            next = spot.parent
        }
        return path
    }

    /// 底下全部主题：一层层往下，照先后；挂在主题下面的主题跟在它后面。给的是主题，头一个就是它自己
    func topics(under id: String) throws -> [Spot] {
        guard let spot = try self[id] else { return [] }
        // 直接挂着的主题在前，再是下面几层的，和窗口里画的先后一样
        let children = try children(of: id).filter { $0.kind == .topic } + children(of: id).filter { $0.kind != .topic }
        return try (spot.kind == .topic ? [spot] : []) + children.flatMap { try topics(under: $0.id) }
    }

    /// 底下的主题，归在别的主题下面的不单列：一页一行时照它
    func heads(under id: String) throws -> [Spot] {
        let all = try fresh()
        return try topics(under: id).filter { $0.id == id || $0.parent.flatMap { all[$0] }?.kind != .topic }
    }

    /// 几根主干（没上树的主题也没有上一层，不算）
    func trunks() throws -> [Spot] { try children(of: nil).filter { $0.kind == .trunk } }

    func all(_ kind: Knowledge.Level) throws -> [Spot] { try fresh().values.filter { $0.kind == kind } }

    /// 拆过的收藏（kb_items 的编号）各是什么时候存的
    func savedDates() throws -> [Int64: Date] {
        _ = try fresh()
        let last = saved.keys.max() ?? 0
        for row in try database.rows("SELECT id, saved_at FROM kb_items WHERE id > ?", [.integer(last)]) {
            if let id = row[0].integer { saved[id] = KnowledgeStore.date(row[1]) }
        }
        return saved
    }

    // MARK: - 取

    private func fresh() throws -> [String: Spot] {
        if !loaded {
            spots = try nodes("")
            for (id, items) in try items("") { spots[id]?.items = items }
            for id in try written("") { spots[id]?.written = true }
            loaded = true
            stale = []
            below = nil
        } else if !stale.isEmpty {
            let ids = stale.filter { $0.hasPrefix("n") }
            stale = []
            for chunk in KnowledgeStore.chunks(Array(ids)) {
                let marks = "(" + KnowledgeStore.marks(chunk.count) + ")"
                let found = try nodes("AND id IN \(marks)", chunk), items = try items("WHERE f.parent IN \(marks)", chunk),
                    done = try written("AND topic IN \(marks)", chunk)
                for id in chunk {
                    var spot = found[id]
                    spot?.items = items[id] ?? []
                    spot?.written = done.contains(id)
                    if spot?.parent != spots[id]?.parent || spot?.position != spots[id]?.position || (spot == nil) != (spots[id] == nil) { below = nil }
                    spots[id] = spot
                }
            }
        }
        return spots
    }

    private func nodes(_ filter: String, _ ids: [String] = []) throws -> [String: Spot] {
        var found: [String: Spot] = [:]
        try database.each("""
            SELECT id, kind, parent, position, name, takes, excludes, updated_at, mine FROM kb_nodes WHERE gone_at IS NULL AND kind != 'facet' \(filter)
            """, ids.map(SQLite.Value.text)) { row in
            guard let id = row[0].text, let kind = row[1].text.flatMap(Knowledge.Level.init(rawValue:)) else { return }
            let mine = KnowledgeTable.mine(row[8].text)
            found[id] = Spot(id: id, kind: kind, parent: row[2].text, position: row[3].integer ?? 0, name: mine["name"] ?? row[4].text ?? "",
                             takes: mine["takes"] ?? row[5].text, excludes: mine["excludes"] ?? row[6].text, updatedAt: KnowledgeStore.date(row[7]))
        }
        return found
    }

    /// 每个主题来自哪几条收藏
    private func items(_ filter: String, _ ids: [String] = []) throws -> [String: [Int64]] {
        var found: [String: [Int64]] = [:]
        try database.each("""
            SELECT DISTINCT f.parent, o.item FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL
              JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL JOIN kb_sources o ON o.claim = c.id
              \(filter.isEmpty ? "WHERE" : filter + " AND") f.kind = 'facet' AND f.gone_at IS NULL
            """, ids.map(SQLite.Value.text)) { row in
            if let topic = row[0].text, let item = row[1].integer { found[topic, default: []].append(item) }
        }
        return found
    }

    private func written(_ filter: String, _ ids: [String] = []) throws -> Set<String> {
        var found: Set<String> = []
        try database.each("SELECT DISTINCT topic FROM kb_paragraphs WHERE gone_at IS NULL \(filter)", ids.map(SQLite.Value.text)) { row in
            if let topic = row[0].text { found.insert(topic) }
        }
        // 没有正文、一行一件事摆着的，也是写好了的
        try database.each("""
            SELECT DISTINCT f.parent FROM kb_nodes f JOIN kb_places p ON p.facet = f.id AND p.gone_at IS NULL AND p.unused = ''
              JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL
            WHERE f.kind = 'facet' AND f.gone_at IS NULL \(filter.replacingOccurrences(of: "topic", with: "f.parent"))
            """, ids.map(SQLite.Value.text)) { row in
            if let topic = row[0].text { found.insert(topic) }
        }
        return found
    }
}

/// 一批收藏里各不相同的有几条：几万条时一个个放进集合太慢，一条占一位
struct ItemBits {
    private var words: [UInt64] = []

    mutating func insert(_ items: [Int64]) {
        for item in items {
            let word = Int(item >> 6)
            if word >= words.count { words.append(contentsOf: repeatElement(0, count: word + 1 - words.count)) }
            words[word] |= 1 << UInt64(item & 63)
        }
    }

    mutating func formUnion(_ other: ItemBits) {
        if other.words.count > words.count { words.append(contentsOf: repeatElement(0, count: other.words.count - words.count)) }
        for index in other.words.indices { words[index] |= other.words[index] }
    }

    var count: Int { words.reduce(0) { $0 + $1.nonzeroBitCount } }

    func contains(_ item: Int64) -> Bool { item >> 6 < words.count && words[Int(item >> 6)] & (1 << UInt64(item & 63)) != 0 }

    func forEach(_ body: (Int64) -> Void) {
        for (index, word) in words.enumerated() {
            var rest = word
            while rest != 0 {
                body(Int64(index << 6 + rest.trailingZeroBitCount))
                rest &= rest - 1
            }
        }
    }
}
