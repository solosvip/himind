import Foundation

/// 等着认图里的字的收藏（核心库的 picture_jobs，图片文字第 01 张）：一条收藏一行，认完就没了；没认成的几张留着写为什么，等用户再点。
/// 收藏彻底删掉时跟着没（外键）；在废纸篓里的先不认。
struct PictureJobs {
    /// 认到哪了。图都按下载地址记：重新抓取时中间多一张图，后面几张会改名，地址不变
    struct Progress: Codable, Sendable, Equatable {
        /// 用户点的、还没认的
        var asked: [String] = []
        /// 用户点的、没认成的，和为什么
        var missed: [String: String] = [:]
        /// 自己认的那些里这一趟没认成的，过一会儿整条再来
        var skipped: [String] = []
        /// 这一趟新认好了几张
        var read = 0
        /// 整条重来过几回
        var tries = 0
    }

    struct Job: Sendable, Equatable {
        let item: Int64
        /// 新存的：没认过的都认；不是的只认用户点的
        var every: Bool
        /// 归类、找提示词等它到几点；不用等的是 nil
        var holds: Date?
        /// 什么时候接着认；只剩没认成的那几张是 nil
        var due: Date?
        var progress = Progress()
    }

    let database: SQLite

    /// 归类那一队里，正等着它认图的几条
    static let heldSQL = "SELECT item_id FROM picture_jobs WHERE holds_until > ?"

    func job(_ item: Int64) throws -> Job? {
        try rows("WHERE item_id = ?", [.integer(item)]).first
    }

    /// 到时候了的：用户点的先，别的照排上的先后；在废纸篓里的不认
    func waiting(at time: Date) throws -> [Job] {
        try rows("""
            JOIN items ON items.id = item_id WHERE due <= ? AND trashed_at IS NULL
            ORDER BY json_array_length(progress, '$.asked') = 0, queued_at, item_id
            """, [.text(CoreDatabase.timestamp(time))])
    }

    func nextDue() throws -> Date? {
        try database.rows("SELECT MIN(due) FROM picture_jobs JOIN items ON items.id = item_id WHERE trashed_at IS NULL")[0][0].text
            .flatMap(CoreDatabase.date(from:))
    }

    func save(_ job: Job, at time: Date) throws {
        try database.execute("""
            INSERT INTO picture_jobs (item_id, every, holds_until, due, progress, queued_at) SELECT id, ?, ?, ?, ?, ? FROM items WHERE id = ?
            ON CONFLICT (item_id) DO UPDATE SET every = excluded.every, holds_until = excluded.holds_until, due = excluded.due, progress = excluded.progress
            """, [.integer(job.every ? 1 : 0), .optional(job.holds.map(CoreDatabase.timestamp)), .optional(job.due.map(CoreDatabase.timestamp)),
                  .text(String(decoding: try JSONEncoder().encode(job.progress), as: UTF8.self)), .text(CoreDatabase.timestamp(time)), .integer(job.item)])
    }

    func remove(_ item: Int64) throws { try database.execute("DELETE FROM picture_jobs WHERE item_id = ?", [.integer(item)]) }

    private func rows(_ rest: String, _ values: [SQLite.Value]) throws -> [Job] {
        try database.rows("SELECT item_id, every, holds_until, due, progress FROM picture_jobs " + rest, values).compactMap { row in
            guard let item = row[0].integer else { return nil }
            return Job(item: item, every: row[1].integer == 1, holds: row[2].text.flatMap(CoreDatabase.date(from:)),
                       due: row[3].text.flatMap(CoreDatabase.date(from:)),
                       progress: try JSONDecoder().decode(Progress.self, from: Data((row[4].text ?? "{}").utf8)))
        }
    }
}
