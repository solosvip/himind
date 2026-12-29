import Foundation

// 知识库里已经存下的几处毛病，开资料库时改过来。
// 不是谁改了一回，不经 KnowledgeTurn、不进更新记录；所以记着的指纹要一起换（reprint），不然撤回那一回会当成后来又改过、留着不退。
extension KnowledgeStore {
    /// 知识库第 10 张（v0.4.811）：AI 把说明书里标空位的〔〕照抄进了主干的名字（「写作〕」），去掉
    static func dropStrayMarks(_ database: SQLite) throws {
        for table in [KnowledgeTable.nodes, .waiting] {
            let name = table == .nodes ? "COALESCE(json_extract(mine, '$.name'), name)" : "name"
            let rows = try rows(database, table, where: "\(name) LIKE '%〕%' AND \(name) NOT LIKE '%〔%'")
            guard !rows.isEmpty else { continue }
            let fields = ["name", "takes", "excludes"]
            try database.transaction {
                for old in rows {
                    var new = KnowledgeTable.flat(old)
                    for field in fields + fields.map({ "mine." + $0 }) { new[field] = new[field]?.text.map { .text(PlaceAnswer.unmarked($0)) } ?? new[field] }
                    if table.ownable { new = KnowledgeTable.folded(new) }
                    try mend(database, table, old, new, columns: fields + (table.ownable ? ["mine"] : []))
                }
            }
        }
    }

    /// 待定第 267 张（v0.4.852）：转述别人的一句看法，凭什么那一句写成了发帖人的（写着「小林的个人观点」，其实是老周的）；名字和汉字挤在一起的空开。
    /// 只认 himind 自己写的那几种，照着撑它的那一句重写一遍。一个资料库做一回，谁来记着由 CoreDatabase 管
    static func nameSpeakers(_ database: SQLite) throws {
        let said = try database.rows("""
            SELECT c.id, c.why, COALESCE(s.origin, '') = 'relayed' AS relayed, s.who,
                CASE WHEN i.id IS NULL THEN k.author ELSE COALESCE(NULLIF(p.author_name, ''), i.author_handle) END
            FROM kb_claims c JOIN kb_supports u ON u.claim = c.id JOIN kb_sayings s ON s.id = u.saying JOIN kb_entries e ON e.id = s.entry
                JOIN kb_items k ON k.id = e.item LEFT JOIN items i ON i.id = k.item_id LEFT JOIN item_previews p ON p.item_id = i.id
            WHERE c.why LIKE '%个人观点' OR c.why LIKE '仅%一处来源%'
            ORDER BY c.id, relayed, u.at, s.position
            """)
        // 几句撑着同一句的：对得上原来那几个字的头一句；本人说的排在转述的前面，免得把本来写对的改掉
        var fixed: [String: String] = [:], seen: Set<String> = []
        for row in said {
            guard let claim = row[0].text, let why = row[1].text, !seen.contains(claim),
                  let new = KnowledgeWording.renamed(why, author: row[4].text ?? "", relayed: row[2].integer == 1, who: row[3].text) else { continue }
            seen.insert(claim)
            if new != why { fixed[claim] = new }
        }
        guard !fixed.isEmpty else { return }
        try database.transaction {
            for (claim, why) in fixed.sorted(by: { $0.key < $1.key }) {
                for old in try rows(database, .claims, where: "id = ?", [.text(claim)]) {
                    try mend(database, .claims, old, old.merging(["why": .text(why)]) { $1 }, columns: ["why"])
                }
            }
        }
    }

    private static func rows(_ database: SQLite, _ table: KnowledgeTable, where condition: String,
                             _ values: [SQLite.Value] = []) throws -> [KnowledgeTable.Row] {
        try database.rows("SELECT \(table.columns.joined(separator: ", ")) FROM \(table.rawValue) WHERE \(condition)", values)
            .map { Dictionary(uniqueKeysWithValues: zip(table.columns, $0)) }
    }

    /// 一行的这几栏换成改好的，记过它的几笔跟着换
    private static func mend(_ database: SQLite, _ table: KnowledgeTable, _ old: KnowledgeTable.Row, _ new: KnowledgeTable.Row, columns: [String]) throws {
        guard let id = old["id"]?.text else { return }
        try database.execute("UPDATE \(table.rawValue) SET \(columns.map { $0 + " = ?" }.joined(separator: ", ")) WHERE id = ?",
                             columns.map { new[$0] ?? .null } + [.text(id)])
        try reprint(database, table, id, old, new)
    }

    /// 记过它的几笔：哪一格的指纹是改前的字，换成改后的；「*」是整行的
    private static func reprint(_ database: SQLite, _ table: KnowledgeTable, _ id: String, _ old: KnowledgeTable.Row, _ new: KnowledgeTable.Row) throws {
        let was = KnowledgeTable.flat(old), now = KnowledgeTable.flat(new)
        for change in try database.rows("SELECT turn, n, after FROM kb_changes WHERE tab = ? AND key = ? AND after IS NOT NULL",
                                        [.text(table.rawValue), .text(id)]) {
            let after = try KnowledgeTable.decode(change[2].text ?? "")
            let fixed = after.reduce(into: after) { fixed, one in
                let (before, later) = one.key == "*" ? (table.print(of: old), table.print(of: new))
                    : (KnowledgeTable.print(was[one.key]), KnowledgeTable.print(now[one.key]))
                if one.value.text == before { fixed[one.key] = .text(later) }
            }
            guard fixed != after else { continue }
            try database.execute("UPDATE kb_changes SET after = ? WHERE turn = ? AND n = ?", [.text(try KnowledgeTable.encode(fixed)), change[0], change[1]])
        }
    }
}
