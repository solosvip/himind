import Foundation

/// 等着整理的收藏（核心库的 prompt_jobs，提示词第 01 张）：一条收藏一行，做完那一行留着，记得它整理过、整理出几条。
/// 收藏彻底删掉时跟着没（外键）；在废纸篓里的先不做。
struct PromptJobs {
    /// 先做谁
    enum Rank: Int64 {
        /// 用户点的
        case asked = 0
        /// 存进来自己认出来的
        case found = 1
        /// 从知识库那一栏挪过来的
        case moved = 2
    }

    struct Job: Sendable, Equatable {
        let item: Int64
        /// 没做成过几回
        let tries: Int
        /// 图片等到几点为止；还没叫它去下的是 nil
        let mediaUntil: Date?
        let progress: PromptRun.Progress?
    }

    enum State: String, Sendable { case queued, done, failed }

    /// 给窗口看的那一条的样子
    struct Status: Sendable, Equatable {
        var state: State
        var mediaUntil: Date?
        var problem: String?
        /// 没做成、过一会儿自己再来的
        var again: Date?
        var made: Int?
        var missed: Int?
        var none: String?
    }

    let database: SQLite

    /// 排上，从头来；早就排着的往前挪，问到一半的接着问
    func add(_ item: Int64, _ rank: Rank, at time: Date) throws {
        try database.execute("""
            INSERT INTO prompt_jobs (item_id, rank, state, asked_at) VALUES (?, ?, 'queued', ?)
            ON CONFLICT (item_id) DO UPDATE SET rank = MIN(rank, excluded.rank), asked_at = CASE state WHEN 'queued' THEN asked_at ELSE excluded.asked_at END,
              progress = CASE state WHEN 'done' THEN NULL ELSE progress END, state = 'queued', media_until = NULL, tries = 0, again_at = NULL, problem = NULL,
              made = NULL, missed = NULL, none = NULL
            """, [.integer(item), .integer(rank.rawValue), .text(CoreDatabase.timestamp(time))])
    }

    /// 存进来自己认出来的：排上。早就排着、整理过的不动，收藏没了的不排；回排上了没有
    func found(_ item: Int64, at time: Date) throws -> Bool { try enlist(item, .found, problem: nil, at: time) }

    /// 从知识库挪过来的：排上。还没选整理的模型的先记成没做成，选了和别的没成的一起从头来（retry）
    func moved(_ item: Int64, gathers: Bool, at time: Date) throws { _ = try enlist(item, .moved, problem: gathers ? nil : Self.unset, at: time) }

    /// 没给「整理提示词」选模型（窗口里也这么写）
    static let unset = "未选择整理提示词的模型"

    private func enlist(_ item: Int64, _ rank: Rank, problem: String?, at time: Date) throws -> Bool {
        try !database.rows("""
            INSERT INTO prompt_jobs (item_id, rank, state, asked_at, problem) SELECT id, ?, ?, ?, ? FROM items WHERE id = ? ON CONFLICT (item_id) DO NOTHING
            RETURNING item_id
            """, [.integer(rank.rawValue), .text((problem == nil ? State.queued : .failed).rawValue), .text(CoreDatabase.timestamp(time)), .optional(problem),
                  .integer(item)]).isEmpty
    }

    /// 排着、到时候了的，照先后
    func waiting(at time: Date) throws -> [Job] {
        try database.rows("""
            SELECT item_id, tries, media_until, progress FROM prompt_jobs JOIN items ON items.id = item_id
            WHERE state = 'queued' AND trashed_at IS NULL AND (again_at IS NULL OR again_at <= ?) ORDER BY rank, asked_at, item_id
            """, [.text(CoreDatabase.timestamp(time))]).compactMap { row in
            guard let item = row[0].integer else { return nil }
            return Job(item: item, tries: Int(row[1].integer ?? 0), mediaUntil: row[2].text.flatMap(CoreDatabase.date(from:)),
                       progress: row[3].text.flatMap { try? JSONDecoder().decode(PromptRun.Progress.self, from: Data($0.utf8)) })
        }
    }

    /// 还没做完的，后排上的在前；在废纸篓里的不算
    func unfinished() throws -> [Int64] {
        try database.rows("""
            SELECT item_id FROM prompt_jobs JOIN items ON items.id = item_id WHERE state != 'done' AND trashed_at IS NULL ORDER BY asked_at DESC, item_id DESC
            """).compactMap { $0[0].integer }
    }

    /// 没做成、等着自己再来的，最早什么时候
    func nextAt() throws -> Date? {
        try database.rows("SELECT MIN(again_at) FROM prompt_jobs JOIN items ON items.id = item_id WHERE state = 'queued' AND trashed_at IS NULL")[0][0].text
            .flatMap(CoreDatabase.date(from:))
    }

