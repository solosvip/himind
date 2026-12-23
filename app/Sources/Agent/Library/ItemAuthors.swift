import Foundation
import Shared

// 作者（AuthorAPI，第 1 段第 14 张工单）：按账号（items.author_id）合在一起数，不按名字——改了名、换了 @名字，旧的新的都算他的；
// 写的名字、@名字取最近存的那一条（items.author_handle、item_previews.author_name），不另存一份，免得两处对不上。
// 核心库的 authors 表只记按账号的那几样用户自己定的（现在只有置顶）。只存了链接、还不知道是谁的（author_id 是空的）不算作者。
// 拼音首字母照名字现算（NameSpelling，系统的转写），算过的记着，几千个作者每次都现算也只算新名字。
final class ItemAuthors {
    /// 用户那头能改正的问题：原话给用户看
    enum Problem: Error, Equatable {
        /// 这个来源里没有他存的了
        case missing

        var message: String { "此作者没有已保存的内容，可能已被删除" }
        var status: Int { 404 }
    }

    private let database: SQLite
    /// 名字 → 拼音首字母、分在哪个字母下
    private var spellings: [String: (initials: String, letter: String)] = [:]

    init(_ database: SQLite) {
        self.database = database
    }

    /// 一个来源的全部作者
    func all(source: String) throws -> [AuthorAPI.Author] {
        try authors(source: source, only: nil)
    }

    /// 一个作者和他最近存的那条的文件夹（资料卡照它的原始数据读简介）；这个来源里没有他存的是 nil
    func one(source: String, id: String) throws -> (author: AuthorAPI.Author, folder: String)? {
        guard !id.isEmpty, let author = try authors(source: source, only: id).first,
              let folder = try database.rows("SELECT folder FROM items WHERE source = ? AND author_id = ? AND trashed_at IS NULL ORDER BY saved_at DESC, id DESC LIMIT 1",
                                             [.text(source), .text(id)]).first?[0].text else { return nil }
        return (author, folder)
    }

    /// 置顶到侧栏、取消置顶；回改完的样子
    func pin(_ pin: AuthorAPI.Pin, at time: Date) throws -> AuthorAPI.Author {
        try database.transaction {
            guard try !database.rows("SELECT 1 FROM items WHERE source = ? AND author_id = ? LIMIT 1", [.text(pin.source), .text(pin.id)]).isEmpty else {
                throw Problem.missing
            }
            try database.execute("""
                INSERT INTO authors (source, author_id, pinned_at) VALUES (?, ?, ?)
                ON CONFLICT (source, author_id) DO UPDATE SET pinned_at = excluded.pinned_at
                """, [.text(pin.source), .text(pin.id), pin.pinned ? .text(CoreDatabase.timestamp(time)) : .null])
            guard let author = try authors(source: pin.source, only: pin.id).first else { throw Problem.missing }
            return author
        }
    }

    /// 各来源加起来一共几位作者（设置「统计」，统计页第 01 张）：废纸篓里的不算，作者编号是空的不算
    func count() throws -> Int {
        let sql = "SELECT COUNT(*) FROM (SELECT 1 FROM items WHERE author_id != '' AND trashed_at IS NULL GROUP BY source, author_id)"
        return Int(try database.rows(sql)[0][0].integer ?? 0)
    }

    /// 各来源里收藏最多的 limit 位（设置「统计」）：多的在前，一样多的最近存过的在前；废纸篓里的不算
    func top(_ limit: Int) throws -> [(source: String, author: AuthorAPI.Author)] {
        let sql = """
            WITH latest AS (
              SELECT source, author_id, COUNT(*) AS n, MAX(saved_at) AS last, author_handle AS handle, id
              FROM items WHERE author_id != '' AND trashed_at IS NULL GROUP BY source, author_id
              ORDER BY n DESC, last DESC LIMIT ?
            )
            SELECT latest.author_id, latest.n, latest.last, latest.handle, p.author_name, a.pinned_at, v.version, v.state, latest.source
            FROM latest
            LEFT JOIN item_previews p ON p.item_id = latest.id
            LEFT JOIN authors a ON a.source = latest.source AND a.author_id = latest.author_id
            LEFT JOIN avatars v ON v.source = latest.source AND v.author_id = latest.author_id
            ORDER BY latest.n DESC, latest.last DESC
            """
        return try database.rows(sql, [.integer(Int64(limit))]).compactMap { row in
            guard let source = row[8].text, let author = author(row, source: source) else { return nil }
            return (source, author)
        }
    }

    // MARK: - 读

    /// only：只要这一个
    private func authors(source: String, only: String?) throws -> [AuthorAPI.Author] {
        // 每人一行：几条、最近存的时间；同一行里的 @名字、编号是最近存的那条的（SQLite 里只有一个 MAX 时，别的栏取 MAX 那一行的）。
        // 废纸篓里的不算（第 15 张工单）：只剩废纸篓里的作者不列
        let sql = """
            WITH latest AS (
              SELECT author_id, COUNT(*) AS n, MAX(saved_at) AS last, author_handle AS handle, id
              FROM items WHERE source = ? AND author_id != '' AND trashed_at IS NULL\(only == nil ? "" : " AND author_id = ?") GROUP BY author_id
            )
            SELECT latest.author_id, latest.n, latest.last, latest.handle, p.author_name, a.pinned_at, v.version, v.state
            FROM latest
            LEFT JOIN item_previews p ON p.item_id = latest.id
            LEFT JOIN authors a ON a.source = ? AND a.author_id = latest.author_id
            LEFT JOIN avatars v ON v.source = ? AND v.author_id = latest.author_id
            """
        let values: [SQLite.Value] = [.text(source)] + (only.map { [.text($0)] } ?? []) + [.text(source), .text(source)]
        return try database.rows(sql, values).compactMap { author($0, source: source) }
    }

    /// 一行（作者编号、几条、最近存的时间、@名字、名字、置顶时间、头像版本、头像状态）写成一位作者；读不懂是 nil
    private func author(_ row: [SQLite.Value], source: String) -> AuthorAPI.Author? {
        guard let id = row[0].text, let count = row[1].integer, let last = row[2].text.flatMap(CoreDatabase.date(from:)),
              let handle = row[3].text else { return nil }
        let name = row[4].text.flatMap { $0.isEmpty ? nil : $0 } ?? handle
        let spelling = spelling(of: name)
        // 头像换好以后才有版本（ItemPreviews 一样）
        let avatar = row[7].text == "done" ? row[6].text.flatMap { ListImage(path: "/avatar/\(source)/\(id)", version: $0)?.string } : nil
        return AuthorAPI.Author(id: id, name: name, handle: handle, avatar: avatar, initials: spelling.initials, letter: spelling.letter,
                                count: Int(count), lastSaved: last, pinned: row[5].text != nil)
    }

    private func spelling(of name: String) -> (initials: String, letter: String) {
        if let known = spellings[name] { return known }
        let spelling = NameSpelling.spell(name)
        spellings[name] = spelling
        return spelling
    }
}
