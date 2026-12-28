import Foundation

/// 退回一回：一栏一栏退。这一栏后来没人动过就退回去，动过的留着、报出来（kept）；退回本身也算一回，再退它就又回来了。
/// 这一回新添的东西，用户后来改过的整样留着；别的回里又往里放了东西的，只拿掉这一回自己放的那几样。
/// 最后查一遍树断没断（KnowledgeCheck），断了就整回不退。
extension KnowledgeStore {
    func undo(_ id: String, at: Date) throws -> (turn: KnowledgeTurn, kept: [String]) {
        guard let found = try database.rows("SELECT seq, undone_at, undoes, kind FROM kb_turns WHERE id = ?", [.text(id)]).first,
            let seq = found[0].integer else {
            throw Rejection(status: 404, message: "找不到这次更新")
        }
        guard found[1] == .null else { throw Rejection(status: 409, message: "这次更新已经撤回") }
        let writing = found[3].text == "write", own = try changes(of: seq), after = writing ? [] : try writings(after: seq, own)
        var kept: [String] = []
        let turn = try turn(.user, at: at, undoes: id) { turn in
            for one in after + [seq] {
                let was = try database.rows("SELECT at, hand FROM kb_turns WHERE seq = ?", [.integer(one)])[0]
                let undo = KnowledgeUndo(turn, one == seq ? own : try changes(of: one), since: was[0].text ?? "",
                                         by: was[1].text.flatMap(Knowledge.Hand.init(rawValue:)) ?? .user)
                for spot in try undo.run() where !kept.contains(spot) { kept.append(spot) }
                if writing { try undo.rest() }
                try database.execute("UPDATE kb_turns SET undone_at = ?, undone_by = ? WHERE seq = ?", [.text(turn.stamp), .text(turn.id), .integer(one)])
            }
            // 退的是一次「退回」：它退掉的那几回又算数了
            if let again = found[2].text {
                try database.execute("UPDATE kb_turns SET undone_at = NULL, undone_by = NULL WHERE id = ? OR undone_by = ?", [.text(again), .text(id)])
            }
            let broken = try KnowledgeCheck.problems(database)
            guard broken.isEmpty else {
                AgentLog.write("知识库：\(id) 这一回没退，退了树会断：\(broken.joined(separator: "；"))")
                throw Rejection(status: 409, message: "后面的更新改动了同样的内容，请先撤回后面的更新")
            }
        }
        return (turn, kept)
    }

    private func changes(of seq: Int64) throws -> [KnowledgeUndo.Change] {
        try KnowledgeUndo.Change.read(database.rows("SELECT tab, key, before, after FROM kb_changes WHERE turn = ? ORDER BY n", [.integer(seq)]))
    }
}

final class KnowledgeUndo {
    typealias Row = KnowledgeTable.Row
    typealias Spot = KnowledgeTurn.Spot
    typealias Level = Knowledge.Level

    struct Change {
        let spot: Spot
        /// 新添的是 nil
        let before: Row?
        /// 拿掉的是 nil
        let after: Row?

        /// 记着的几笔读出来。一回动几千行的，多半是一样的字（都是「移出知识库」），一样的只读一遍
        static func read(_ rows: [[SQLite.Value]]) throws -> [Change] {
            var known: [String: Row] = [:]
            func decoded(_ json: String?) throws -> Row? {
                guard let json else { return nil }
                if let row = known[json] { return row }
                let row = try KnowledgeTable.decode(json)
                known[json] = row
                return row
            }
            return try rows.map { row in
                guard let table = row[0].text.flatMap(KnowledgeTable.init(rawValue:)), let key = row[1].text else {
                    throw SQLite.Failure(description: "知识库的改动记录读不出来")
                }
                let spot = Spot(table: table, key: table.keys.count == 1 ? [key] : key.components(separatedBy: "/"))
                return Change(spot: spot, before: try decoded(row[2].text), after: try decoded(row[3].text))
            }
        }
    }

    private let turn: KnowledgeTurn
    private let database: SQLite
    private let changes: [Change]
    /// 要退的那一回是什么时候、谁做的
    private let since: String
    private let hand: Knowledge.Hand
    private var kept: [String] = []
    /// 这一回新添、现在还在的几行，照添的先后
    private var added: [Spot] = []
    /// 其中要留着的
    private var stays: Set<Spot> = []

