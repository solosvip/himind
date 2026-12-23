import Foundation
import Shared

// 把收藏挪到另一个来源（公众号的小绿书单独成一类，公众号这条线第 19 张）：核心库里改来源和文件夹，作者的头像、置顶照搬一份到新来源。
// 各时间段的条数（item_slots）由收藏表上的触发器跟着改来源，这里不管。
// 硬盘上的文件夹、头像文件由资料库挪（Library+WechatNotes），这里只管核心库。
final class ItemMoves {
    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 要挪的一条：编号、文件夹（相对资料库）、作者编号和名字（文件夹 @名字 照它起）
    struct Item: Sendable, Equatable {
        let id: Int64
        let folder: String
        let authorId: String
        let authorHandle: String
    }

    /// 这个来源里的每一条，按编号先后
    func items(source: String) throws -> [Item] {
        try database.rows("SELECT id, folder, author_id, author_handle FROM items WHERE source = ? ORDER BY id", [.text(source)]).compactMap { row in
            guard let id = row[0].integer, let folder = row[1].text else { return nil }
            return Item(id: id, folder: folder, authorId: row[2].text ?? "", authorHandle: row[3].text ?? "")
        }
    }

    /// 改来源和文件夹；作者的头像那一行（地址、下到哪一步、版本）、置顶照搬到新来源，新来源已经有的不动。一起改，不会改一半
    func move(_ item: Item, from: String, to: String, folder: String) throws {
        try database.transaction {
            try database.execute("UPDATE items SET source = ?, folder = ? WHERE id = ? AND source = ?",
                                 [.text(to), .text(folder), .integer(item.id), .text(from)])
            try database.execute("""
                INSERT OR IGNORE INTO avatars (source, author_id, url, state, error, updated_at, version)
                SELECT ?, author_id, url, state, error, updated_at, version FROM avatars WHERE source = ? AND author_id = ?
                """, [.text(to), .text(from), .text(item.authorId)])
            // 置顶在侧栏的作者跟着置顶（作者表只记置顶，ItemAuthors）
            try database.execute("""
                INSERT OR IGNORE INTO authors (source, author_id, pinned_at)
                SELECT ?, author_id, pinned_at FROM authors WHERE source = ? AND author_id = ?
                """, [.text(to), .text(from), .text(item.authorId)])
        }
    }
}
