import Foundation

/// 一回：AI 沉淀一次、用户改一次各算一回。条目、说法、树、方向每动一行都经它写——改前的样子记进 kb_changes，整回能退；
/// AI 动手时先看这一栏是不是用户定过的，是就不让动（UserOwned）。这是动知识库的唯一一个口，别处不许直接写这几张表。
/// 一行在一回里动了几次只记一笔：头一次动之前是什么样、收尾时是什么样（finish）。开一回、收一回在 KnowledgeStore.turn，退一回在 KnowledgeUndo。
final class KnowledgeTurn {
    typealias Row = KnowledgeTable.Row

    /// AI 想动用户定过的一栏
    struct UserOwned: Error {
        let table: KnowledgeTable
        let key: [String]
        let column: String
    }

    /// AI 的这一步不做：用户已经定过了。why 写进回话
    struct Declined: Error {
        let why: String
    }

    let id: String
    let seq: Int64
    let hand: Knowledge.Hand
    let at: Date
    var stamp: String { CoreDatabase.timestamp(at) }
    let database: SQLite
    let directions: DirectionFiles
    /// 动到了哪几页，照先后：主题、上面几层、条目、待归类、方向各记自己的号；方面、说法、段算它们那个主题的。推送和回话都照它
    private(set) var touched: [String] = []
    /// touched 里有的、这一回更新记录里说过的（主题和那一句）：删一个方向一回动几千页，拿数组查、回库里查都是平方级
    private var seen: Set<String> = []
    private var spoken: Set<[String]> = []
    /// 查过挂在哪些主题上的条目：一回里只查一次，后来新长上去、拿掉的依据自己会记它那个主题
    private var looked: Set<String> = []
    /// 动到了哪几条收藏的条目（kb_items 的编号）：收尾时记下，收藏文件夹里那一份要重写
    private var items: Set<Int64> = []
    /// 更新记录里写了几句
    private(set) var steps: Int64 = 0
    /// 动过哪几行，照先后；头一次动之前是什么样（新添的是 nil）
    private var order: [Spot] = []
    private var original: [Spot: Row?] = [:]
    /// 读过、还没动过的几行：退一回时同一行要看好几遍。动了就忘掉，下回重新读
    private var known: [Spot: Row?] = [:]
    /// 各方向照哪一栏分组：一回里问很多次（删方向连它几千个条目一起），文件只看一遍
    private var groups: [String: String?] = [:]

    /// 哪张表的哪一行
    struct Spot: Hashable {
        let table: KnowledgeTable
        let key: [String]
    }

    init(id: String, seq: Int64, hand: Knowledge.Hand, at: Date, database: SQLite, directions: DirectionFiles) {
        self.id = id
        self.seq = seq
        self.hand = hand
        self.at = at
        self.database = database
        self.directions = directions
    }

    // MARK: - 读一行

    func row(_ table: KnowledgeTable, _ key: String...) throws -> Row? { try row(table, key: key) }

    func row(_ table: KnowledgeTable, key: [String]) throws -> Row? {
        if table == .directions { return try directions.row(key[0]) }
        let spot = Spot(table: table, key: key)
        if let row = known[spot] { return row }
        let row = try database.rows("SELECT \(table.columns.joined(separator: ", ")) FROM \(table.rawValue) WHERE \(Self.matching(table))",
                                    key.map(SQLite.Value.text)).first.map { Dictionary(uniqueKeysWithValues: zip(table.columns, $0)) }
        known[spot] = .some(row)
        return row
    }

    // MARK: - 写一行

    func insert(_ table: KnowledgeTable, _ row: Row) throws {
        if hand == .ai, row["mine"] ?? .null != .null { throw Misuse(what: "AI 新添的一行里写了用户那一格") }
        if table == .directions {
            try directions.create(row)
        } else {
            let columns = row.keys.sorted()
            let marks = columns.map { _ in "?" }.joined(separator: ", ")
            try database.execute("INSERT INTO \(table.rawValue) (\(columns.joined(separator: ", "))) VALUES (\(marks))", columns.map { row[$0] ?? .null })
        }
        remember(table, table.keys.map { row[$0]?.text ?? "" }, nil)
        try touch(table, row)
    }