    init(_ turn: KnowledgeTurn, _ changes: [Change], since: String, by hand: Knowledge.Hand) {
        self.turn = turn
        self.changes = changes
        self.since = since
        self.hand = hand
        database = turn.database
    }

    func run() throws -> [String] {
        added = try changes.filter { try $0.before == nil && turn.row($0.spot.table, key: $0.spot.key) != nil }.map(\.spot)
        try own()
        // 改了的退回去：先树上面几层，再里面的。条目里的几句放最后，照树上剩下什么定
        let late: Set<KnowledgeTable> = [.supports, .sayings]
        for change in try Self.sorted(changes.filter { !late.contains($0.spot.table) }, by: level) {
            if let before = change.before, let after = change.after { try revert(change.spot, before, after) }
        }
        for change in Self.sorted(changes, by: { change in Self.order(change.spot.table, change.before ?? [:]) }) {
            if let before = change.before, change.after == nil { try bringBack(change.spot, before) }
        }
        for change in changes where change.spot.table == .supports {
            // 用户改过的那一句还靠它撑着，不退
            guard let before = change.before, let after = change.after,
                  try turn.row(.supports, key: change.spot.key)?["claim"]?.text.map({ !stays.contains(Spot(table: .claims, key: [$0])) }) == true else {
                      continue
                  }
            try revert(change.spot, before, after)
        }
        try hold()
        for spot in Self.sorted(added.reversed(), by: { Self.depth($0.table) }) where !stays.contains(spot) && spot.table != .waiting { try takeAway(spot) }
        for change in changes where change.spot.table == .sayings {
            if let before = change.before, let after = change.after { try revert(saying: change.spot, before, after) }
        }
        for spot in added.reversed() where spot.table == .waiting { try takeAway(cell: spot) }
        try mend()
        return kept
    }

    private func keep(_ spot: Spot) { if !kept.contains(spot.key[0]) { kept.append(spot.key[0]) } }

    // MARK: - 先后

    /// 一样的照原来的先后
    private static func sorted<Element>(_ all: [Element], by rank: (Element) throws -> Int) rethrows -> [Element] {
        try all.enumerated().map { (try rank($0.element), $0.offset, $0.element) }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }

    /// 退回去：主干、分支……一层层往下，然后是说法、段
    private func level(_ change: Change) throws -> Int {
        guard change.spot.table == .nodes else { return change.spot.table == .claims ? 10 : 11 }
        return Self.level(try turn.row(.nodes, key: change.spot.key) ?? [:])
    }

    private static func level(_ row: Row) -> Int { row["kind"]?.text.flatMap(Level.init(rawValue:)).flatMap(Level.allCases.firstIndex) ?? 9 }

    /// 放回来：装东西的先放
    private static func order(_ table: KnowledgeTable, _ row: Row) -> Int {
        switch table {
        case .directions, .entries: 0
        case .waiting: row["kind"]?.text == "trunk" ? 1 : 2
        case .sayings: 3
        case .nodes: 4 + level(row)
        case .claims: 20
        case .paragraphs, .gaps: 21
        case .supports, .related, .dropped: 22
        }
    }

    /// 拿掉：挂在下面的先拿
    private static func depth(_ table: KnowledgeTable) -> Int {
        switch table {
        case .supports, .related, .dropped: 0
        case .paragraphs, .gaps: 1
        case .claims: 2
        case .nodes: 3
        case .waiting, .sayings: 4
        case .entries, .directions: 5
        }
    }

    // MARK: - 这一回新添的，哪些留着

    /// 用户后来改过、标过星的，连同装在它里面的都留；后来又重写过的段也留。用户已经拿掉了的不算：它本来就不在树上了
    private func own() throws {
        let first = Dictionary(changes.filter { $0.before == nil }.map { ($0.spot, $0.after?["*"]?.text) }, uniquingKeysWith: { a, _ in a })
        for spot in added {
            guard let row = try turn.row(spot.table, key: spot.key), Self.gone(spot.table, row) == false, spot.table.print(of: row) != first[spot] ?? nil else {
                continue
            }
            guard row["mine"] ?? .null != .null || row["starred"]?.integer == 1 || [.paragraphs, .gaps, .entries, .directions].contains(spot.table) else {
                continue
            }
            stays.insert(spot)
            keep(spot)
        }
        let whole = stays
        guard !whole.isEmpty else { return }
        for spot in added where !stays.contains(spot) {
            // 添的先后总是外面的在前，走一遍就够
            if let row = try turn.row(spot.table, key: spot.key), let inside = Self.container(spot.table, row), stays.contains(inside) { stays.insert(spot) }
        }
    }

