import Foundation

// 知识库第 33 张（v0.4.883）：树上的说法从「一句只在一处」搬成说法、放在哪、出处三张表。表里的几行是第 78 步搬的；
// 以前那些「一回」里记着的还是旧表的样子，开资料库时照新表换一遍，不然以前的更新撤不了。
extension KnowledgeStore {
    /// 还没换过的记号（第 78 步写下的），换完划掉
    static let tables = "knowledge.tables"

    /// 整个是一笔：中间断了，下次开资料库从头再来
    static func retable(_ database: SQLite) throws {
        guard try !database.rows("SELECT 1 FROM settings WHERE key = ?", [.text(tables)]).isEmpty else { return }
        try database.transaction {
            try KnowledgeRetabling(database).run()
            try database.execute("DELETE FROM settings WHERE key = ?", [.text(tables)])
        }
    }
}

/// 从新到旧一笔一笔看。改了几栏的，照栏分开；整行拿掉的，拆成两行；新添的只记着整行的指纹，要先往回推出它那时候是什么样，才算得出新的指纹。
private final class KnowledgeRetabling {
    private typealias Row = KnowledgeTable.Row

    private let database: SQLite
    /// 旧的一行，推到了现在看的这一笔那时候的样子（用户改的几样摊开成 mine.…）
    private var claims: [String: Row] = [:]
    private var supports: [String: Row] = [:]
    /// 每一回接着从第几笔往后写
    private var next: [Int64: Int64] = [:]

    init(_ database: SQLite) { self.database = database }

    func run() throws {
        claims = try before("kb_claims_before", "id", [
            "id", "facet", "position", "text", "kind", "mark", "why", "checked", "mine", "updated_at", "gone_at", "unused",
        ])
        supports = try before("kb_supports_before", "saying", ["saying", "claim", "relation", "at", "fault", "note"])
        for row in try database.rows("SELECT turn, MAX(n) FROM kb_changes GROUP BY turn") {
            if let turn = row[0].integer, let last = row[1].integer { next[turn] = last + 1 }
        }
        for row in try database.rows("""
            SELECT turn, n, tab, key, before, after FROM kb_changes WHERE tab IN ('kb_claims', 'kb_supports') ORDER BY turn DESC, n DESC
            """) {
            guard let turn = row[0].integer, let n = row[1].integer, let key = row[3].text else { continue }
            let old = try row[4].text.map(KnowledgeTable.decode), new = try row[5].text.map(KnowledgeTable.decode)
            if row[2].text == "kb_claims" { try claim(turn, n, key, old, new) } else { try support(turn, n, key, old, new) }
        }
    }

    private func before(_ table: String, _ key: String, _ columns: [String]) throws -> [String: Row] {
        var found: [String: Row] = [:]
        try database.each("SELECT \(columns.joined(separator: ", ")) FROM \(table)") { values in
            let row = KnowledgeTable.flat(Dictionary(uniqueKeysWithValues: zip(columns, values)))
            if let key = row[key]?.text { found[key] = row }
        }
        return found
    }

    /// 旧表那时候的指纹：跟着别的事变的几栏不算
    private static func print(_ row: Row, _ quiet: Set<String>) -> String { KnowledgeTable.print(of: row, quiet: quiet) }

    // MARK: - 说法：放在哪的几栏归 kb_places

    private static let placed: Set<String> = ["facet", "position", "unused", "mine.place"]

