import Foundation

/// GitHub 首页从核心库里查的（GitHub这条线第 11 张）：有哪些项目、哪几个是刚收进来的。
struct ProjectHomeRecords {
    let database: SQLite

    /// 不在废纸篓里的 GitHub 项目，墙上靠前的在前。fresh：编号比 after 大，又不是以前点过星一大批存进来的、早就自己存过的
    func projects(after: Int64) throws -> [(id: Int64, folder: String, fresh: Bool)] {
        try database.rows("""
            SELECT id, folder, id > ?1 AND NOT EXISTS (SELECT 1 FROM github_stars WHERE repo_id = items.source_id AND (old = 1 OR state <> 'got'))
            FROM items WHERE source = 'github' AND trashed_at IS NULL ORDER BY saved_at DESC, id DESC
            """, [.integer(after)]).compactMap { row in
            guard let id = row[0].integer, let folder = row[1].text else { return nil }
            return (id, folder, row[2].integer == 1)
        }
    }

    /// 最新存的那一条的编号；一条都没有是 0
    func newest() throws -> Int64 { try database.rows("SELECT COALESCE(MAX(id), 0) FROM items").first?[0].integer ?? 0 }
}