    /// 已经不在页面上了
    private static func gone(_ table: KnowledgeTable, _ row: Row) -> Bool {
        [table == .gaps ? "filled_at" : "gone_at", "removed_at", "aside_at"].contains { row[$0] ?? .null != .null }
    }

    /// 它装在哪一行里：段装在它那一面里，不归哪一面的装在主题里
    private static func container(_ table: KnowledgeTable, _ row: Row) -> Spot? {
        if table == .paragraphs, let facet = row["facet"]?.text { return Spot(table: .nodes, key: [facet]) }
        // 分支留着，不等于里面这一回新开的主题也要留
        if table == .nodes, row["kind"]?.text != Level.facet.rawValue { return nil }
        guard let container = table.container, let key = row[container.column]?.text else { return nil }
        return Spot(table: container.table, key: [key])
    }

    /// 留着的一样，装着它的也得留；别的回往里放了东西的也留
    private func hold() throws {
        let mine = Set(added)
        var changed = true
        while changed {
            changed = false
            for spot in added.reversed() where !stays.contains(spot) {
                let inside = try references(to: spot, live: true)
                guard inside.contains(where: { !mine.contains($0) || stays.contains($0) }) else { continue }
                stays.insert(spot)
                if inside.contains(where: { !mine.contains($0) }) { keep(spot) }
                changed = true
            }
        }
    }

    /// 谁指着它。live：只算还在页面上的；不然连拿掉了的也算（「相关」不算：主题没了，它跟着没）
    private func references(to spot: Spot, live: Bool) throws -> [Spot] {
        let asked: [(table: KnowledgeTable, column: String, open: String?)] = switch spot.table {
        case .nodes:
            [(.nodes, "parent", "gone_at"), (.claims, "facet", "gone_at"), (.paragraphs, "topic", "gone_at"), (.paragraphs, "facet", "gone_at"),
                (.gaps, "topic", "filled_at")]
                + (live ? [] : [(.nodes, "gone_to", nil)])
        case .claims: [(.supports, "claim", nil)]
        case .directions: live ? [(.entries, "direction", "removed_at")] : []
        default: []
        }
        return try asked.flatMap { table, column, open in
            let filter = live ? open.map { " AND \($0) IS NULL" } ?? "" : ""
            return try database.rows("SELECT \(table.keys[0]) FROM \(table.rawValue) WHERE \(column) = ?\(filter)", [.text(spot.key[0])])
                .compactMap { $0[0].text.map { Spot(table: table, key: [$0]) } }
        }
    }

    // MARK: - 改了的退回去

    private func revert(_ spot: Spot, _ before: Row, _ after: Row) throws {
        guard let row = try turn.row(spot.table, key: spot.key) else { return }
        let now = KnowledgeTable.flat(row)
        var back = untouched(spot, now, before, after)
        // 原来的位置回不去了，位置留着、别的照退；还是不行，拿掉了的就还算拿掉
        for drop in [[], ["parent", "kind", "topic", "facet", "position", "mine." + KnowledgeTurn.place], ["gone_at", "gone_to"]] {
            if !drop.isEmpty { keep(spot) }
            for column in drop { back[column] = nil }
            guard let wanted = try housed(spot, now.merging(back) { $1 }) else { continue }
            try turn.update(spot.table, key: spot.key, KnowledgeTable.folded(wanted))
            return
        }
    }

    /// 这一回以后没人动过的几栏，原来是什么；动过的留着、报出来
    private func untouched(_ spot: Spot, _ now: Row, _ before: Row, _ after: Row) -> Row {
        before.filter { column, _ in
            if KnowledgeTable.print(now[column]) == after[column]?.text { return true }
            if !spot.table.quiet.contains(column) { keep(spot) }
            return false
        }
    }

