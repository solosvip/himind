import Foundation
import Shared

// 阅读状态和标星（MarkAPI，第 1 段第 12 张工单）：标几条、数各来源各几条。
// 只改核心库里的 read_state、starred、withheld（不给其他 AI 看）三栏；内容.md 不写这些（规格「资料库」），插件重新抓取也不碰（CoreDatabase.refresh）。
// 撤销（第 15 张工单）：标之前先记下这几条原来的样子（states），撤的时候照它改回去（restore）。条数不算废纸篓里的，废纸篓几条另数。
final class ItemMarks {
    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 标几条，回真的变了的那几条（本来就是这样的、已经没有了的不算），照问的顺序；一起改，不会改一半
    func mark(_ change: MarkAPI.Mark) throws -> [Int64] {
        let ids = change.ids.reduce(into: [Int64]()) { kept, id in if !kept.contains(id) { kept.append(id) } }
        guard !ids.isEmpty, change.read != nil || change.starred != nil || change.withheld != nil else { return [] }
        return try database.transaction {
            var changed: [Int64] = []
            for id in ids {
                var sets: [String] = []
                var differs: [String] = []
                var values: [SQLite.Value] = []
                if let read = change.read {
                    sets.append("read_state = ?")
                    differs.append("read_state != ?")
                    values.append(.text(read ? "read" : "unread"))
                }
                if let starred = change.starred {
                    sets.append("starred = ?")
                    differs.append("starred != ?")
                    values.append(.integer(starred ? 1 : 0))
                }
                if let withheld = change.withheld {
                    sets.append("withheld = ?")
                    differs.append("withheld != ?")
                    values.append(.integer(withheld ? 1 : 0))
                }
                // 只改不一样的那几条：哪几条真的变了，就看改到了几行
                try database.execute("UPDATE items SET \(sets.joined(separator: ", ")) WHERE id = ? AND (\(differs.joined(separator: " OR ")))",
                                     values + [.integer(id)] + values)
                if try database.rows("SELECT changes()")[0][0].integer == 1 { changed.append(id) }
            }
            return changed
        }
    }

    /// 一条原来的样子：读过没有、标没标星、给不给其他 AI 看
    struct State: Equatable, Sendable {
        var read: Bool
        var starred: Bool
        var withheld = false
    }

    /// 这几条现在的样子（已经没有了的不在里面）
    func states(_ ids: [Int64]) throws -> [Int64: State] {
        guard !ids.isEmpty else { return [:] }
        let marks = Array(repeating: "?", count: ids.count).joined(separator: ",")
        let rows = try database.rows("SELECT id, read_state, starred, withheld FROM items WHERE id IN (\(marks))", ids.map { .integer($0) })
        return rows.reduce(into: [:]) { states, row in
            if let id = row[0].integer { states[id] = State(read: row[1].text == "read", starred: row[2].integer == 1, withheld: row[3].integer == 1) }
        }
    }

    /// 撤销：照原来的样子改回去（只改当时动过的那一样）；已经没有了的跳过。回改了的那几条
    func restore(_ states: [Int64: State], read: Bool, starred: Bool, withheld: Bool) throws -> [Int64] {
        try database.transaction {
            var changed: [Int64] = []
            for (id, state) in states.sorted(by: { $0.key < $1.key }) {
                if read { try database.execute("UPDATE items SET read_state = ? WHERE id = ?", [.text(state.read ? "read" : "unread"), .integer(id)]) }
                if starred { try database.execute("UPDATE items SET starred = ? WHERE id = ?", [.integer(state.starred ? 1 : 0), .integer(id)]) }
                if withheld { try database.execute("UPDATE items SET withheld = ? WHERE id = ?", [.integer(state.withheld ? 1 : 0), .integer(id)]) }
                if try database.rows("SELECT changes()")[0][0].integer == 1 { changed.append(id) }
            }
            return changed
        }
    }

    /// 各来源各几条：一共、未读、标星（三条查询各走自己的索引：来源＋保存时间、只收未读的、只收标星的），都不算废纸篓里的；
    /// 废纸篓里几条走只收废纸篓的索引。归档的另数。只有废纸篓里、归档里有的来源也写上（侧栏的「废纸篓」照样写几条）
    func tallies() throws -> MarkAPI.Tallies {
        func count(_ condition: String) throws -> [String: Int] {
            try database.rows("SELECT source, COUNT(*) FROM items \(condition) GROUP BY source").reduce(into: [:]) { counts, row in
                if let source = row[0].text { counts[source] = Int(row[1].integer ?? 0) }
            }
        }
        let total = try count("WHERE trashed_at IS NULL")
        let unread = try count("WHERE read_state = 'unread' AND trashed_at IS NULL")
        let starred = try count("WHERE starred = 1 AND trashed_at IS NULL")
        let trashed = try count("WHERE trashed_at IS NOT NULL AND archived IS NULL")
        let archived = try count("WHERE trashed_at IS NOT NULL AND archived IS NOT NULL")
        let unsorted = try count("WHERE trashed_at IS NULL AND \(ItemPages.Scope.unsortedSQL)")
        return MarkAPI.Tallies(sources: Set(total.keys).union(trashed.keys).union(archived.keys).sorted().map { source in
            MarkAPI.Tally(source: source, total: total[source] ?? 0, unread: unread[source] ?? 0, starred: starred[source] ?? 0, trashed: trashed[source] ?? 0,
                          unsorted: unsorted[source] ?? 0, archived: archived[source] ?? 0)
        })
    }
}
