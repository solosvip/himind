import Foundation
import Shared

// 按文件名排的文件列表（?order=name）：中文按拼音、数字按大小，和网页自己插新条目时的顺序一样（itemsFeed.ts 的 byName）。
// SQLite 不认中文顺序，这个范围里的编号和名字全读出来在这里排：拖进来的文件最多几千个。
// 位置和按时间排的一个意思：before 是照列表顺序接在这一条后面的，after 是它前面的。
extension ItemPages {
    private static let chinese = Locale(identifier: "zh-Hans-CN")

    private struct Named {
        let id: Int64
        let name: String

        /// 同名的编号大的在前
        func precedes(_ other: Named) -> Bool {
            switch name.compare(other.name, options: [.numeric], range: nil, locale: ItemPages.chinese) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: id > other.id
            }
        }
    }

    /// 取一段；位置用的那一条已经没有了是 nil
    func namedPage(_ scope: Scope, at position: Position, limit: Int) throws -> WindowAPI.Page? {
        let clause = try self.clause(scope)
        let columns = "SELECT id, COALESCE((SELECT name FROM local_files WHERE item_id = items.id), lead) FROM items"
        func named(_ row: [SQLite.Value]) -> Named? { row[0].integer.flatMap { id in row[1].text.map { Named(id: id, name: $0) } } }
        let all = try database.rows("\(columns) WHERE \(clause.sql)", clause.values).compactMap(named).sorted { $0.precedes($1) }
        /// 这一条排第几（已经不在这个范围里的，是它本该在的地方）
        func place(of id: Int64) throws -> (index: Int, inside: Bool)? {
            guard let anchor = try database.rows("\(columns) WHERE id = ?", [.integer(id)]).first.flatMap(named) else { return nil }
            let index = all.firstIndex { !$0.precedes(anchor) } ?? all.count
            return (index, index < all.count && all[index].id == id)
        }
        let range: Range<Int>
        switch position {
        case .newest, .until:
            range = 0 ..< min(limit, all.count)
        case .before(let id):
            guard let found = try place(of: id) else { return nil }
            let from = min(found.index + (found.inside ? 1 : 0), all.count)
            range = from ..< min(from + limit, all.count)
        case .after(let id):
            guard let found = try place(of: id) else { return nil }
            range = max(0, found.index - limit) ..< found.index
        case .around(let id):
            guard let found = try place(of: id) else { return nil }
            // 前面一半、这一条和后面的；后面不够时前面多取，凑满一段
            var above = min((limit - 1) / 2, found.index)
            above = min(found.index, max(above, limit - (all.count - found.index)))
            let from = found.index - above
            range = from ..< min(from + limit, all.count)
        }
        let ids = all[range].map(\.id)
        var found: [Int64: WindowAPI.Item] = [:]
        if !ids.isEmpty {
            let marks = Array(repeating: "?", count: ids.count).joined(separator: ", ")
            for item in try items("WHERE id IN (\(marks))", ids.map { .integer($0) }) { found[item.id] = item }
        }
        return WindowAPI.Page(items: try withSnippets(ids.compactMap { found[$0] }, scope.search?.words ?? []), start: range.lowerBound, total: all.count)
    }
}
