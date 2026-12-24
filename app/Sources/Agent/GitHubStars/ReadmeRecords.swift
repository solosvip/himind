import Foundation

/// 还没有说明书的 GitHub 项目（核心库的 github_readmes 表，GitHub这条线第 06 张）：从 HiGitHub 搬来的只有介绍，说明书后台一个个去取，取到划掉。
/// problem 写着为什么取不到（项目不在了），等用户点「重试」；空着的排着。收藏彻底删掉时跟着没（外键），在废纸篓里的先不取。
struct ReadmeRecords {
    let database: SQLite

    func add(_ item: Int64) throws { try database.execute("INSERT OR IGNORE INTO github_readmes (item_id) VALUES (?)", [.integer(item)]) }

    func remove(_ item: Int64) throws { try database.execute("DELETE FROM github_readmes WHERE item_id = ?", [.integer(item)]) }

    func fail(_ item: Int64, _ problem: String) throws {
        try database.execute("UPDATE github_readmes SET problem = ? WHERE item_id = ?", [.text(problem), .integer(item)])
    }

    func retry() throws { try database.execute("UPDATE github_readmes SET problem = NULL") }

    /// 墙上最前面的先取；item 是只看这一个（用户点开了它）
    func next(_ item: Int64? = nil) throws -> (item: Int64, url: String)? {
        try database.rows("""
            SELECT id, url FROM items JOIN github_readmes ON item_id = id WHERE trashed_at IS NULL AND problem IS NULL AND (?1 IS NULL OR id = ?1)
            ORDER BY saved_at DESC, id DESC LIMIT 1
            """, [item.map(SQLite.Value.integer) ?? .null]).first.flatMap { row in
            guard let id = row[0].integer, let url = row[1].text else { return nil }
            return (id, url)
        }
    }

    /// 这一个还没有说明书：为什么取不到，还排着的是空的；有了、不是搬来的是 nil
    func state(of item: Int64) throws -> String? {
        try database.rows("SELECT problem FROM github_readmes WHERE item_id = ?", [.integer(item)]).first.map { $0[0].text ?? "" }
    }

    /// 还排着几个、取不到的几个
    func counts() throws -> (left: Int, missing: Int) {
        let row = try database.rows("""
            SELECT COUNT(*) FILTER (WHERE problem IS NULL), COUNT(problem) FROM github_readmes JOIN items ON id = item_id WHERE trashed_at IS NULL
            """)[0]
        return (Int(row[0].integer ?? 0), Int(row[1].integer ?? 0))
    }
}
