import Foundation

/// 有外文的收藏和提示词，后台自己翻到哪了（核心库的 translate_jobs，待定第 274 张、提示词第 19 张）：一行是一条收藏或者一条提示词，翻完那一行留着，
/// 以后重新抓取又多出外文（新评论、改过的说明书）才认得出要接着翻。收藏、提示词彻底删掉时跟着没（外键）；在废纸篓里的、标了不给 AI 看的先不翻。
struct TranslateJobs {
    enum Target: Sendable, Hashable {
        case item(Int64), prompt(Int64)

        fileprivate var column: String {
            switch self {
            case .item: "item_id"
            case .prompt: "prompt_id"
            }
        }

        fileprivate var id: Int64 {
            switch self {
            case .item(let id), .prompt(let id): id
            }
        }
    }

    enum State: String, Sendable {
        /// 有外文没翻、也没排上：以前存的，关着、没选模型时存的
        case idle
        case queued, done, failed
    }

    struct Job: Sendable, Equatable {
        let id: Int64
        let target: Target
        /// 没翻成过几回
        let tries: Int
        let touched: Int64
    }

    struct Status: Sendable, Equatable {
        var state: State
        var letters: Int
        var problem: String?
    }

    struct Counts: Sendable, Equatable {
        /// 没排上的：收藏几条、提示词几条、一共多少个字母
        var items = 0, prompts = 0, letters = 0
        /// 排着的，其中补翻以前的几条；没翻成的几条
        var waiting = 0, filling = 0, failed = 0
    }

    let database: SQLite

    private static let from = """
        FROM translate_jobs AS job LEFT JOIN items ON items.id = job.item_id LEFT JOIN prompts ON prompts.id = job.prompt_id
        WHERE COALESCE(items.trashed_at, prompts.trashed_at) IS NULL AND COALESCE(items.withheld, prompts.withheld) = 0
        """

    func status(of target: Target) throws -> Status? {
        try database.rows("SELECT state, letters, problem FROM translate_jobs WHERE \(target.column) = ?", [.integer(target.id)]).first.flatMap { row in
            row[0].text.flatMap(State.init).map { Status(state: $0, letters: Int(row[1].integer ?? 0), problem: row[2].text) }
        }
    }

    /// 刚存下的、重新抓取过的，还有 letters 个字母没翻。没翻成的不动，等用户点。回这一下排上了没有
    func note(_ target: Target, letters: Int, queued: Bool, at time: Date) throws -> Bool {
        let state = queued ? State.queued : .idle, stamp = SQLite.Value.text(CoreDatabase.timestamp(time))
        guard let now = try status(of: target) else {
            guard letters > 0 else { return false }
            try database.execute("INSERT INTO translate_jobs (\(target.column), state, letters, asked_at) VALUES (?, ?, ?, ?)",
                                 [.integer(target.id), .text(state.rawValue), .integer(Int64(letters)), stamp])
            return queued
        }
        switch now.state {
        case .failed: return false
        case .queued: try set(target, "touched = touched + 1")
        case .idle: try set(target, "state = ?, letters = ?", [.text((letters > 0 ? State.idle : .done).rawValue), .integer(Int64(letters))])
        // 翻完时剩下的（评论太多、没翻的那些）不算又多出来的
        case .done where letters > now.letters:
            try set(target, "state = ?, rank = 0, letters = ?, asked_at = ?", [.text(state.rawValue), .integer(Int64(letters)), stamp])
            return queued
        case .done: return false
        }
        return false
    }

    /// 用户自己点了翻译、翻成了，还剩 letters 个字母：没翻成的那条接着把剩下的翻完
    func translated(_ target: Target, left letters: Int, queued: Bool) throws {
        guard let now = try status(of: target), now.state == .idle || now.state == .failed else { return }
        let next = letters == 0 ? State.done : now.state == .failed && queued ? .queued : now.state
        try set(target, "state = ?, letters = ?, tries = 0, again_at = NULL, problem = CASE WHEN ? THEN problem END",
                [.text(next.rawValue), .integer(Int64(letters)), .integer(next == .failed ? 1 : 0)])
    }

