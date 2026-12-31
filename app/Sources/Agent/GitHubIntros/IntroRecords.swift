import Foundation

/// 等着 AI 写介绍的 GitHub 项目（核心库的 github_intros 表，GitHub这条线第 08 张）：写好划掉，后台重开接着写。
/// 收藏彻底删掉时跟着没（外键）；在废纸篓里的、说明书还没取到的先不写。
struct IntroRecords {
    /// 先写谁
    enum Rank: Int64 {
        /// 用户点了要写的
        case asked = 0
        /// 新收的
        case new = 1
        /// 补写以前存的
        case fill = 2
    }

    struct Job: Sendable, Equatable {
        let item: Int64
        let rank: Int64
        /// 没写成过几回
        let tries: Int
    }

    let database: SQLite

    private static let from = "FROM github_intros JOIN items ON id = item_id WHERE trashed_at IS NULL"
    /// 没写成、不再自己试的：写着原因、没写下回什么时候
    private static let failed = "(problem IS NOT NULL AND again_at IS NULL)"
    private static let ready = "NOT EXISTS (SELECT 1 FROM github_readmes WHERE github_readmes.item_id = items.id AND github_readmes.problem IS NULL)"

    /// 排上；早就排着的往前挪，没写成过的从头来
    func add(_ item: Int64, _ rank: Rank) throws {
        try database.execute("""
            INSERT INTO github_intros (item_id, rank, tries) VALUES (?, ?, 0)
            ON CONFLICT (item_id) DO UPDATE SET rank = MIN(rank, excluded.rank), tries = 0, again_at = NULL, problem = NULL
            """, [.integer(item), .integer(rank.rawValue)])
    }

    func remove(_ item: Int64) throws { try database.execute("DELETE FROM github_intros WHERE item_id = ?", [.integer(item)]) }
    /// 不补了：没写成的那些也不留
    func stopFilling() throws { try database.execute("DELETE FROM github_intros WHERE rank = ?", [.integer(Rank.fill.rawValue)]) }
    func clear() throws { try database.execute("DELETE FROM github_intros") }

    /// 到时候了的下一个：用户点的、新收的、补写的；一样的墙上靠前的先写
    func next(at time: Date, besides skipped: [Int64] = []) throws -> Job? {
        try database.rows("""
            SELECT item_id, rank, tries \(Self.from) AND \(Self.ready) AND (problem IS NULL OR again_at <= ?)
              AND item_id NOT IN (SELECT value FROM json_each(?))
            ORDER BY rank, saved_at DESC, id DESC LIMIT 1
            """, [.text(CoreDatabase.timestamp(time)), .text("\(skipped)")]).first.flatMap { row in
            guard let item = row[0].integer, let rank = row[1].integer else { return nil }
            return Job(item: item, rank: rank, tries: Int(row[2].integer ?? 0))
        }
    }

    /// 最早的一个什么时候再试；没有在等的是 nil。说明书又在下的不算：到了时候也写不了，算上会一直空转（下好了有铃响）
    func nextAt() throws -> Date? {
        try database.rows("SELECT MIN(again_at) \(Self.from) AND \(Self.ready)")[0][0].text.flatMap(CoreDatabase.date(from:))
    }

    /// 没写成。again 是什么时候自己再来；nil 等用户点重试
    func fail(_ job: Job, _ problem: String, again: Date?) throws {
        try database.execute("UPDATE github_intros SET problem = ?, again_at = ?, tries = ? WHERE item_id = ?",
                             [.text(problem), again.map { .text(CoreDatabase.timestamp($0)) } ?? .null, .integer(Int64(job.tries + 1)), .integer(job.item)])
    }

    /// 没写成的都从头来，回哪几条
    func retry() throws -> [Int64] {
        let failed = try database.rows("SELECT item_id FROM github_intros WHERE problem IS NOT NULL").compactMap { $0[0].integer }
        try database.execute("UPDATE github_intros SET problem = NULL, again_at = NULL, tries = 0")
        return failed
    }

    /// 这一个排着没有：为什么没写成，还在排的是空的；没排是 nil。过一会儿自己再试的算还在排
    func state(of item: Int64) throws -> String? {
        try database.rows("SELECT problem, again_at FROM github_intros WHERE item_id = ?", [.integer(item)]).first
            .map { $0[1].text == nil ? $0[0].text ?? "" : "" }
    }

    /// 排着的每一个写到哪了，说法和 state 一样
    func states() throws -> [Int64: String] {
        try database.rows("SELECT item_id, problem, again_at FROM github_intros").reduce(into: [:]) { found, row in
            if let item = row[0].integer { found[item] = row[2].text == nil ? row[1].text ?? "" : "" }
        }
    }

    /// 排着几个、其中补写的几个、没写成的几个
    func counts() throws -> (waiting: Int, filling: Int, failed: Int) {
        let row = try database.rows("""
            SELECT COUNT(*) FILTER (WHERE NOT \(Self.failed)), COUNT(*) FILTER (WHERE NOT \(Self.failed) AND rank = \(Rank.fill.rawValue)),
              COUNT(*) FILTER (WHERE \(Self.failed)) \(Self.from)
            """)[0]
        return (Int(row[0].integer ?? 0), Int(row[1].integer ?? 0), Int(row[2].integer ?? 0))
    }

    /// 还没排上的 GitHub 项目和各自的文件夹，墙上靠前的在前；有没有介绍要看文件夹里
    func others() throws -> [(item: Int64, folder: String)] {
        try database.rows("""
            SELECT id, folder FROM items WHERE source = 'github' AND trashed_at IS NULL AND id NOT IN (SELECT item_id FROM github_intros)
            ORDER BY saved_at DESC, id DESC
            """).compactMap { row in
            guard let item = row[0].integer, let folder = row[1].text else { return nil }
            return (item, folder)
        }
    }
}
