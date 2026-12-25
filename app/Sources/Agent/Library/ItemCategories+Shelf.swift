import Foundation
import Shared

// 停用的分类（GitHub这条线第 17 张，核心库的 shelved_categories 表）：整个从分类名单里拿下来，另记一份原来的样子，
// 所以侧栏、挑分类的小面板、AI 放分类都不用另外认它停没停。里面的收藏先搬到用户选的分类；启用时照原来的位置放回去，是空的，搬走的不回来。
// 有子分类的一起停、一起启用。
extension ItemCategories {
    struct Shelved: Sendable, Equatable {
        let id: Int64
        let at: String
        let snapshot: Snapshot
    }

    /// 停用时做了什么，撤的时候照它退回去
    struct ShelfStep: Sendable, Equatable {
        let shelved: Int64
        var snapshot: Snapshot
        let to: Int64?
        /// 新放进 to 的（本来就在里面的不算）
        var moved: [Int64]
    }

    /// 停用一个；里面的搬到 to，nil 是尚未归类。回原来在里面的那几条
    func shelve(_ id: Int64, to: Int64?, at time: Date) throws -> (had: [Int64], step: ShelfStep) {
        try database.transaction {
            let snapshot = try snapshot(id, children: true)
            var members = snapshot.members
            for child in snapshot.children { members.merge(child.members) { old, _ in old } }
            if let to {
                guard to != id, !snapshot.children.contains(where: { $0.id == to }) else { throw Problem.missing }
                guard try one(to).source == snapshot.source else { throw Problem.otherSet }
            }
            let had = try removing(id, children: true)
            // 用户说了搬到这里：从此算用户放的
            if let to { for item in members.keys { try filing.claim(item, in: to) } }
            let moved = try to.map { try putting(members, into: $0) } ?? []
            let kept = String(decoding: try JSONEncoder().encode(snapshot.emptied()), as: UTF8.self)
            try database.execute("INSERT INTO shelved_categories (name, shelved_at, snapshot) VALUES (?, ?, ?)",
                                 [.text(snapshot.name), .text(CoreDatabase.timestamp(time)), .text(kept)])
            let shelved = try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0
            return (had, ShelfStep(shelved: shelved, snapshot: snapshot, to: to, moved: moved))
        }
    }

    /// 停用着的，后停的在前
    func shelf() throws -> [Shelved] {
        try database.rows("SELECT id, shelved_at, snapshot FROM shelved_categories ORDER BY shelved_at DESC, id DESC").compactMap { row in
            guard let id = row[0].integer, let at = row[1].text, let raw = row[2].text,
                  let snapshot = try? JSONDecoder().decode(Snapshot.self, from: Data(raw.utf8)) else { return nil }
            return Shelved(id: id, at: at, snapshot: snapshot)
        }
    }

    /// 重新启用：放回原来的位置，里面是空的。名字已经被别的分类用了回 taken
    func unshelve(_ id: Int64) throws -> CategoryAPI.Category {
        try database.transaction {
            guard let shelved = try shelf().first(where: { $0.id == id }) else { throw Problem.missing }
            let back = try putBack(shelved.snapshot)
            try database.execute("DELETE FROM shelved_categories WHERE id = ?", [.integer(id)])
            return try one(back.id)
        }
    }

    /// 撤销停用：搬过去的拿出来，分类和里面的都照原样放回去。回变了的那几条
    func undo(_ step: ShelfStep) throws -> [Int64] {
        try database.transaction {
            guard try shelf().contains(where: { $0.id == step.shelved }) else { throw Problem.missing }
            if let to = step.to {
                for item in step.moved {
                    try database.execute("DELETE FROM item_categories WHERE category_id = ? AND item_id = ?", [.integer(to), .integer(item)])
                }
            }
            let back = try putBack(step.snapshot).changed
            try database.execute("DELETE FROM shelved_categories WHERE id = ?", [.integer(step.shelved)])
            return back + step.moved.filter { !back.contains($0) }
        }
    }

    /// 停用着的里有没有叫这个名字的（AI 又提的，不用再问用户）
    func isShelved(_ name: String) throws -> Bool { try shelf().contains { $0.snapshot.name.lowercased() == name.lowercased() } }
}

extension ItemCategories.Snapshot {
    /// 只留分类自己的样子，里面有谁都不记：停用期间收藏的编号可能被新存的用上
    func emptied() -> Self {
        var bare = self
        (bare.members, bare.filing, bare.children) = ([:], .init(), children.map { $0.emptied() })
        return bare
    }
}
