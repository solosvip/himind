import Foundation

// 选题写没写过、还来不来得及（工单 知识库 25）。用法是「挑」的方向都有，自己建的也一样。
// 状态只由用户标（KnowledgeEditing.status）。时效写着的那天过了：排到未写的最后、写「可能已过时」，不替他改成已过时。
extension KnowledgeStore {
    /// 用户那里现在是哪天，「2026-12-20」
    var today: String { LocalTime.day(clock.now(), clock.zone) }

    func idea(_ row: OwnedRow) -> Knowledge.Idea {
        let state = row["status"].flatMap(Knowledge.Idea.State.init(rawValue:)) ?? .unwritten, due = due(row)
        let late = state == .unwritten && due.map { $0 < today } == true
        return .init(state: state, at: state == .unwritten ? nil : row.date("status_at"), url: row["status_url"], due: due, late: late ? true : nil)
    }

    /// 最晚写到哪天。没写年份的照写下那一栏的那天推：AI 写的照拆出来那天，用户改过的照最近改它那天
    private func due(_ row: OwnedRow) -> String? {
        Self.fields(row).compactMap { field in
            DueDay.read(field, written: LocalTime.day(row.date(row.mine[Self.column + field.name] == nil ? "made_at" : "updated_at"), clock.zone))
        }.max()
    }

    /// 这几个方向里还没写、日子已经过了的
    func late(_ directions: [String]) throws -> Set<String> {
        guard !directions.isEmpty else { return [] }
        let today = today, columns = ["id", "fields", "mine", "made_at", "updated_at"]
        let hinted = DueDay.hints.flatMap { ["fields LIKE '%\($0)%'", "mine LIKE '%\($0)%'"] }.joined(separator: " OR ")
        return Set(try database.rows("""
            SELECT \(columns.joined(separator: ", ")) FROM kb_entries
            WHERE direction IN (\(Self.marks(directions.count))) AND status IS NULL AND aside_at IS NULL AND removed_at IS NULL AND (\(hinted))
            """, directions.map(SQLite.Value.text)).compactMap { row in
            let row = OwnedRow(Dictionary(uniqueKeysWithValues: zip(columns, row)))
            return due(row).map { $0 < today } == true ? row["id"] : nil
        })
    }

    /// 各方向未写、已写、已过时的各几个
    func ideas(_ files: [DirectionFile]) throws -> [String: Knowledge.Ideas] {
        let ids = files.filter { $0.use == .pick }.compactMap(\.id)
        var found = Dictionary(uniqueKeysWithValues: ids.map { ($0, Knowledge.Ideas(unwritten: 0, written: 0, passed: 0)) })
        for row in try database.rows("""
            SELECT direction, status, COUNT(*) FROM kb_entries
            WHERE direction IN (\(Self.marks(ids.count))) AND aside_at IS NULL AND removed_at IS NULL GROUP BY direction, status
            """, ids.map(SQLite.Value.text)) {
            guard let id = row[0].text else { continue }
            let count = Int(row[2].integer ?? 0)
            switch row[1].text.flatMap(Knowledge.Idea.State.init(rawValue:)) ?? .unwritten {
            case .unwritten: found[id]?.unwritten += count
            case .written: found[id]?.written += count
            case .passed: found[id]?.passed += count
            }
        }
        return found
    }
}
