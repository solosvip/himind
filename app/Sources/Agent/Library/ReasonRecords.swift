import Foundation
import Shared

// 收藏原因记的几样（快速决策和技能第 14 张，表在 CoreDatabase+Migrations 末尾）：
// - 原因表：reasons，各来源共用一套、一个顺序；名字去掉头尾空白后不能是空的、不能重。改名只改这里，记着它的都跟着变。
// - 哪一条记着哪几个：item_reasons，AI 填的和用户加的放一起，不分谁写的（写错了不碍事，不用一条条确认）。
// - 用户动过的：reason_touches，加过、去掉过哪怕一个，AI 就不再改这一条；撤销到没动过的样子，这个记号也没了。
struct ReasonRecords {
    /// AI 一条最多记几个，把握大的在前：有的模型觉得哪个都沾边，一排全写上等于没写
    static let most = 3

    /// 用户那头能改正的问题：原话给用户看
    enum Problem: Error, Equatable {
        case emptyName, longName, missing, stale
        case taken(String)

        var message: String {
            switch self {
            case .emptyName: return "原因不能为空"
            case .longName: return "原因最多 \(ReasonAPI.maxName) 个字"
            case .taken(let name): return "已有原因「\(name)」"
            case .missing: return "此原因不存在，可能已被删除"
            case .stale: return "原因已有变动，请重新排序"
            }
        }

        var status: Int {
            switch self {
            case .emptyName, .longName: return 400
            case .missing: return 404
            case .taken, .stale: return 409
            }
        }
    }

    /// 怎么撤
    enum Step: Sendable, Equatable {
        /// 加了一个原因：删掉它
        case created(Int64)
        /// 删掉了一个：照原来的编号、位置放回去，记着它的也回来
        case removed(id: Int64, name: String, position: Int64, items: [Int64: String])
        /// 给一条记上（at 是空的）、去掉了一个（at 是原来记上的时间）；touched 是那之前用户动没动过这一条
        case marked(item: Int64, reason: Int64, at: String?, touched: Bool)

        func without(_ gone: Set<Int64>) -> Step? {
            switch self {
            case .created: return self
            case .removed(let id, let name, let position, let items):
                return .removed(id: id, name: name, position: position, items: items.filter { !gone.contains($0.key) })
            case .marked(let item, _, _, _): return gone.contains(item) ? nil : self
            }
        }
    }

    let database: SQLite

    // MARK: - 原因表

    func all() throws -> [ReasonAPI.Reason] {
        try database.rows("""
            SELECT id, name, (SELECT COUNT(*) FROM item_reasons JOIN items ON items.id = item_id WHERE reason_id = reasons.id AND trashed_at IS NULL)
            FROM reasons ORDER BY position, id
            """).compactMap { row in
            guard let id = row[0].integer, let name = row[1].text else { return nil }
            return ReasonAPI.Reason(id: id, name: name, items: Int(row[2].integer ?? 0))
        }
    }

    func create(_ name: String) throws -> ReasonAPI.Reason {
        let name = try Self.checked(name)
        return try database.transaction {
            try requireFree(name, except: nil)
            try database.execute("INSERT INTO reasons (name, position) SELECT ?, COALESCE(MAX(position), 0) + 1 FROM reasons", [.text(name)])
            return ReasonAPI.Reason(id: try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0, name: name)
        }
    }

    func rename(_ id: Int64, to name: String) throws -> ReasonAPI.Reason {
        let name = try Self.checked(name)
        return try database.transaction {
            try requireFree(name, except: id)
            try database.execute("UPDATE reasons SET name = ? WHERE id = ?", [.text(name), .integer(id)])
            guard let one = try all().first(where: { $0.id == id }) else { throw Problem.missing }
            return one
        }
    }

    /// 回原来记着它的那几条和怎么撤
    func remove(_ id: Int64) throws -> (items: [Int64], step: Step) {
        try database.transaction {
            guard let row = try database.rows("SELECT name, position FROM reasons WHERE id = ?", [.integer(id)]).first, let name = row[0].text else {
                throw Problem.missing
            }
            let had = try database.rows("SELECT item_id, added_at FROM item_reasons WHERE reason_id = ? ORDER BY item_id DESC", [.integer(id)])
                .compactMap { row in row[0].integer.map { ($0, row[1].text ?? "") } }
            try database.execute("DELETE FROM reasons WHERE id = ?", [.integer(id)])
            return (had.map(\.0), .removed(id: id, name: name, position: row[1].integer ?? 0, items: Dictionary(uniqueKeysWithValues: had)))
        }
    }

    /// 照 ids 的顺序排；ids 要正好是现在的全部原因
    func order(_ ids: [Int64]) throws {
        try database.transaction {
            let now = try database.rows("SELECT id FROM reasons").compactMap { $0[0].integer }
            guard ids.count == now.count, Set(ids) == Set(now) else { throw Problem.stale }
            for (at, id) in ids.enumerated() {
                try database.execute("UPDATE reasons SET position = ? WHERE id = ?", [.integer(Int64(at + 1)), .integer(id)])
            }
        }
    }

    private static func checked(_ raw: String) throws -> String {
        let name = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !name.isEmpty else { throw Problem.emptyName }
        guard name.count <= ReasonAPI.maxName else { throw Problem.longName }
        return name
    }

    private func requireFree(_ name: String, except id: Int64?) throws {
        let rows = try database.rows("SELECT name FROM reasons WHERE name = ? COLLATE NOCASE AND id IS NOT ?", [.text(name), id.map { .integer($0) } ?? .null])
        if let taken = rows.first?[0].text { throw Problem.taken(taken) }
    }