    /// 条目里的一句：长没长在树上，看树上还有没有它
    private func revert(saying spot: Spot, _ before: Row, _ after: Row) throws {
        guard let row = try turn.row(.sayings, key: spot.key) else { return }
        var back = untouched(spot, row, before, after)
        let state = (back["state"] ?? row["state"])?.text, cell = back["waiting"] ?? row["waiting"] ?? .null
        let grown = try grown(spot.key[0])
        if (before["state"] != nil && back["state"] == nil) || (state == "settled") != grown {
            if state == "settled", back["state"] != nil { keep(spot) }
            for column in ["state", "waiting", "why"] { back[column] = nil }
        } else if state == "waiting", try cell.text.flatMap({ try turn.row(.waiting, $0) }) == nil {
            // 原来那一格已经不在了：放回去重新归
            (back["state"], back["waiting"]) = (.text("pending"), .null)
            keep(spot)
        }
        // AI 归的，用户撤回了：不放回去等着归，不然转眼又归到老地方。要归，用户自己放
        if hand == .ai, back["state"]?.text == "pending" { (back["state"], back["why"]) = (.text("skipped"), .text("已撤回")) }
        try turn.update(.sayings, key: spot.key, back)
    }

    /// 用户只撤回写好的正文：那几句先不再写，不然转眼又写回来一样的；以后这一面来了新的，再一起重写。
    /// 后来又写过一版、那一版里引着的，照旧算写进去了
    func rest() throws {
        for change in changes {
            guard let row = try turn.row(change.spot.table, key: change.spot.key), !Self.gone(change.spot.table, row) else { continue }
            switch change.spot.table {
            case .claims where row["unused"] ?? .null == .null:
                let there = try turn.isCited(change.spot.key[0], onPageOf: row["facet"]?.text)
                try turn.update(.claims, key: change.spot.key, ["unused": .text(there ? "" : "正文已撤回")])
            case .paragraphs where !kept.contains(change.spot.key[0]): try turn.update(.paragraphs, key: change.spot.key, ["stale": .integer(0)])
            default: break
            }
        }
    }

    private func grown(_ saying: String) throws -> Bool {
        try !database.rows("SELECT 1 FROM kb_supports u JOIN kb_claims c ON c.id = u.claim WHERE u.saying = ? AND c.gone_at IS NULL", [.text(saying)]).isEmpty
    }

    // MARK: - 回到树上，得有地方

    /// 在树上的一行，它指着的几处都得还在：并进别处的跟过去，主题的上一层拿掉了就往上找一层。没地方放是 nil
    private func housed(_ spot: Spot, _ row: Row) throws -> Row? {
        guard !Self.gone(spot.table, row) else { return row }
        var row = row
        switch spot.table {
        case .nodes:
            guard let parent = row["parent"]?.text else { return row }
            guard let above = try row["kind"]?.text == Level.topic.rawValue ? roof(parent) : home(of: parent) else { return nil }
            row["parent"] = .text(above)
            guard try fits(spot.key[0], row) else { return nil }
        case .claims:
            guard let facet = try row["facet"]?.text.flatMap(home(of:)) else { return nil }
            row["facet"] = .text(facet)
        case .paragraphs where row["facet"]?.text != nil:
            guard let facet = try row["facet"]?.text.flatMap(home(of:)), let topic = try turn.row(.nodes, facet)?["parent"] else { return nil }
            (row["facet"], row["topic"]) = (.text(facet), topic)
        case .paragraphs, .gaps:
            guard let topic = try row["topic"]?.text.flatMap(home(of:)) else { return nil }
            row["topic"] = .text(topic)
        default: break
        }
        return row
    }

    /// 层数对得上：在上一层里放得下，自己下面的也放得下
    private func fits(_ id: String, _ row: Row) throws -> Bool {
        guard let kind = row["kind"]?.text.flatMap(Level.init(rawValue:)), let parent = row["parent"]?.text,
              let above = try turn.row(.nodes, parent)?["kind"]?.text.flatMap(Level.init(rawValue:)), kind.sits(in: above) else { return false }
        let below = try database.rows("SELECT DISTINCT kind FROM kb_nodes WHERE parent = ? AND gone_at IS NULL", [.text(id)])
        return below.allSatisfy { $0[0].text.flatMap(Level.init(rawValue:))?.sits(in: kind) == true }
    }

    /// 原来那一处还在就是它，并进了别处的跟过去；拿掉了是 nil
    private func home(of id: String) throws -> String? { try turn.home(of: id)?.id }

