import Foundation

// 读：整棵树（左栏和全景都照它）、一个分支的页、一段一段的主题。数都照 KnowledgeShape 记着的算，不现查库。
extension KnowledgeStore {
    func tree(_ timeZone: TimeZone, now: Date) throws -> Knowledge.Tree {
        // 还没上树的主题不算
        let topics = try shape.trunks().flatMap { try shape.topics(under: $0.id) }, saved = try shape.savedDates()
        let river = KnowledgeRiver(saved, timeZone), listed = topics.count < Knowledge.Tree.listLimit
        var flows: [Knowledge.River.Flow] = [], grown = ItemBits(), facets: [String: Int] = [:]
        if listed {
            let count = "SELECT parent, COUNT(*) FROM kb_nodes f WHERE kind = 'facet' AND gone_at IS NULL AND NOT \(Self.isSection) GROUP BY parent"
            for row in try database.rows(count) {
                if let topic = row[0].text { facets[topic] = Int(row[1].integer ?? 0) }
            }
        }
        func node(_ spot: KnowledgeShape.Spot) throws -> (node: Knowledge.Node, items: ItemBits) {
            let below = try shape.children(of: spot.id), here = try hanging(below)
            var items = ItemBits(), direct = ItemBits(), children: [Knowledge.Node] = [], latest = here.map(\.updatedAt).max(), count = here.count
            for topic in here { direct.insert(topic.items) }
            items.formUnion(direct)
            for child in below where child.kind != .topic {
                let inside = try node(child)
                items.formUnion(inside.items)
                children.append(inside.node)
                count += inside.node.topics
                latest = [latest, inside.node.updatedAt].compactMap { $0 }.max()
            }
            // 河流到分支为止；直接挂在主干上的主题算流到主干
            if spot.kind == .branch || spot.kind == .trunk {
                for (heap, many) in river.heaps(of: spot.kind == .trunk ? direct : items) { flows.append(.init(node: spot.id, heap: heap, items: many)) }
            }
            let list = listed ? here.map { topic -> Knowledge.Leaf in
                var from = ItemBits()
                from.insert(topic.items)
                return .init(id: topic.id, name: topic.name, items: topic.items.count, facets: facets[topic.id] ?? 0, written: topic.written,
                    updatedAt: topic.updatedAt,
                             heaps: river.heaps(of: from).map { [$0, $1] })
            } : nil
            return (.init(id: spot.id, kind: spot.kind, name: spot.name, takes: spot.takes.flatMap { $0.isEmpty ? nil : $0 },
                excludes: spot.excludes.flatMap { $0.isEmpty ? nil : $0 },
                          topics: count, items: items.count, updatedAt: latest, children: spot.kind == .twig ? nil : children, list: list), items)
        }
        let trunks = try shape.trunks().map { trunk in
            let whole = try node(trunk)
            grown.formUnion(whole.items)
            return whole.node
        }
        let recent = topics.sorted(by: Self.newest).prefix(5)
        let updates = try database.rows("SELECT COUNT(*) FROM kb_turns WHERE kind = 'tree' AND undone_at IS NULL AND at >= ?",
                                        [.text(CoreDatabase.timestamp(now.addingTimeInterval(-7 * 86400)))])[0][0].integer ?? 0
        return .init(totals: .init(items: saved.count, entries: try entryCount(), topics: topics.count, written: topics.count(where: \.written),
                                   recent: Int(updates)),
                     waiting: try waitingCount(),
                     recent: recent.map { .init(id: $0.id, name: $0.name, items: $0.items.count, written: $0.written, updatedAt: $0.updatedAt) },
                     trunks: trunks,
                     river: topics.isEmpty ? try KnowledgeRiver.whole(database, split: saved, timeZone)
                         : .init(grain: river.grain, heaps: river.counted(loose: grown), flows: flows))
    }

    /// 最近更新的在前，一样新的照号
    private static func newest(_ a: KnowledgeShape.Spot, _ b: KnowledgeShape.Spot) -> Bool { (b.updatedAt, a.id) < (a.updatedAt, b.id) }

