import Foundation

// 拆的队伍在核心库里那张表（知识库第 02 张）：kb_jobs，一条收藏一行，照 position 一件一件做。
// 状态：queued 排着、running 在做、done 做完了、failed 没拆成、canceled 停下了；后台重开时在做的改回排着。
// 排着的那几种等法：waits 有、until 没有是在等材料（视频转文字、下载），让后面的先做；until 有是模型忙、连不上，整队等到那时。
struct ExtractRecords {
    enum State: String, Sendable {
        case queued, running, done, failed, canceled
    }

    enum Stage: String, Sendable {
        /// 在认图里的字
        case reading
        case splitting
    }

    struct Job: Equatable, Sendable {
        let id: Int64
        let item: Int64
        var state: State = .queued
        /// 还没拆的方向，头一个是手上这一个
        var todo: [String]
        var stage: Stage?
        var report: ExtractReport
        var why: String?
        var waits: String?
        var until: Date?
        var position: Int64
        var updatedAt: Date

        /// 对外的号
        var name: String { Self.name(id) }

        /// 在做，或者排着、随时能做：不等材料，也不等模型
        var active: Bool { state == .running || (state == .queued && waits == nil && until == nil) }

        static func name(_ id: Int64) -> String { "j" + String(format: "%010lld", id) }

        static func id(_ name: String) -> Int64? { name.hasPrefix("j") ? Int64(name.dropFirst()) : nil }
    }

    /// 做完、没成、停下的，列表里最多给几件
    static let recent = 50

    private let database: SQLite

    init(_ database: SQLite) { self.database = database }

    private static let columns = "id, item, state, todo, stage, report, why, waits, until, position, updated_at"

    private func jobs(_ tail: String, _ values: [SQLite.Value] = []) throws -> [Job] {
        try database.rows("SELECT \(Self.columns) FROM kb_jobs \(tail)", values).compactMap { row in
            guard let id = row[0].integer, let item = row[1].integer, let state = row[2].text.flatMap(State.init(rawValue:)) else { return nil }
            return Job(id: id, item: item, state: state, todo: Self.read(row[3].text) ?? [], stage: row[4].text.flatMap(Stage.init(rawValue:)),
                       report: Self.read(row[5].text) ?? ExtractReport(), why: row[6].text, waits: row[7].text,
                       until: row[8].text.flatMap(CoreDatabase.date(from:)), position: row[9].integer ?? 0,
                       updatedAt: row[10].text.flatMap(CoreDatabase.date(from:)) ?? .distantPast)
        }
    }

    private static func read<T: Decodable>(_ text: String?) -> T? {
        text.flatMap { try? JSONDecoder().decode(T.self, from: Data($0.utf8)) }
    }

    private static func write(_ value: some Encodable) throws -> SQLite.Value {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return .text(String(decoding: try encoder.encode(value), as: UTF8.self))
    }

    /// 这一条收藏拆的时候要的几样（推文的标题是正文第一行）；收藏没了是 nil
    func item(_ id: Int64) throws -> (key: String, title: String, folder: String, trashed: Bool)? {
        guard let row = try database.rows("""
            SELECT source, source_id, COALESCE(lead_translated, lead), folder, trashed_at IS NOT NULL FROM items WHERE id = ?
            """, [.integer(id)]).first, let source = row[0].text, let platform = row[1].text else { return nil }
        return (source + "/" + platform, KnowledgeStore.title(row[2].text ?? ""), row[3].text ?? "", row[4].integer == 1)
    }

    /// 还有文件排着没下完
    func downloading(_ item: Int64) throws -> Bool {
        try !database.rows("SELECT 1 FROM files WHERE item_id = ? AND state = 'pending' LIMIT 1", [.integer(item)]).isEmpty
    }

    func job(_ id: Int64) throws -> Job? { try jobs("WHERE id = ?", [.integer(id)]).first }

    func job(item: Int64) throws -> Job? { try jobs("WHERE item = ?", [.integer(item)]).first }

    /// 排着和在做的，照做的先后
    func open() throws -> [Job] { try jobs("WHERE state IN ('queued', 'running') ORDER BY position, id") }

    /// 有没有在做的、随时能做的（照 Job.active）
    func working() throws -> Bool {
        try !database.rows("SELECT 1 FROM kb_jobs WHERE state = 'running' OR (state = 'queued' AND waits IS NULL AND until IS NULL) LIMIT 1").isEmpty
    }

    /// 没做完的全给，加上最近做完的几件
    func listed() throws -> [Job] {
        try open() + jobs("WHERE state NOT IN ('queued', 'running') ORDER BY updated_at DESC, id DESC LIMIT \(Self.recent)")
    }

    private func last() throws -> Int64 { try database.rows("SELECT COALESCE(MAX(position), 0) FROM kb_jobs")[0][0].integer ?? 0 }

    /// 排进去。同一条还排着、在做：新的方向并进去，不另排；做完、停下了的：那一行换成新的一件
    func add(item: Int64, directions: [String], at: Date) throws -> Job {
        try database.transaction {
            if var job = try job(item: item), job.state == .queued || job.state == .running {
                for direction in directions where !job.report.directions.contains(direction) {
                    job.report.directions.append(direction)
                    job.todo.append(direction)
                }
                job.updatedAt = at
                try save(job)
                return job
            }
            try database.execute("DELETE FROM kb_jobs WHERE item = ?", [.integer(item)])
            var report = ExtractReport()
            report.directions = directions
            report.since = try database.rows("SELECT COALESCE(MAX(seq), 0) FROM kb_turns")[0][0].integer
            try database.execute("INSERT INTO kb_jobs (item, state, todo, report, position, updated_at) VALUES (?, 'queued', ?, ?, ?, ?)",
                                 [.integer(item), try Self.write(directions), try Self.write(report), .integer(try last() + 1),
                                  .text(CoreDatabase.timestamp(at))])
            return try job(item: item)!
        }
    }

    func save(_ job: Job) throws {
        func text(_ value: String?) -> SQLite.Value { value.map(SQLite.Value.text) ?? .null }
        try database.execute("""
            UPDATE kb_jobs SET state = ?, todo = ?, stage = ?, report = ?, why = ?, waits = ?, until = ?, position = ?, updated_at = ? WHERE id = ?
            """, [.text(job.state.rawValue), try Self.write(job.todo), text(job.stage?.rawValue), try Self.write(job.report), text(job.why),
                  text(job.waits), text(job.until.map(CoreDatabase.timestamp)), .integer(job.position), .text(CoreDatabase.timestamp(job.updatedAt)),
                  .integer(job.id)])
    }

    /// 重来：排到最后
    func requeue(_ job: inout Job, at: Date) throws {
        (job.state, job.stage, job.why, job.waits, job.until) = (.queued, nil, nil, nil, nil)
        job.position = try last() + 1
        job.updatedAt = at
        try save(job)
    }

    /// 后台重开：上回在做的改回排着，手上那一个方向重问
    func resume() throws {
        try database.execute("UPDATE kb_jobs SET state = 'queued', stage = NULL WHERE state = 'running'")
    }
}