    private func roof(_ id: String) throws -> String? {
        var id = id
        for _ in 0..<8 {
            if let home = try home(of: id) { return home }
            guard let above = try turn.row(.nodes, id)?["parent"]?.text else { return nil }
            id = above
        }
        return nil
    }

    // MARK: - 拿掉的放回来，新添的拿掉

    private func bringBack(_ spot: Spot, _ before: Row) throws {
        guard try turn.row(spot.table, key: spot.key) == nil else { return keep(spot) }
        var row = before
        // 「相关」的两头可能已经并成一个了，或者另有一行了
        if spot.table == .related {
            guard let a = try row["a"]?.text.flatMap(home(of:)), let b = try row["b"]?.text.flatMap(home(of:)), a != b,
                try turn.row(.related, min(a, b), max(a, b)) == nil else {
                return
            }
            (row["a"], row["b"]) = (.text(min(a, b)), .text(max(a, b)))
        } else {
            guard let housed = try housed(spot, row) else { return keep(spot) }
            row = housed
        }
        // 指着的一行已经真没了的，放不回来
        if spot.table == .supports, try turn.row(.claims, row["claim"]?.text ?? "") == nil || turn.row(.sayings, spot.key[0]) == nil { return keep(spot) }
        for column in spot.table.places where spot.table != .related {
            if let place = row[column]?.text, try turn.row(.nodes, place) == nil { return keep(spot) }
        }
        try turn.insert(spot.table, row)
    }

    private func takeAway(_ spot: Spot) throws {
        // 用户已经拿掉了的，就那样
        guard let row = try turn.row(spot.table, key: spot.key), !Self.gone(spot.table, row) else { return }
        if spot.table == .claims, let facet = row["facet"]?.text { try turn.stale(citing: spot.key[0], onPageOf: facet) }
        // 拿掉了的东西还指着它：行留着，记成拿掉
        guard try references(to: spot, live: false).isEmpty else {
            try turn.update(spot.table, key: spot.key, ["gone_at": .text(turn.stamp)])
            return
        }
        for one in try hung(on: spot) { try turn.delete(one.table, key: one.key) }
        try turn.delete(spot.table, key: spot.key)
    }

    /// 它没了就跟着没的几行：和别处的「相关」、从「相关资源」里移除的
    private func hung(on spot: Spot) throws -> [Spot] {
        let asked: [(table: KnowledgeTable, filter: String)] = switch spot.table {
        case .nodes: [(.related, "a = ?1 OR b = ?1"), (.dropped, "topic = ?1")]
        case .entries: [(.dropped, "entry = ?1")]
        default: []
        }
        return try asked.flatMap { table, filter in
            try database.rows("SELECT \(table.keys.joined(separator: ", ")) FROM \(table.rawValue) WHERE \(filter)", [.text(spot.key[0])])
                .map { Spot(table: table, key: $0.compactMap(\.text)) }
        }
    }

    /// 待归类里新开的一格：后来别的几句也放进来了就留着
    private func takeAway(cell spot: Spot) throws {
        guard let row = try turn.row(.waiting, key: spot.key) else { return }
        let id = SQLite.Value.text(spot.key[0])
        if try !database.rows("SELECT 1 FROM kb_sayings WHERE waiting = ? LIMIT 1", [id]).isEmpty { return keep(spot) }
        guard try database.rows("SELECT 1 FROM kb_waiting WHERE trunk = ? LIMIT 1", [id]).isEmpty, row["declined"]?.integer != 1 else { return }
        try turn.delete(.waiting, key: spot.key)
    }

    // MARK: - 收拾

