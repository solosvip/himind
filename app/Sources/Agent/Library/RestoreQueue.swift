import Foundation
import Shared

// 从备份还原时下收藏里的文件按什么顺序（第 1 段第 30 张工单）：照核心库里的收藏，按保存时间从新到旧、一批一批（同一时间的按编号从大到小）。
// 只排那份备份拍的时候已经有的（保存时间不晚于它）：还原期间新存的本来就在这台 Mac 上。
// 下完以后核对要的也在这里：核心库写着存好了的文件、缺的改成只记地址（备份整理第 09 张，RestoreSettle）。
final class RestoreQueue {
    /// 一条收藏的文件夹（相对资料库）和它在顺序里的位置
    struct Folder: Equatable, Sendable {
        var id: Int64
        var folder: String
        var savedAt: String
    }

    /// 核心库写着存好了的一个文件
    struct Stored: Equatable, Sendable {
        /// 它在 files 表里的第几行（一批批往下用）
        var row: Int64
        var item: Int64
        var folder: String
        var name: String
        var kind: Contents.File.Kind

        /// 在收藏文件夹里的位置（图片/1.webp）
        var place: String { kind.folder + "/" + name }
    }

    private let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 一共几条收藏（废纸篓里的也算）：资料库空不空
    func itemCount() throws -> Int {
        Int(try database.rows("SELECT count(*) FROM items").first?[0].integer ?? 0)
    }

    /// 要下的一共几个文件夹（notAfter 是那份备份拍的时间，和 saved_at 一样的写法）
    func total(notAfter: String) throws -> Int {
        Int(try database.rows("SELECT count(*) FROM items WHERE saved_at <= ?", [.text(notAfter)]).first?[0].integer ?? 0)
    }

    /// 接着 after 那一条（保存时间、编号）往下的 limit 个（after 是 nil 从最新的开始）
    func batch(after: (savedAt: String, id: Int64)?, notAfter: String, limit: Int) throws -> [Folder] {
        var sql = "SELECT id, folder, saved_at FROM items WHERE saved_at <= ?"
        var values: [SQLite.Value] = [.text(notAfter)]
        if let after {
            sql += " AND (saved_at < ? OR (saved_at = ? AND id < ?))"
            values += [.text(after.savedAt), .text(after.savedAt), .integer(after.id)]
        }
        sql += " ORDER BY saved_at DESC, id DESC LIMIT ?"
        values.append(.integer(Int64(limit)))
        return try database.rows(sql, values).compactMap { row in
            guard let id = row[0].integer, let folder = row[1].text, let saved = row[2].text else { return nil }
            return Folder(id: id, folder: folder, savedAt: saved)
        }
    }

    /// 核心库写着存好了的，从 after 那一行往后的 limit 个
    func stored(after: Int64, limit: Int) throws -> [Stored] {
        try database.rows("""
            SELECT files.rowid, item_id, folder, name, kind FROM files JOIN items ON items.id = item_id
            WHERE files.rowid > ? AND state = 'done' ORDER BY files.rowid LIMIT ?
            """, [.integer(after), .integer(Int64(limit))]).compactMap { row in
            guard let number = row[0].integer, let item = row[1].integer, let folder = row[2].text, let name = row[3].text,
                  let kind = row[4].text.flatMap(Contents.File.Kind.init) else { return nil }
            return Stored(row: number, item: item, folder: folder, name: name, kind: kind)
        }
    }

    /// 缺的改成只记地址。触发器会把它们记成用户删的（备份里能删的那一类），这里改回「文件丢失」：不是用户删的。
    /// 照记的时间认，只改这一回记的：看硬盘的当中用户真删了的不动
    func unload(_ files: [Stored], at time: Date) throws {
        try database.transaction {
            for file in files {
                try database.execute("""
                    UPDATE files SET state = 'remote', error = NULL, quality = NULL, thumbnail = 0, thumbnail_version = NULL, single = 0, updated_at = ?
                    WHERE item_id = ? AND name = ? AND state = 'done'
                    """, [.text(CoreDatabase.timestamp(time)), .integer(file.item), .text(file.name)])
                try database.execute("""
                    UPDATE backup_differences SET kind = 'missing' WHERE kind = 'gone' AND at = ? AND folder = ? AND file = ?
                      AND url = (SELECT url FROM files WHERE item_id = ? AND name = ?)
                    """, [.text(CoreDatabase.timestamp(time)), .text(file.folder), .text(file.place), .integer(file.item), .text(file.name)])
            }
        }
    }
}