    private func claim(_ turn: Int64, _ n: Int64, _ id: String, _ old: Row?, _ new: Row?) throws {
        let there = claims[id], place = Self.id(.place, id)
        guard let old else {
            // 这一回新添的。推出来的和当时记的对不上（没走账改过的），照旧留着：对不上就算后来改过，撤的时候留着它
            claims[id] = nil
            let mark = new?["*"]?.text ?? "", same = there.map { Self.print($0, ["position", "updated_at", "unused"]) == mark } ?? false
            func fixed(_ table: KnowledgeTable, _ part: (Row) -> Row) -> Row { ["*": .text(there.flatMap { same ? table.print(of: part($0)) : nil } ?? mark)] }
            try write(turn, n, .claims, id, nil, fixed(.claims, Self.claim))
            return try write(turn, nil, .places, place, nil, fixed(.places, Self.place))
        }
        guard let new else {
            claims[id] = KnowledgeTable.flat(old)
            try write(turn, n, .claims, id, KnowledgeTable.folded(Self.claim(KnowledgeTable.flat(old))), nil)
            return try write(turn, nil, .places, place, KnowledgeTable.folded(Self.place(KnowledgeTable.flat(old))), nil)
        }
        claims[id] = there?.merging(old) { $1 }
        // 「用户放在这儿的」两边都记：说法上的，AI 不许拿掉；放的地方上的，AI 不许挪
        func part(_ row: Row, _ counts: (String) -> Bool) -> Row { row.filter { counts($0.key) } }
        let own = part(old) { !Self.placed.contains($0) || $0 == "mine.place" }, spot = part(old, Self.placed.contains)
        if !own.isEmpty { try write(turn, n, .claims, id, own, part(new) { own[$0] != nil }) }
        if !spot.isEmpty { try write(turn, own.isEmpty ? n : nil, .places, place, spot, part(new) { spot[$0] != nil }) }
    }

    private static func claim(_ row: Row) -> Row {
        row.filter { !placed.contains($0.key) || $0.key == "mine.place" }.merging(["state": .text("current"), "whole": .integer(0)]) { $1 }
    }

    private static func place(_ row: Row) -> Row {
        var place = row.filter { placed.contains($0.key) }
        (place["id"], place["claim"]) = (.text(id(.place, row["id"]?.text ?? "")), row["id"])
        return place
    }

    // MARK: - 出处：抄来的几样（哪条收藏、那句话、原话、谁说的）跟着条目走，撤的时候照条目现在的补上，这里不记

    private func support(_ turn: Int64, _ n: Int64, _ saying: String, _ old: Row?, _ new: Row?) throws {
        let there = supports[saying], id = Self.id(.source, saying)
        guard let old else {
            supports[saying] = nil
            var mark = new?["*"]?.text ?? ""
            if let there, Self.print(there, KnowledgeTable.remarks) == mark { mark = KnowledgeTable.sources.print(of: there.merging(["id": .text(id)]) { $1 }) }
            return try write(turn, n, .sources, id, nil, ["*": .text(mark)])
        }
        supports[saying] = new == nil ? old : there?.merging(old) { $1 }
        try write(turn, n, .sources, id, new == nil ? old.merging(["id": .text(id)]) { $1 } : old, new)
    }

    // MARK: -

    /// 新的号照旧的来（第 78 步也是这么起的）：对得上，搬到一半断了再搬一遍也还是它
    private static func id(_ kind: KnowledgeID.Kind, _ old: String) -> String { kind.rawValue + old.dropFirst() }

    /// n 没给的，接在那一回最后
    private func write(_ turn: Int64, _ n: Int64?, _ table: KnowledgeTable, _ key: String, _ before: Row?, _ after: Row?) throws {
        let values: [SQLite.Value] = try [.text(table.rawValue), .text(key), before.map { .text(try KnowledgeTable.encode($0)) } ?? .null,
                                          after.map { .text(try KnowledgeTable.encode($0)) } ?? .null]
        if let n { return try database.execute("UPDATE kb_changes SET tab = ?, key = ?, before = ?, after = ? WHERE turn = ? AND n = ?",
                                               values + [.integer(turn), .integer(n)]) }
        let n = next[turn] ?? 0
        next[turn] = n + 1
        try database.execute("INSERT INTO kb_changes (tab, key, before, after, turn, n) VALUES (?, ?, ?, ?, ?, ?)", values + [.integer(turn), .integer(n)])
    }
}
