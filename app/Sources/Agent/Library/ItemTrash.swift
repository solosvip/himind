import Foundation
import Shared

// 废纸篓（TrashAPI，第 1 段第 15 张工单）：放进去、放回只改核心库里的 trashed_at（不在废纸篓里是 NULL），文件夹不动；
// 列表、时间轴、侧栏的条数、插件的蓝勾都不算废纸篓里的。彻底删除才删：这里删核心库里的记录，文件夹由 Library 删。
final class ItemTrash {
    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 放进废纸篓（trashed）、放回：回真的变了的那几条照问的顺序，连同它们原来的 trashed_at（撤销时放回去用）
    func set(_ ids: [Int64], trashed: Bool, at time: Date) throws -> [(id: Int64, before: String?)] {
        let ids = ids.reduce(into: [Int64]()) { kept, id in if !kept.contains(id) { kept.append(id) } }
        return try database.transaction {
            var changed: [(id: Int64, before: String?)] = []
            for id in ids {
                guard let row = try database.rows("SELECT trashed_at FROM items WHERE id = ?", [.integer(id)]).first else { continue }
                let before = row[0].text
                guard (before != nil) != trashed else { continue }
                try database.execute("UPDATE items SET trashed_at = ? WHERE id = ?", [trashed ? .text(CoreDatabase.timestamp(time)) : .null, .integer(id)])
                changed.append((id, before))
            }
            return changed
        }
    }

    /// 撤销：照原来的 trashed_at 改回去；已经彻底删掉的跳过。回改了的那几条
    func restore(_ before: [Int64: String?]) throws -> [Int64] {
        try database.transaction {
            var changed: [Int64] = []
            for (id, value) in before.sorted(by: { $0.key < $1.key }) {
                try database.execute("UPDATE items SET trashed_at = ? WHERE id = ?", [value.map { .text($0) } ?? .null, .integer(id)])
                if try database.rows("SELECT changes()")[0][0].integer == 1 { changed.append(id) }
            }
            return changed
        }
    }

    /// 这一条在不在废纸篓里（已经没有了是 nil）
    func isTrashed(_ id: Int64) throws -> Bool? {
        try database.rows("SELECT trashed_at IS NOT NULL FROM items WHERE id = ?", [.integer(id)]).first.map { $0[0].integer == 1 }
    }

    /// 要彻底删除的：这几条里在废纸篓里的，或者一个来源整个废纸篓里的；照列表的顺序（保存时间从新到旧），连同文件夹
    func purgeable(ids: [Int64]?, source: String?) throws -> [(id: Int64, folder: String)] {
        let rows: [[SQLite.Value]]
        if let ids {
            guard !ids.isEmpty else { return [] }
            let marks = Array(repeating: "?", count: ids.count).joined(separator: ",")
            rows = try database.rows("SELECT id, folder FROM items WHERE id IN (\(marks)) AND trashed_at IS NOT NULL ORDER BY saved_at DESC, id DESC",
                                     ids.map { .integer($0) })
        } else {
            rows = try database.rows("SELECT id, folder FROM items WHERE source = ? AND trashed_at IS NOT NULL ORDER BY saved_at DESC, id DESC",
                                     [.text(source ?? "")])
        }
        return rows.compactMap { row in
            guard let id = row[0].integer, let folder = row[1].text, !folder.isEmpty else { return nil }
            return (id, folder)
        }
    }

    /// 彻底删除这几条在核心库里的记录：收藏本身、它里面的每一份（插件的蓝勾跟着没了，再点保存照常存回来）、图片记录；
    /// 列表信息、在哪些分类里跟着删（ON DELETE CASCADE）。删除名单（删掉的评论）、作者置顶不动
    /// before 在同一次写里先做（记下彻底删除了哪几条，备份整理第 03 张）
    func delete(_ ids: [Int64], before: () throws -> Void = {}) throws {
        try database.transaction {
            try before()
            for id in ids {
                try database.execute("DELETE FROM item_members WHERE item_id = ?", [.integer(id)])
                try database.execute("DELETE FROM files WHERE item_id = ?", [.integer(id)])
                try database.execute("DELETE FROM items WHERE id = ?", [.integer(id)])
            }
        }
    }
}
