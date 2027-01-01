import Foundation
import Shared

/// 和助手说过的话（核心库的 assistant_talks、assistant_lines、assistant_rounds，docs/adr/0029）：一段聊天、里面一句句、每句问了 AI 几回。
/// AI 那边的会话随时会没，接着说全照这里。原话一句不删；更早的压成要点以后，要点管到哪一句记在那段聊天上（through）。
struct AssistantRecords {
    typealias State = AssistantAPI.Line.State

    struct Talk: Sendable, Equatable {
        let id: Int64
        /// 更早那些话的要点；还没压过是 nil
        var gist: String?
        /// 要点管到哪一句（那一句也算在里面）
        var through: Int64 = 0
    }

    struct Line: Sendable, Equatable {
        let id: Int64, talk: Int64
        let said: String
        /// 说的时候正看着什么，写成一句话
        let place: String?
        let askedAt: Date
        var state: State
        var answer: String
        var problem: String?
        /// 指着一批改动里的几处各写的一句
        var notes: [EditNote] = []
    }

    /// 问了 AI 一回
    struct Round: Sendable, Equatable {
        /// 为哪一句问的；nil 是把更早的话压成要点
        var line: Int64?
        var model: String
        /// 发了、收了各多少字
        var sent: Int, got: Int
        var milliseconds: Int
        /// 接口报的钱，一美元的百万分之几；没报的 nil
        var cost: Int64?
        var problem: String?
        /// 它回的是单子（不是答用户的话）：原样留着
        var said: String?
        /// 交过去的材料怎么来的
        var did: [AssistantHands.Did] = []
    }

    let database: SQLite

    /// 现在这段：没点过「新对话」的那一段
    func current() throws -> Talk? { try talks("closed_at IS NULL", []).first }

    func talk(_ id: Int64) throws -> Talk? { try talks("id = ?", [.integer(id)]).first }

    private func talks(_ which: String, _ values: [SQLite.Value]) throws -> [Talk] {
        try database.rows("SELECT id, gist, gist_through FROM assistant_talks WHERE \(which)", values).compactMap { row in
            row[0].integer.map { Talk(id: $0, gist: row[1].text, through: row[2].integer ?? 0) }
        }
    }

    func begin(at time: Date) throws -> Talk {
        try database.execute("INSERT INTO assistant_talks (began_at) VALUES (?)", [Self.stamp(time)])
        guard let talk = try current() else { throw SQLite.Failure(description: "新开的聊天没有存上") }
        return talk
    }

    func close(at time: Date) throws {
        try database.execute("UPDATE assistant_talks SET closed_at = ? WHERE closed_at IS NULL", [Self.stamp(time)])
    }

    /// 收起来的，最近说过的在前
    func closed(most: Int, opener: Int) throws -> [AssistantAPI.Closed] {
        try database.rows("""
            SELECT talk.id, substr((SELECT COALESCE(NULLIF(said, ''), json_extract(notes, '$[0].text')) FROM assistant_lines
                WHERE talk_id = talk.id ORDER BY id LIMIT 1), 1, ?) AS said,
              (SELECT asked_at FROM assistant_lines WHERE talk_id = talk.id ORDER BY id DESC LIMIT 1) AS last
            FROM assistant_talks AS talk WHERE talk.closed_at IS NOT NULL AND said IS NOT NULL ORDER BY last DESC, talk.id DESC LIMIT ?
            """, [.integer(Int64(opener)), .integer(Int64(most))]).compactMap { row in
            guard let id = row[0].integer, let said = row[1].text, let at = row[2].text.flatMap(CoreDatabase.date) else { return nil }
            return .init(id: id, said: said, at: at)
        }
    }

    /// 接着收起来的那段说：现在这段收着
    func reopen(_ id: Int64, at time: Date) throws {
        try close(at: time)
        try database.execute("UPDATE assistant_talks SET closed_at = NULL WHERE id = ?", [.integer(id)])
    }

    func setGist(_ gist: String, through line: Int64, of talk: Int64) throws {
        try database.execute("UPDATE assistant_talks SET gist = ?, gist_through = ? WHERE id = ? AND gist_through < ?",
                             [.text(gist), .integer(line), .integer(talk), .integer(line)])
    }

