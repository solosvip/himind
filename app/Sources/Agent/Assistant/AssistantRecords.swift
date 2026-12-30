import Foundation
import Shared

/// 和助手说过的话（核心库的 assistant_talks、assistant_lines、assistant_rounds，docs/adr/0029）：一段对话、里面一句句、每句问了 AI 几回。
/// AI 那边的会话随时会没，接着说全照这里。原话一句不删；更早的压成要点以后，要点管到哪一句记在那段对话上（through）。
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
        let askedAt: Date
        var state: State
        var answer: String
        var problem: String?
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
        guard let talk = try current() else { throw SQLite.Failure(description: "新开的对话没有存上") }
        return talk
    }

    func close(at time: Date) throws {
        try database.execute("UPDATE assistant_talks SET closed_at = ? WHERE closed_at IS NULL", [Self.stamp(time)])
    }

    func setGist(_ gist: String, through line: Int64, of talk: Int64) throws {
        try database.execute("UPDATE assistant_talks SET gist = ?, gist_through = ? WHERE id = ? AND gist_through < ?",
                             [.text(gist), .integer(line), .integer(talk), .integer(line)])
    }

    /// 一段对话里的几句，从早到晚；after 是只要那一句以后的
    func lines(of talk: Int64, after: Int64 = 0) throws -> [Line] {
        try lines("talk_id = ? AND id > ? ORDER BY id", [.integer(talk), .integer(after)])
    }

    func line(_ id: Int64) throws -> Line? { try lines("id = ?", [.integer(id)]).first }

    private func lines(_ which: String, _ values: [SQLite.Value]) throws -> [Line] {
        let columns = "id, talk_id, said, asked_at, state, answer, problem"
        return try database.rows("SELECT \(columns) FROM assistant_lines WHERE \(which)", values).compactMap { row in
            guard let id = row[0].integer, let talk = row[1].integer, let state = row[4].text.flatMap(State.init) else { return nil }
            return Line(id: id, talk: talk, said: row[2].text ?? "", askedAt: row[3].text.flatMap(CoreDatabase.date) ?? .distantPast,
                        state: state, answer: row[5].text ?? "", problem: row[6].text)
        }
    }

    /// 用户说了一句。还记着「正在答」的是上回答到一半 himind 关了的：改成停下
    func add(_ said: String, to talk: Int64, at time: Date) throws -> Line {
        try database.execute("UPDATE assistant_lines SET state = 'stopped', ended_at = ? WHERE state = 'running'", [Self.stamp(time)])
        try database.execute("INSERT INTO assistant_lines (talk_id, said, asked_at, state) VALUES (?, ?, ?, 'running')",
                             [.integer(talk), .text(said), Self.stamp(time)])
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
        try database.execute("""
            INSERT INTO assistant_rounds (talk_id, line_id, model, asked_at, sent, got, milliseconds, cost, problem) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [.integer(talk), round.line.map(SQLite.Value.integer) ?? .null, .text(round.model), Self.stamp(time), .integer(Int64(round.sent)),
                  .integer(Int64(round.got)), .integer(Int64(round.milliseconds)), round.cost.map(SQLite.Value.integer) ?? .null, .optional(round.problem)])
    }

    private static func stamp(_ time: Date) -> SQLite.Value { .text(CoreDatabase.timestamp(time)) }
}