    /// 改几栏；一样的不算。回有没有真改。under：AI 重拆条目时，用户改过的那一栏底下那份照新的换（用户的那格不碰）
    @discardableResult
    func update(_ table: KnowledgeTable, key: [String], _ values: Row, under: Bool = false) throws -> Bool {
        guard let current = try row(table, key: key) else { throw Misuse(what: "要改的一行不在了：\(table.rawValue) \(key)") }
        let changed = values.filter { current[$0.key] ?? .null != $0.value }
        guard !changed.isEmpty else { return false }
        if hand == .ai { try guardUser(table, key, current, changed.keys, under: under) }
        remember(table, key, current)
        if table == .directions {
            try directions.update(key[0], changed)
            groups = [:]
        } else {
            let columns = changed.keys.sorted()
            try database.execute("UPDATE \(table.rawValue) SET \(columns.map { $0 + " = ?" }.joined(separator: ", ")) WHERE \(Self.matching(table))",
                                 columns.map { changed[$0] ?? .null } + key.map(SQLite.Value.text))
        }
        try touch(table, current)
        try touch(table, current.merging(changed) { $1 })
        return true
    }

    @discardableResult
    func update(_ table: KnowledgeTable, _ key: String, _ values: Row, under: Bool = false) throws -> Bool {
        try update(table, key: [key], values, under: under)
    }

    /// 真的拿掉一行。平时拿掉都是记个日子（gone_at、removed_at），真拿掉的只有：退回时这一回新添的、两个主题并成一个以后重了的「相关」、方向文件
    func delete(_ table: KnowledgeTable, key: [String]) throws {
        guard hand == .user else { throw Misuse(what: "AI 不拿掉东西") }
        guard var current = try row(table, key: key) else { return }
        try touch(table, current)
        if table == .directions {
            current[DirectionFiles.whole] = try directions.text(of: key[0]).map(SQLite.Value.text) ?? .null
            remember(table, key, current)
            try directions.remove(key[0])
        } else {
            remember(table, key, current)
            try database.execute("DELETE FROM \(table.rawValue) WHERE \(Self.matching(table))", key.map(SQLite.Value.text))
        }
    }

    /// 一个方向里在着的条目一起移出知识库。整批读、整批写：几千份一份一份来要好几秒，这期间资料库别的都干不了。
    /// 回的是移出以前的几行，照做成的先后
    func remove(entriesOf direction: String) throws -> [Row] {
        guard hand == .user else { throw Misuse(what: "AI 不拿掉东西") }
        let table = KnowledgeTable.entries, live = "direction = ? AND removed_at IS NULL", one = [SQLite.Value.text(direction)]
        let rows = try database.rows("SELECT \(table.columns.joined(separator: ", ")) FROM \(table.rawValue) WHERE \(live) ORDER BY made_at, id", one)
            .map { Dictionary(uniqueKeysWithValues: zip(table.columns, $0)) }
        // 主题页上写着撑着它的条目叫什么、移出去没有
        let pages = try database.rows("""
            SELECT DISTINCT e.id, n.parent FROM kb_entries e JOIN kb_sayings s ON s.entry = e.id JOIN kb_supports u ON u.saying = s.id
              JOIN kb_claims c ON c.id = u.claim JOIN kb_nodes n ON n.id = c.facet WHERE e.direction = ? AND e.removed_at IS NULL
            """, one)
        let topics = Dictionary(grouping: pages) { $0[0].text ?? "" }
        for row in rows {
            guard let id = row["id"]?.text else { continue }
            remember(table, [id], row)
            touch(id)
            looked.insert(id)
            if let item = row["item"]?.integer { items.insert(item) }
            for found in topics[id] ?? [] { found[1].text.map(touch) }
        }
        try database.execute("UPDATE \(table.rawValue) SET removed_at = ? WHERE \(live)", [.text(stamp)] + one)
        try database.execute("DELETE FROM kb_entry_groups WHERE direction = ?", one)
        return rows
    }