    /// 一段聊天里的几句，从早到晚；after 是只要那一句以后的
    func lines(of talk: Int64, after: Int64 = 0) throws -> [Line] {
        try lines("talk_id = ? AND id > ? ORDER BY id", [.integer(talk), .integer(after)])
    }

    func line(_ id: Int64) throws -> Line? { try lines("id = ?", [.integer(id)]).first }

    private func lines(_ which: String, _ values: [SQLite.Value]) throws -> [Line] {
        let columns = "id, talk_id, said, asked_at, state, answer, problem, place, notes"
        return try database.rows("SELECT \(columns) FROM assistant_lines WHERE \(which)", values).compactMap { row in
            guard let id = row[0].integer, let talk = row[1].integer, let state = row[4].text.flatMap(State.init) else { return nil }
            return Line(id: id, talk: talk, said: row[2].text ?? "", place: row[7].text, askedAt: row[3].text.flatMap(CoreDatabase.date) ?? .distantPast,
                        state: state, answer: row[5].text ?? "", problem: row[6].text, notes: KnowledgeStore.read([EditNote].self, row[8]) ?? [])
        }
    }

    /// 用户说了一句。还记着「正在答」的是上回答到一半 himind 关了的：改成停下
    func add(_ said: String, place: String?, notes: [EditNote] = [], to talk: Int64, at time: Date) throws -> Line {
        try database.execute("UPDATE assistant_lines SET state = 'stopped', ended_at = ? WHERE state = 'running'", [Self.stamp(time)])
        try database.execute("INSERT INTO assistant_lines (talk_id, said, place, notes, asked_at, state) VALUES (?, ?, ?, ?, ?, 'running')",
                             [.integer(talk), .text(said), .optional(place), notes.isEmpty ? .null : try KnowledgeStore.json(notes), Self.stamp(time)])
        guard let line = try lines("talk_id = ? ORDER BY id DESC LIMIT 1", [.integer(talk)]).first else {
            throw SQLite.Failure(description: "说的话没有存上")
        }
        return line
    }

    func end(_ line: Int64, _ state: State, answer: String, problem: String?, at time: Date) throws {
        try database.execute("UPDATE assistant_lines SET state = ?, answer = ?, problem = ?, ended_at = ? WHERE id = ?",
                             [.text(state.rawValue), .text(answer), .optional(problem), Self.stamp(time), .integer(line)])
    }

    func note(_ round: Round, in talk: Int64, at time: Date) throws {
        let did = round.did.isEmpty ? nil : String(decoding: try JSONEncoder().encode(round.did), as: UTF8.self)
        try database.execute("""
            INSERT INTO assistant_rounds (talk_id, line_id, model, asked_at, sent, got, milliseconds, cost, problem, said, did)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [.integer(talk), round.line.map(SQLite.Value.integer) ?? .null, .text(round.model), Self.stamp(time), .integer(Int64(round.sent)),
                  .integer(Int64(round.got)), .integer(Int64(round.milliseconds)), round.cost.map(SQLite.Value.integer) ?? .null, .optional(round.problem),
                  .optional(round.said), .optional(did)])
    }

    /// 答这几句的时候读过、列出来过哪几样：读过的、写报告用到的、改过的在前
    func seen(for lines: [Int64]) throws -> [Int64: [AssistantHands.Seen]] {
        guard !lines.isEmpty else { return [:] }
        let marks = Array(repeating: "?", count: lines.count).joined(separator: ", ")
        var read: [Int64: [AssistantHands.Seen]] = [:], listed = read
        for row in try database.rows("SELECT line_id, did FROM assistant_rounds WHERE did IS NOT NULL AND line_id IN (\(marks)) ORDER BY id",
                                     lines.map { .integer($0) }) {
            guard let line = row[0].integer, let did = row[1].text else { continue }
            for one in (try? JSONDecoder().decode([AssistantHands.Did].self, from: Data(did.utf8))) ?? [] {
                if [.read, .write, .change, .sort, .page].contains(one.kind) {
                    read[line, default: []] += one.seen
                } else {
                    listed[line, default: []] += one.seen
                }
            }
        }
        return Dictionary(uniqueKeysWithValues: lines.map { line in
            var had: Set<String> = []
            return (line, ((read[line] ?? []) + (listed[line] ?? [])).filter { had.insert($0.key).inserted })
        })
    }

    private static func stamp(_ time: Date) -> SQLite.Value { .text(CoreDatabase.timestamp(time)) }
}