    /// 直接挂着的主题，连挂在它们下面的
    private func hanging(_ below: [KnowledgeShape.Spot]) throws -> [KnowledgeShape.Spot] {
        try below.filter { $0.kind == .topic }.flatMap { try shape.topics(under: $0.id) }
    }

    /// 主干、分支、下级分支里的一处和它的数，不带下一层
    private func node(_ spot: KnowledgeShape.Spot) throws -> (node: Knowledge.Node, topics: [KnowledgeShape.Spot]) {
        let topics = try shape.topics(under: spot.id)
        return (Self.node(spot, topics), topics)
    }

    private static func node(_ spot: KnowledgeShape.Spot, _ topics: [KnowledgeShape.Spot]) -> Knowledge.Node {
        var items = ItemBits()
        for topic in topics { items.insert(topic.items) }
        return .init(id: spot.id, kind: spot.kind, name: spot.name, takes: spot.takes.flatMap { $0.isEmpty ? nil : $0 },
            excludes: spot.excludes.flatMap { $0.isEmpty ? nil : $0 },
                     topics: topics.count, items: items.count, updatedAt: topics.map(\.updatedAt).max())
    }

    /// 一个分支的页：下一层一处一组，各给前几个主题；直接挂着的主题自成一组。归在别的主题下面的，写在那一行里
    func branch(_ asked: String, rows: Int) throws -> Knowledge.Branch {
        let spot = try standing(asked), below = try shape.children(of: spot.id), here = below.filter { $0.kind == .topic }
        func group(_ node: Knowledge.Node, _ heads: [KnowledgeShape.Spot]) throws -> Knowledge.Branch.Group {
            .init(node: node, topics: heads.count, rows: try topicRows(Array(heads.sorted(by: Self.newest).prefix(rows))))
        }
        var groups = try here.isEmpty ? [] : [group(Self.node(spot, hanging(below)), here)]
        for child in below where child.kind != .topic { groups.append(try group(node(child).node, shape.heads(under: child.id))) }
        return .init(node: try node(spot).node, path: try shape.path(to: spot.id).map { .init(id: $0.id, name: $0.name) }, groups: groups)
    }

    /// 底下全部主题。heads：归在别的主题下面的不单列
    func topics(under asked: String, heads: Bool = false, offset: Int, limit: Int) throws -> Knowledge.Topics {
        let spot = try standing(asked), whole = try node(spot), listed = try heads ? shape.heads(under: spot.id) : whole.topics
        return .init(node: whole.node, path: try shape.path(to: spot.id).map { .init(id: $0.id, name: $0.name) }, total: listed.count, offset: offset,
                     rows: try topicRows(Array(listed.sorted(by: Self.newest).dropFirst(offset).prefix(limit))))
    }

    private func standing(_ asked: String) throws -> KnowledgeShape.Spot {
        guard let id = try home(asked), let spot = try shape[id], spot.kind != .topic else { throw Rejection(status: 404, message: "找不到这个分支，可能已被删除") }
        return spot
    }
}

/// 收藏流到树上的那条河：照存下的日子分成几组，最多八组；放不下就换大一号的。树上还空着时排的是整个收藏（whole）
struct KnowledgeRiver {
    static let most = 8

    let grain: Knowledge.River.Grain
    private let starts: [String]
    /// 收藏（kb_items 的编号）在第几组
    private let heap: [Int64: Int]
    private let totals: [Int]

    init(_ saved: [Int64: Date], _ timeZone: TimeZone) {
        guard let first = saved.values.min(), let last = saved.values.max() else {
            (grain, starts, heap, totals) = (.week, [], [:], [])
            return
        }
        let (grain, days) = Self.groups(from: first, to: last, timeZone)
        var heap: [Int64: Int] = [:], totals = [Int](repeating: 0, count: days.count)
        for (item, date) in saved {
            let index = Self.group(of: date, days)
            heap[item] = index
            totals[index] += 1
        }
        (self.grain, starts, self.heap, self.totals) = (grain, days.map { LocalTime.day($0, timeZone) }, heap, totals)
    }