    // MARK: - 哪一条记着哪几个

    /// 这几条各记着哪几个，照原因表的顺序；没有的不写
    func of(_ items: [Int64]) throws -> [Int64: [Int64]] {
        guard !items.isEmpty else { return [:] }
        let marks = Array(repeating: "?", count: items.count).joined(separator: ",")
        return try database.rows("""
            SELECT item_id, reason_id FROM item_reasons JOIN reasons ON reasons.id = reason_id WHERE item_id IN (\(marks)) ORDER BY position, reason_id
            """, items.map { .integer($0) }).reduce(into: [:]) { found, row in
            if let item = row[0].integer, let reason = row[1].integer { found[item, default: []].append(reason) }
        }
    }

    func touched(_ item: Int64) throws -> Bool {
        try !database.rows("SELECT 1 FROM reason_touches WHERE item_id = ?", [.integer(item)]).isEmpty
    }

    /// 用户给一条记上、去掉一个；本来就是那样、没有这条收藏的回 nil
    func mark(_ marking: ReasonAPI.Marking, at time: Date) throws -> Step? {
        try database.transaction {
            let item = SQLite.Value.integer(marking.id), reason = SQLite.Value.integer(marking.reason), stamp = SQLite.Value.text(CoreDatabase.timestamp(time))
            guard try !database.rows("SELECT 1 FROM reasons WHERE id = ?", [reason]).isEmpty else { throw Problem.missing }
            let was = try database.rows("SELECT added_at FROM item_reasons WHERE reason_id = ? AND item_id = ?", [reason, item]).first?[0].text
            guard (was == nil) == marking.add else { return nil }
            let touched = try touched(marking.id)
            if marking.add {
                try database.execute("INSERT INTO item_reasons (reason_id, item_id, added_at) SELECT ?, id, ? FROM items WHERE id = ?", [reason, stamp, item])
                guard try database.rows("SELECT changes()")[0][0].integer == 1 else { return nil }
            } else {
                try database.execute("DELETE FROM item_reasons WHERE reason_id = ? AND item_id = ?", [reason, item])
            }
            try database.execute("INSERT OR IGNORE INTO reason_touches (item_id, touched_at) VALUES (?, ?)", [item, stamp])
            return .marked(item: marking.id, reason: marking.reason, at: was, touched: touched)
        }
    }

    /// AI 有把握的几个：换掉它上回填的。用户动过的、进了废纸篓的、没了的不动；原因刚删掉的跳过
    func fill(_ item: Int64, with chosen: [Int64], at time: Date) throws {
        let free = "id = ? AND trashed_at IS NULL AND id NOT IN (SELECT item_id FROM reason_touches)"
        guard try !database.rows("SELECT 1 FROM items WHERE \(free)", [.integer(item)]).isEmpty else { return }
        try database.execute("DELETE FROM item_reasons WHERE item_id = ?", [.integer(item)])
        for reason in chosen {
            try database.execute("INSERT OR IGNORE INTO item_reasons (reason_id, item_id, added_at) SELECT id, ?, ? FROM reasons WHERE id = ?",
                                 [.integer(item), .text(CoreDatabase.timestamp(time)), .integer(reason)])
        }
    }

    /// 撤一步，回变了的那几条
    func undo(_ step: Step) throws -> [Int64] {
        try database.transaction {
            switch step {
            case .created(let id):
                // 已经被删掉了就算撤好了
                let had = try database.rows("SELECT item_id FROM item_reasons WHERE reason_id = ?", [.integer(id)]).compactMap { $0[0].integer }
                try database.execute("DELETE FROM reasons WHERE id = ?", [.integer(id)])
                return had
            case .removed(let id, let name, let position, let items):
                try requireFree(name, except: id)
                try database.execute("INSERT OR IGNORE INTO reasons (id, name, position) VALUES (?, ?, ?)", [.integer(id), .text(name), .integer(position)])
                for (item, at) in items { try put(id, on: item, at: at) }
                return items.keys.sorted(by: >)
            case .marked(let item, let reason, let at, let touched):
                if let at { try put(reason, on: item, at: at) } else {
                    try database.execute("DELETE FROM item_reasons WHERE reason_id = ? AND item_id = ?", [.integer(reason), .integer(item)])
                }
                if !touched { try database.execute("DELETE FROM reason_touches WHERE item_id = ?", [.integer(item)]) }
                return [item]
            }
        }
    }

    /// 照原来的时间放回去；收藏、原因没了的跳过
    private func put(_ reason: Int64, on item: Int64, at: String) throws {
        try database.execute("INSERT OR IGNORE INTO item_reasons (reason_id, item_id, added_at) SELECT reasons.id, items.id, ? FROM reasons, items "
                             + "WHERE reasons.id = ? AND items.id = ?", [.text(at), .integer(reason), .integer(item)])
    }

    /// 两条合成一条：哪一条是用户动过的就照哪一条；都动过、都没动过的合在一起
    func merge(_ other: Int64, into item: Int64) throws {
        let mine = try touched(item), theirs = try touched(other)
        if theirs, !mine { try database.execute("DELETE FROM item_reasons WHERE item_id = ?", [.integer(item)]) }
        if theirs || !mine {
            try database.execute("""
                INSERT OR IGNORE INTO item_reasons (reason_id, item_id, added_at)
                SELECT reason_id, ?, added_at FROM item_reasons WHERE item_id = ?
                """, [.integer(item), .integer(other)])
        }
        try database.execute("INSERT OR IGNORE INTO reason_touches (item_id, touched_at) SELECT ?, touched_at FROM reason_touches WHERE item_id = ?",
                             [.integer(item), .integer(other)])
    }
}