    func status(of item: Int64) throws -> Status? {
        let rows = try database.rows("SELECT state, media_until, problem, again_at, made, missed, none FROM prompt_jobs WHERE item_id = ?", [.integer(item)])
        guard let row = rows.first, let state = row[0].text.flatMap(State.init) else { return nil }
        return Status(state: state, mediaUntil: row[1].text.flatMap(CoreDatabase.date(from:)), problem: row[2].text,
                      again: row[3].text.flatMap(CoreDatabase.date(from:)), made: row[4].integer.map(Int.init), missed: row[5].integer.map(Int.init),
                      none: row[6].text)
    }

    /// 这条收藏排着、在等图
    func awaits(_ item: Int64) throws -> Bool {
        try !database.rows("SELECT 1 FROM prompt_jobs WHERE item_id = ? AND state = 'queued' AND media_until IS NOT NULL", [.integer(item)]).isEmpty
    }

    func awaitMedia(_ item: Int64, until: Date) throws {
        try database.execute("UPDATE prompt_jobs SET media_until = ? WHERE item_id = ?", [.text(CoreDatabase.timestamp(until)), .integer(item)])
    }

    func keep(_ item: Int64, _ progress: PromptRun.Progress) throws {
        try database.execute("UPDATE prompt_jobs SET progress = ? WHERE item_id = ?",
                             [.text(String(decoding: try JSONEncoder().encode(progress), as: UTF8.self)), .integer(item)])
    }

    func finish(_ item: Int64, made: Int, missed: Int, none: String?) throws {
        try database.execute("""
            UPDATE prompt_jobs SET state = 'done', progress = NULL, problem = NULL, again_at = NULL, made = ?, missed = ?, none = ?, matched = NULL
            WHERE item_id = ?
            """, [.integer(Int64(made)), .integer(Int64(missed)), .optional(none), .integer(item)])
    }

    // MARK: 配图（PromptMatcher）

    /// 整理好了、还没照这一版配过图的，后整理的在前；在废纸篓里的先放着
    func unmatched(before version: Int) throws -> [Int64] {
        try database.rows("""
            SELECT item_id FROM prompt_jobs JOIN items ON items.id = item_id
            WHERE state = 'done' AND trashed_at IS NULL AND (matched IS NULL OR matched < ?) ORDER BY asked_at DESC, item_id DESC
            """, [.integer(Int64(version))]).compactMap { $0[0].integer }
    }

    /// 又多了一张图：配过的当没配过；回这条收藏里有没有配过的
    func rematch(_ item: Int64) throws -> Bool {
        try !database.rows("UPDATE prompt_jobs SET matched = NULL WHERE item_id = ? AND state = 'done' AND matched IS NOT NULL RETURNING item_id",
                           [.integer(item)]).isEmpty
    }

    /// 配过了。配的时候又重新整理上了的不记
    func match(_ item: Int64, _ version: Int) throws {
        try database.execute("UPDATE prompt_jobs SET matched = ? WHERE item_id = ? AND state = 'done'", [.integer(Int64(version)), .integer(item)])
    }

    /// 没做成。again 是什么时候自己再来；nil 等用户再点。clean：问到一半的不接着用了
    func fail(_ job: Job, _ problem: String, again: Date?, clean: Bool) throws {
        let state = again == nil ? State.failed : .queued
        try database.execute("""
            UPDATE prompt_jobs SET state = ?, problem = ?, again_at = ?, tries = ?, progress = CASE WHEN ? THEN NULL ELSE progress END WHERE item_id = ?
            """, [.text(state.rawValue), .text(problem), .optional(again.map(CoreDatabase.timestamp)), .integer(Int64(job.tries + 1)),
                  .integer(clean ? 1 : 0), .integer(job.item)])
    }

    /// 没做成的都从头来，回哪几条
    func retry() throws -> [Int64] {
        let failed = try database.rows("SELECT item_id FROM prompt_jobs WHERE problem IS NOT NULL").compactMap { $0[0].integer }
        try database.execute("UPDATE prompt_jobs SET state = 'queued', problem = NULL, again_at = NULL, tries = 0 WHERE problem IS NOT NULL")
        return failed
    }

    /// 不用了：排着的、没成的都不留，做完的留着。从知识库挪过来的那几条不丢，等再选了模型
    func clear() throws -> [Int64] {
        let gone = try database.rows("SELECT item_id FROM prompt_jobs WHERE state != 'done'").compactMap { $0[0].integer }
        try database.execute("DELETE FROM prompt_jobs WHERE state != 'done' AND rank != ?", [.integer(Rank.moved.rawValue)])
        try database.execute("""
            UPDATE prompt_jobs SET state = 'failed', problem = ?, media_until = NULL, tries = 0, again_at = NULL, progress = NULL WHERE state != 'done'
            """, [.text(Self.unset)])
        return gone
    }
}