    /// 每动一行都经这里：记下动之前的样子
    private func remember(_ table: KnowledgeTable, _ key: [String], _ row: Row?) {
        let spot = Spot(table: table, key: key)
        known.removeValue(forKey: spot)
        guard original[spot] == nil else { return }
        original[spot] = .some(row)
        order.append(spot)
    }

    /// 收尾：动过的每一行照头尾各记一笔。绕了一圈又和原来一样的不记
    func finish() throws {
        for item in items { try database.execute("UPDATE kb_items SET filed = NULL WHERE id = ?", [.integer(item)]) }
        var n: Int64 = 0
        for spot in order {
            let old = original[spot] ?? nil, new = try row(spot.table, key: spot.key)
            let before: String?, after: String?
            switch (old, new) {
            case (nil, nil): continue
            case (nil, let new?): (before, after) = (nil, try KnowledgeTable.encode(["*": .text(spot.table.print(of: new))]))
            case (let old?, nil): (before, after) = (try KnowledgeTable.encode(old), nil)
            case (let old?, let new?):
                // 用户那一格摊开，一样一样记
                let old = KnowledgeTable.flat(old), new = KnowledgeTable.flat(new)
                let moved = Set(old.keys).union(new.keys).filter { $0 != DirectionFiles.whole && old[$0] ?? .null != new[$0] ?? .null }
                guard !moved.isEmpty else { continue }
                before = try KnowledgeTable.encode(moved.reduce(into: [:]) { $0[$1] = old[$1] ?? .null })
                after = try KnowledgeTable.encode(moved.reduce(into: [:]) { $0[$1] = .text(KnowledgeTable.print(new[$1])) })
            }
            try database.execute("INSERT INTO kb_changes (turn, n, tab, key, before, after) VALUES (?, ?, ?, ?, ?, ?)",
                                 [.integer(seq), .integer(n), .text(spot.table.rawValue), .text(spot.key.joined(separator: "/")),
                                  before.map(SQLite.Value.text) ?? .null, after.map(SQLite.Value.text) ?? .null])
            n += 1
        }
    }

    // MARK: - 用户改一栏

    /// 用户把一栏改成 text：记在用户自己那一格。改得和 AI 写的一样，就是不改了
    func own(_ table: KnowledgeTable, _ key: String, _ field: String, _ text: String, written: String?) throws {
        guard hand == .user else { throw Misuse(what: "AI 不写用户那一格") }
        var mine = KnowledgeTable.mine(try row(table, key)?["mine"]?.text)
        mine[field] = text == written ? nil : text
        try update(table, key, ["mine": KnowledgeTable.json(mine).map(SQLite.Value.text) ?? .null])
    }

    /// 换回 AI 写的
    func disown(_ table: KnowledgeTable, _ key: String, _ field: String) throws {
        var mine = KnowledgeTable.mine(try row(table, key)?["mine"]?.text)
        mine[field] = nil
        try update(table, key, ["mine": KnowledgeTable.json(mine).map(SQLite.Value.text) ?? .null])
    }

    /// 更新记录里的一句：对哪个主题做了什么。同一回里说过的不再说
    func did(_ topic: String, _ what: Knowledge.Recent.Did, _ text: String) throws {
        guard spoken.insert([topic, text]).inserted else { return }
        try database.execute("INSERT INTO kb_did (turn, n, topic, what, text) VALUES (?, ?, ?, ?, ?)",
                             [.integer(seq), .integer(steps), .text(topic), .text(what.rawValue), .text(text)])
        steps += 1
    }

