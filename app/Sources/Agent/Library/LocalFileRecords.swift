import Foundation

/// 核心库里记着的电脑上的文件（local_files 表）：认重复、列表上写类型和大小、找原文件
final class LocalFileRecords {
    struct Row: Sendable, Equatable {
        let item: Int64
        let source: String
        let folder: String
        let name: String
        let sha256: String?
        let trashed: Bool
    }

    /// 列表那一行要的
    struct Facts: Sendable, Equatable {
        let name: String
        let bytes: Int64
        let pages: Int?
    }

    let database: SQLite

    init(_ database: SQLite) { self.database = database }

    func insert(item: Int64, name: String, bytes: Int64, sha256: String?, pages: Int?) throws {
        try database.execute("INSERT INTO local_files (item_id, name, bytes, sha256, pages) VALUES (?, ?, ?, ?, ?)",
                             [.integer(item), .text(name), .integer(bytes), sha256.map(SQLite.Value.text) ?? .null,
                              pages.map { .integer(Int64($0)) } ?? .null])
    }

    /// 一样大的那几份（废纸篓里的也算）
    func sameSize(_ bytes: Int64) throws -> [Row] {
        try database.rows("""
            SELECT item_id, source, folder, name, sha256, trashed_at IS NOT NULL FROM local_files JOIN items ON items.id = item_id
            WHERE bytes = ? ORDER BY item_id
            """, [.integer(bytes)]).compactMap { row in
            guard let item = row[0].integer, let source = row[1].text, let folder = row[2].text, let name = row[3].text else { return nil }
            return Row(item: item, source: source, folder: folder, name: name, sha256: row[4].text, trashed: row[5].integer == 1)
        }
    }

    func setHash(_ sha256: String, item: Int64) throws {
        try database.execute("UPDATE local_files SET sha256 = ? WHERE item_id = ?", [.text(sha256), .integer(item)])
    }

    /// 这一条的原文件在资料库里的哪儿（相对资料库）；不是电脑上的文件是 nil
    func path(of item: Int64) throws -> (folder: String, name: String)? {
        try database.rows("SELECT folder, name FROM local_files JOIN items ON items.id = item_id WHERE item_id = ?", [.integer(item)])
            .first.flatMap { row in row[0].text.flatMap { folder in row[1].text.map { (folder, $0) } } }
    }

    func facts(of items: [Int64]) throws -> [Int64: Facts] {
        var found: [Int64: Facts] = [:]
        for start in stride(from: 0, to: items.count, by: 500) {
            let chunk = items[start ..< min(start + 500, items.count)]
            let marks = Array(repeating: "?", count: chunk.count).joined(separator: ",")
            for row in try database.rows("SELECT item_id, name, bytes, pages FROM local_files WHERE item_id IN (\(marks))", chunk.map { .integer($0) }) {
                guard let item = row[0].integer, let name = row[1].text, let bytes = row[2].integer else { continue }
                found[item] = Facts(name: name, bytes: bytes, pages: row[3].integer.map(Int.init))
            }
        }
        return found
    }
}