    /// 还一个主题都没有时：土里排的是整个收藏，拆过的算上了土，没拆过的空着。每一组几条从 item_slots 里加，收了一百万条也不一条条读
    static func whole(_ database: SQLite, split: [Int64: Date], _ timeZone: TimeZone) throws -> Knowledge.River {
        func end(_ sql: String) throws -> Date? { try database.rows(sql).first?[0].text.flatMap(CoreDatabase.date(from:)) }
        guard let first = try end(firstSaved), let last = try end(lastSaved) else { return .init(grain: .week, heaps: [], flows: []) }
        let (grain, days) = groups(from: first, to: last, timeZone)
        let edges = (days + [last.addingTimeInterval(1)]).map { Int64(($0.timeIntervalSince1970 * 1000).rounded()) }
        let counts = try ItemSlots(database).counts(source: nil, edges: edges)
        var done = [Int](repeating: 0, count: days.count)
        for date in split.values { done[group(of: date, days)] += 1 }
        return .init(grain: grain, heaps: days.enumerated().map { index, day in
            .init(start: LocalTime.day(day, timeZone), items: counts[index], loose: max(0, counts[index] - done[index]))
        }, flows: [])
    }

    static let firstSaved = "SELECT saved_at FROM items WHERE trashed_at IS NULL ORDER BY saved_at LIMIT 1"
    static let lastSaved = "SELECT saved_at FROM items WHERE trashed_at IS NULL ORDER BY saved_at DESC LIMIT 1"

    /// first 到 last 分成几组：一组多长、每一组从哪天起
    private static func groups(from first: Date, to last: Date, _ timeZone: TimeZone) -> (grain: Knowledge.River.Grain, days: [Date]) {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = timeZone
        var picked = Knowledge.River.Grain.year, days: [Date] = []
        for grain in Knowledge.River.Grain.allCases {
            days = starts(grain, from: first, to: last, calendar)
            picked = grain
            if days.count <= most { break }
        }
        // 八年还放不下：更早的都归进头一组
        if days.count > most { days.removeSubrange(1..<(days.count - most + 1)) }
        return (picked, days)
    }

    private static func group(of date: Date, _ days: [Date]) -> Int { max(0, (days.firstIndex { $0 > date } ?? days.count) - 1) }

    /// 从 first 那一组起，一组一组的头一天，到 last 那一组
    private static func starts(_ grain: Knowledge.River.Grain, from first: Date, to last: Date, _ calendar: Calendar) -> [Date] {
        let months = switch grain { case .week: 0; case .month: 1; case .quarter: 3; case .half: 6; case .year: 12 }
        var start: Date
        if grain == .week { start = calendar.dateInterval(of: .weekOfYear, for: first)?.start ?? first } else {
            let parts = calendar.dateComponents([.year, .month], from: first), month = ((parts.month ?? 1) - 1) / months * months + 1
            start = calendar.date(from: DateComponents(year: parts.year, month: month, day: 1)) ?? first
        }
        var found: [Date] = []
        // 数得出够不够八组就行，不用把几十年的星期都列出来
        while start <= last, found.count < 200 {
            found.append(start)
            start = (grain == .week ? calendar.date(byAdding: .day, value: 7, to: start) : calendar.date(byAdding: .month, value: months, to: start))
                ?? .distantFuture
        }
        return found
    }

    /// 这批收藏从哪几组来、各几条
    func heaps(of items: ItemBits) -> [(heap: Int, items: Int)] {
        var counts = [Int](repeating: 0, count: starts.count)
        items.forEach { if let index = heap[$0] { counts[index] += 1 } }
        return counts.enumerated().filter { $0.element > 0 }.map { ($0.offset, $0.element) }
    }

    func counted(loose grown: ItemBits) -> [Knowledge.River.Heap] {
        var up = [Int](repeating: 0, count: starts.count)
        grown.forEach { if let index = heap[$0] { up[index] += 1 } }
        return starts.enumerated().map { .init(start: $1, items: totals[$0], loose: totals[$0] - up[$0]) }
    }
}