    // MARK: -

    /// 用不着给用户看的错：程序自己写错了
    struct Misuse: Error, CustomStringConvertible {
        let what: String
        var description: String { "知识库：" + what }
    }

    private func guardUser(_ table: KnowledgeTable, _ key: [String], _ current: Row, _ columns: some Collection<String>, under: Bool) throws {
        // 移出去的条目 AI 拿不回来；只有整份都移出去过、用户自己又点了一次拆的，跟着回来
        for column in columns where Self.userOnly.contains(column) && !(under && column == "removed_at") {
            throw UserOwned(table: table, key: key, column: column)
        }
        let mine = KnowledgeTable.mine(current["mine"]?.text)
        guard !mine.isEmpty else { return }
        for column in columns {
            if mine[column] != nil, !under { throw UserOwned(table: table, key: key, column: column) }
            // 用户放的、拿掉的，AI 不许再挪、再拿掉、再拿回来
            if mine[Self.place] != nil, table.places.contains(column) || column == "gone_at" { throw UserOwned(table: table, key: key, column: column) }
        }
    }

    /// 只有用户能动的几栏
    private static let userOnly: Set<String> = ["mine", "starred", "removed_at", "status", "status_at", "status_url"]

    /// mine 里的一样：这一处是用户放在这儿的
    static let place = "place"

    private static func matching(_ table: KnowledgeTable) -> String { table.keys.map { $0 + " = ?" }.joined(separator: " AND ") }

    /// 这个方向照哪一栏分组
    func group(_ direction: String) throws -> String? {
        if let known = groups[direction] { return known }
        let group = try directions.file(direction)?["group"]
        groups[direction] = .some(group)
        return group
    }

    // MARK: - 动到了哪几页

    func touch(_ id: String) { if seen.insert(id).inserted { touched.append(id) } }

    private func touch(_ table: KnowledgeTable, _ row: Row) throws {
        switch table {
        case .nodes:
            guard let id = row["id"]?.text else { return }
            if row["kind"]?.text == Knowledge.Level.facet.rawValue { row["parent"]?.text.map(touch) } else { touch(id) }
        case .claims: try topic(ofFacet: row["facet"]?.text).map(touch)
        case .supports:
            for found in try database.rows("SELECT facet FROM kb_claims WHERE id = ?", [row["claim"] ?? .null]) { try topic(ofFacet: found[0].text).map(touch) }
            for found in try database.rows("SELECT entry FROM kb_sayings WHERE id = ?", [row["saying"] ?? .null]) { found[0].text.map(touch) }
        case .paragraphs, .gaps, .dropped: row["topic"]?.text.map(touch)
        case .related:
            row["a"]?.text.map(touch)
            row["b"]?.text.map(touch)
        case .entries:
            guard let id = row["id"]?.text else { return }
            touch(id)
            if let item = row["item"]?.integer { items.insert(item) }
            // 主题页上写着撑着它的条目叫什么、移出去没有
            guard looked.insert(id).inserted else { return }
            for found in try database.rows("""
                SELECT DISTINCT n.parent FROM kb_sayings s JOIN kb_supports u ON u.saying = s.id JOIN kb_claims c ON c.id = u.claim
                  JOIN kb_nodes n ON n.id = c.facet WHERE s.entry = ?
                """, [.text(id)]) { found[0].text.map(touch) }
        case .sayings:
            row["entry"]?.text.map(touch)
            for found in try database.rows("SELECT item FROM kb_entries WHERE id = ?", [row["entry"] ?? .null]) {
                if let item = found[0].integer { items.insert(item) }
            }
        case .waiting, .directions: row["id"]?.text.map(touch)
        }
    }

    func topic(ofFacet facet: String?) throws -> String? {
        guard let facet else { return nil }
        return try database.rows("SELECT parent FROM kb_nodes WHERE id = ?", [.text(facet)]).first?[0].text
    }
}
