import Foundation

// 知识库第 10 张（v0.4.811）：AI 把说明书里标空位的〔〕照抄进了主干的名字（「写作〕」），开资料库时去掉。
// 不是谁改了一回，不经 KnowledgeTurn、不进更新记录；所以记着的指纹要一起换，不然撤回「添加这根主干」会当成后来又改过、留着不退。
extension KnowledgeStore {
    static func dropStrayMarks(_ database: SQLite) throws {
        for table in [KnowledgeTable.nodes, .waiting] {
            let name = table == .nodes ? "COALESCE(json_extract(mine, '$.name'), name)" : "name"
            let rows = try database.rows("""
                SELECT \(table.columns.joined(separator: ", ")) FROM \(table.rawValue) WHERE \(name) LIKE '%〕%' AND \(name) NOT LIKE '%〔%'
                """)
            guard !rows.isEmpty else { continue }
            try database.transaction {
                for values in rows { try dropStrayMarks(database, table, Dictionary(uniqueKeysWithValues: zip(table.columns, values))) }
            }
        }
    }

    private static func dropStrayMarks(_ database: SQLite, _ table: KnowledgeTable, _ old: KnowledgeTable.Row) throws {
        guard let id = old["id"]?.text else { return }
        let fields = ["name", "takes", "excludes"]
        var new = KnowledgeTable.flat(old)
        for field in fields + fields.map({ "mine." + $0 }) { new[field] = new[field]?.text.map { .text(PlaceAnswer.unmarked($0)) } ?? new[field] }
        if table.ownable { new = KnowledgeTable.folded(new) }
        let columns = fields + (table.ownable ? ["mine"] : [])
        try database.execute("UPDATE \(table.rawValue) SET \(columns.map { $0 + " = ?" }.joined(separator: ", ")) WHERE id = ?",
                             columns.map { new[$0] ?? .null } + [.text(id)])
        // 记过它的几笔：哪一格的指纹是改前的字，换成改后的；「*」是整行的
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