    /// 退完以后对一遍：段落跟着它那一面走，没依据的说法收掉，待归类里空了的收掉、又有了东西的打开，条目重新归组
    private func mend() throws {
        for change in changes where change.spot.table == .nodes && change.before?["parent"] != nil {
            for row in try database.rows("""
                SELECT p.id, n.parent FROM kb_paragraphs p JOIN kb_nodes n ON n.id = p.facet WHERE p.facet = ? AND p.topic != n.parent
                """, [.text(change.spot.key[0])]) {
                if let id = row[0].text { try turn.update(.paragraphs, id, ["topic": row[1]]) }
            }
        }
        for row in try database.rows("""
            SELECT id, facet FROM kb_claims c WHERE gone_at IS NULL AND checked = '[]' AND NOT EXISTS (SELECT 1 FROM kb_supports WHERE claim = c.id)
            """) {
            guard let id = row[0].text, let facet = row[1].text else { continue }
            keep(Spot(table: .claims, key: [id]))
            try turn.stale(citing: id, onPageOf: facet)
            try turn.update(.claims, id, ["gone_at": .text(turn.stamp)])
            let topic = try turn.topic(ofFacet: facet)
            try turn.sweep(facet: facet)
            if let topic { try turn.sweep(topic: topic) }
        }
        for row in try database.rows("""
            SELECT u.saying FROM kb_supports u JOIN kb_claims c ON c.id = u.claim JOIN kb_sayings s ON s.id = u.saying
            WHERE c.gone_at IS NULL AND s.state != 'settled'
            """) {
            if let saying = row[0].text { try turn.update(.sayings, saying, ["state": .text("settled"), "waiting": .null, "why": .null]) }
        }
        try stale()
        // 有几处没退成：放回来的说法写着写进正文了，可引它的那一段后来又换过
        if !kept.isEmpty { for change in changes where change.spot.table == .claims { try turn.reconsider(ifUncited: change.spot.key[0]) } }
        try cells()
        for change in changes {
            if change.spot.table == .entries { try turn.regroup(change.spot.key[0]) }
            if change.spot.table == .directions { try turn.regroup(direction: change.spot.key[0]) }
        }
    }

    /// 回来了、挪回来了的说法：那一段后来重写过、没引它的，记成要重写；引着别处的说法的几段也是
    private func stale() throws {
        var pages: Set<String> = []
        // 只记了写没写进正文的不算：说法一个字没动
        for change in changes where change.spot.table == .claims && change.before.map({ Array($0.keys) }) != ["unused"] {
            guard let row = try turn.row(.claims, key: change.spot.key), row["gone_at"] ?? .null == .null, let facet = row["facet"]?.text else { continue }
            if let topic = try turn.topic(ofFacet: facet) { pages.insert(topic) }
            for found in try database.rows("SELECT id, text, mine FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL AND updated_at > ?",
                [.text(facet), .text(since)]) {
                guard let id = found[0].text, KnowledgeTable.mine(found[2].text)["text"] == nil,
                    !KnowledgePage.cited(found[1].text ?? "").contains(change.spot.key[0]) else {
                    continue
                }
                try turn.update(.paragraphs, id, ["stale": .integer(1)])
            }
        }
        for topic in pages.sorted() { try turn.recheck(page: topic) }
    }

    private func cells() throws {
        func each(_ sql: String, _ body: (String) throws -> Void) throws { for row in try database.rows(sql) { if let id = row[0].text { try body(id) } } }
        try each("SELECT DISTINCT w.id FROM kb_sayings s JOIN kb_waiting w ON w.id = s.waiting WHERE s.waiting IS NOT NULL AND w.done_at IS NOT NULL") {
            try turn.update(.waiting, $0, ["done_at": .null])
        }
        try each("SELECT w.id FROM kb_waiting w WHERE w.kind = 'claims' AND w.done_at IS NULL AND NOT EXISTS (SELECT 1 FROM kb_sayings WHERE waiting = w.id)") {
            try turn.update(.waiting, $0, ["done_at": .text(turn.stamp)])
        }
        // 等的那根主干已经点过头、说过不要了：不用等了
        try each("SELECT w.id FROM kb_waiting w JOIN kb_waiting t ON t.id = w.trunk WHERE w.done_at IS NULL AND t.done_at IS NOT NULL") {
            try turn.update(.waiting, $0, ["trunk": .null])
        }
        try each("""
            SELECT t.id FROM kb_waiting t WHERE t.kind = 'trunk' AND t.done_at IS NULL
              AND NOT EXISTS (SELECT 1 FROM kb_waiting WHERE trunk = t.id AND done_at IS NULL)
            """) {
            try turn.update(.waiting, $0, ["done_at": .text(turn.stamp)])
        }
    }
}

extension Knowledge.Level {
    /// 能不能直接放在 above 底下：主题可以挂在上面任何一层
    func sits(in above: Self) -> Bool {
        switch self {
        case .trunk: false
        case .branch: above == .trunk
        case .twig: above == .branch
        case .topic: above == .trunk || above == .branch || above == .twig
        case .facet: above == .topic
        }
    }
}
