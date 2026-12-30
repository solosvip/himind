import Foundation
import Shared

// 废纸篓和归档（TrashAPI，第 1 段第 15 张工单、GitHub这条线第 14 张）：放进去、放回只改核心库里的 trashed_at（不在废纸篓里是 NULL），文件夹不动；
// 列表、时间轴、侧栏的条数、插件的蓝勾都不算废纸篓里的。归档的也写 trashed_at，另记 archived，清空废纸篓不动它们。彻底删除才删：这里删核心库里的记录，文件夹由 Library 删。
final class ItemTrash {
    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 一条现在在哪：在墙上、在废纸篓里、归档了
    enum Place: Equatable, Sendable {
        case here, trash
        case archive(TrashAPI.Why)
    }

    /// 原来的那两栏，撤销时照它写回去
    struct State: Equatable, Sendable {
        var trashedAt: String?
        var archived: String?
    }

    /// 放进废纸篓、归档、放回：回真的变了的那几条照问的顺序，连同它们原来的样子（撤销用）。已经归档的再归一次不算变
    func move(_ ids: [Int64], to place: Place, at time: Date) throws -> [(id: Int64, before: State)] {
        try database.transaction { try moveTogether(ids, to: place, at: time) }
    }

    /// 和 move 一样，用在已经开着的一笔里（CoreDatabase.together）
    func moveTogether(_ ids: [Int64], to place: Place, at time: Date) throws -> [(id: Int64, before: State)] {
        var changed: [(id: Int64, before: State)] = []
        for id in ids {
            guard let row = try database.rows("SELECT trashed_at, archived FROM items WHERE id = ?", [.integer(id)]).first else { continue }
            let before = State(trashedAt: row[0].text, archived: row[1].text)
            let after: State
            switch place {
            case .here: after = State()
            case .trash: after = State(trashedAt: CoreDatabase.timestamp(time))
            case .archive(let why): after = State(trashedAt: CoreDatabase.timestamp(time), archived: why.rawValue)
            }
            guard (before.trashedAt == nil) != (after.trashedAt == nil) || (before.archived == nil) != (after.archived == nil) else { continue }
            try write(after, to: id)
            changed.append((id, before))
        }
        return changed
    }

    private func write(_ state: State, to id: Int64) throws {
        func value(_ text: String?) -> SQLite.Value { text.map(SQLite.Value.text) ?? .null }
        try database.execute("UPDATE items SET trashed_at = ?, archived = ? WHERE id = ?", [value(state.trashedAt), value(state.archived), .integer(id)])
    }

    /// 撤销：照原来的样子改回去；已经彻底删掉的跳过。回改了的那几条
    func restore(_ before: [Int64: State]) throws -> [Int64] {
        try database.transaction {
            var changed: [Int64] = []
            for (id, state) in before.sorted(by: { $0.key < $1.key }) {
                try write(state, to: id)
                if try database.rows("SELECT changes()")[0][0].integer == 1 { changed.append(id) }
            }
            return changed
        }
    }

    /// 这几条里是 GitHub 项目的，照原来的顺序
    func projects(_ ids: [Int64]) throws -> [Int64] {
        try ids.filter { try !database.rows("SELECT 1 FROM items WHERE id = ? AND source = 'github'", [.integer($0)]).isEmpty }
    }

    /// 那两栏现在什么样（已经没有了是 nil）
    func state(_ id: Int64) throws -> State? {
        try database.rows("SELECT trashed_at, archived FROM items WHERE id = ?", [.integer(id)])
            .first.map { State(trashedAt: $0[0].text, archived: $0[1].text) }
    }

    /// 这一条在不在废纸篓里（已经没有了是 nil）
    func isTrashed(_ id: Int64) throws -> Bool? {
        try database.rows("SELECT trashed_at IS NOT NULL FROM items WHERE id = ?", [.integer(id)]).first.map { $0[0].integer == 1 }
    }

    /// 要彻底删除的：这几条里在废纸篓里的、归档的，或者一个来源整个废纸篓里的（归档的不算）；照列表的顺序（保存时间从新到旧），连同文件夹
    func purgeable(ids: [Int64]?, source: String?) throws -> [(id: Int64, folder: String)] {
        let rows: [[SQLite.Value]]
        if let ids {
            guard !ids.isEmpty else { return [] }
            let marks = Array(repeating: "?", count: ids.count).joined(separator: ",")
            rows = try database.rows("SELECT id, folder FROM items WHERE id IN (\(marks)) AND trashed_at IS NOT NULL ORDER BY saved_at DESC, id DESC",
                                     ids.map { .integer($0) })
        } else {
            rows = try database.rows("""
                SELECT id, folder FROM items WHERE source = ? AND trashed_at IS NOT NULL AND archived IS NULL ORDER BY saved_at DESC, id DESC
                """, [.text(source ?? "")])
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
