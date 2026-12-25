import Foundation

/// 重新整理要轮到的 GitHub 项目（核心库的 github_reworks 表，GitHub这条线第 16 张）：一趟一份名单，收起来时整份删掉；后台重开照它接着来。
/// 整理好、还没换上的那一份写在 answer 里（Library+Rework 的 Reworked）。收藏彻底删掉时跟着没（外键）；在废纸篓里的不算在内，放回来又算。
struct ReworkRecords {
    enum State: String {
        case waiting
        /// 整理好了，等着换上
        case ready
        /// 换上了
        case put
        case failed
    }

    struct Row: Sendable, Equatable {
        let item: Int64
        let sample: Bool
        let state: State
        let answer: String?
        let problem: String?
    }

    /// 能整理的一个：放在哪个分类（没有是 nil），样本照它挑得匀一些
    struct Candidate: Sendable {
        let item: Int64
        let folder: String
        let category: Int64?
    }

    let database: SQLite

    /// 墙上靠前的在前。资料没取全、说明书还在下、介绍正排着写的不算
    func candidates() throws -> [Candidate] {
        try database.rows("""
            SELECT id, folder, (SELECT MIN(category_id) FROM item_categories WHERE item_id = items.id) FROM items
            WHERE source = 'github' AND trashed_at IS NULL AND needs_completion = 0
              AND id NOT IN (SELECT item_id FROM github_readmes WHERE problem IS NULL) AND id NOT IN (SELECT item_id FROM github_intros WHERE problem IS NULL)
            ORDER BY saved_at DESC, id DESC
            """).compactMap { row in
            guard let item = row[0].integer, let folder = row[1].text, !folder.isEmpty else { return nil }
            return Candidate(item: item, folder: folder, category: row[2].integer)
        }
    }

    /// 换成这一份名单，照给的先后；前 samples 个是样本
    func start(_ items: [Int64], samples: Int) throws {
        try clear()
        for (position, item) in items.enumerated() {
            try database.execute("INSERT INTO github_reworks (item_id, position, sample, state) VALUES (?, ?, ?, 'waiting')",
                                 [.integer(item), .integer(Int64(position)), .integer(position < samples ? 1 : 0)])
        }
    }

    func clear() throws { try database.execute("DELETE FROM github_reworks") }

    func all() throws -> [Row] { try rows("") }
    func one(_ item: Int64) throws -> Row? { try rows("AND item_id = \(item)").first }
    /// 这个样子的头一个；samples 是只在样本里找
    func first(_ state: State, samples: Bool) throws -> Row? { try rows("AND state = '\(state.rawValue)'\(samples ? " AND sample = 1" : "")", limit: 1).first }

    func set(_ item: Int64, _ state: State, answer: String? = nil, problem: String? = nil) throws {
        try database.execute("UPDATE github_reworks SET state = ?, answer = ?, problem = ? WHERE item_id = ?",
                             [.text(state.rawValue), answer.map(SQLite.Value.text) ?? .null, problem.map(SQLite.Value.text) ?? .null, .integer(item)])
    }

    /// 这一趟里不要它了
    func drop(_ item: Int64) throws { try database.execute("DELETE FROM github_reworks WHERE item_id = ?", [.integer(item)]) }

    private func rows(_ filter: String, limit: Int = -1) throws -> [Row] {
        try database.rows("""
            SELECT item_id, sample, state, answer, problem FROM github_reworks JOIN items ON id = item_id WHERE trashed_at IS NULL \(filter)
            ORDER BY position LIMIT \(limit)
            """).compactMap { row in
            guard let item = row[0].integer, let state = row[2].text.flatMap(State.init(rawValue:)) else { return nil }
            return Row(item: item, sample: row[1].integer == 1, state: state, answer: row[3].text, problem: row[4].text)
        }
    }
}