    /// 到时候了的下一个：新存的先，再是补翻的。skipped 是先跳过的那几行
    func next(at time: Date, besides skipped: [Int64]) throws -> Job? {
        try database.rows("""
            SELECT job.id, job.item_id, job.prompt_id, job.tries, job.touched \(Self.from)
              AND job.state = 'queued' AND (job.again_at IS NULL OR job.again_at <= ?)
              AND job.id NOT IN (SELECT value FROM json_each(?))
            ORDER BY job.rank, job.asked_at, job.id LIMIT 1
            """, [.text(CoreDatabase.timestamp(time)), .text("\(skipped)")]).first.flatMap { row in
            guard let id = row[0].integer, let target = row[1].integer.map(Target.item) ?? row[2].integer.map(Target.prompt) else { return nil }
            return Job(id: id, target: target, tries: Int(row[3].integer ?? 0), touched: row[4].integer ?? 0)
        }
    }

    /// 没翻成、等着自己再来的，最早什么时候
    func nextAt() throws -> Date? {
        try database.rows("SELECT MIN(job.again_at) \(Self.from) AND job.state = 'queued'")[0][0].text.flatMap(CoreDatabase.date(from:))
    }

    /// 翻完了，还剩 letters 个字母不翻。翻的那会儿又来了新的：还排着，再看一遍
    func finish(_ job: Job, left letters: Int) throws {
        try database.execute("""
            UPDATE translate_jobs SET state = CASE WHEN touched = ? THEN 'done' ELSE state END, letters = ?, tries = 0, again_at = NULL, problem = NULL
            WHERE id = ? AND state = 'queued'
            """, [.integer(job.touched), .integer(Int64(letters)), .integer(job.id)])
    }

    /// 没翻成。again 是什么时候自己再来；nil 等用户点
    func fail(_ job: Job, _ problem: String, again: Date?) throws {
        try database.execute("UPDATE translate_jobs SET state = ?, problem = ?, again_at = ?, tries = ? WHERE id = ? AND state = 'queued'",
                             [.text((again == nil ? State.failed : .queued).rawValue), .text(problem), .optional(again.map(CoreDatabase.timestamp)),
                              .integer(Int64(job.tries + 1)), .integer(job.id)])
    }

    /// 以前的都排上
    func fill(at time: Date) throws {
        try database.execute("UPDATE translate_jobs SET state = 'queued', rank = 1, asked_at = ? WHERE state = 'idle'", [.text(CoreDatabase.timestamp(time))])
    }

    /// 不补了：排着的以前那些放回去。all：新存的也放回去
    func rest(all: Bool) throws {
        try database.execute("""
            UPDATE translate_jobs SET state = 'idle', rank = 0, tries = 0, again_at = NULL, problem = NULL WHERE state = 'queued'\(all ? "" : " AND rank = 1")
            """)
    }

    /// 没翻成的、等着再试的都从头来，回哪几条收藏
    func retry() throws -> [Int64] {
        try database.rows("""
            UPDATE translate_jobs SET state = 'queued', tries = 0, again_at = NULL, problem = NULL
            WHERE state = 'failed' OR again_at IS NOT NULL RETURNING item_id
            """).compactMap { $0[0].integer }
    }

    func counts() throws -> Counts {
        let row = try database.rows("""
            SELECT COUNT(job.item_id) FILTER (WHERE job.state = 'idle'), COUNT(job.prompt_id) FILTER (WHERE job.state = 'idle'),
              COALESCE(SUM(job.letters) FILTER (WHERE job.state = 'idle'), 0), COUNT(*) FILTER (WHERE job.state = 'queued'),
              COUNT(*) FILTER (WHERE job.state = 'queued' AND job.rank = 1), COUNT(*) FILTER (WHERE job.state = 'failed') \(Self.from)
            """)[0].map { Int($0.integer ?? 0) }
        return Counts(items: row[0], prompts: row[1], letters: row[2], waiting: row[3], filling: row[4], failed: row[5])
    }

    /// 还没记下的收藏，新的在前：以前存的看一遍有没有外文（Library.scanForeign）
    func unseen(below id: Int64, before time: Date, not source: String, limit: Int) throws -> [Int64] {
        try database.rows("""
            SELECT id FROM items WHERE id < ? AND saved_at < ? AND source <> ? AND id NOT IN (SELECT item_id FROM translate_jobs WHERE item_id IS NOT NULL)
            ORDER BY id DESC LIMIT ?
            """, [.integer(id), .text(CoreDatabase.timestamp(time)), .text(source), .integer(Int64(limit))]).compactMap { $0[0].integer }
    }

    private func set(_ target: Target, _ changes: String, _ values: [SQLite.Value] = []) throws {
        try database.execute("UPDATE translate_jobs SET \(changes) WHERE \(target.column) = ?", values + [.integer(target.id)])
    }
}
