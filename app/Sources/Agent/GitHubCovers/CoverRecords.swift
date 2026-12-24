import Foundation

/// 正在重做的封面（核心库的 github_covers 表，GitHub这条线第 09 张）：用户点了就排上，画好划掉；没画成的留着原因，等用户点重试或者收起来。
/// 画一张要花钱，所以走到哪一步都先记下：发出去了没有、拿没拿到任务号。后台重开以后照它接着等，不重新下单（CoverPainter）。
struct CoverRecords {
    struct Job: Sendable, Equatable {
        let item: Int64
        /// 上回发出去是什么时候、发给了哪个模型、接口给的任务号；还没发的是 nil
        let sent: Date?
        let model: String?
        let task: String?
    }

    struct Entry: Sendable, Equatable {
        let item: Int64
        let name: String
        let sent: Date?
        let problem: String?
    }

    let database: SQLite

    /// 排上。已经排着、正在画的不动它（连点两下也只花一回钱），没画成的从头来
    func add(_ item: Int64, at time: Date) throws {
        try database.execute("""
            INSERT INTO github_covers (item_id, asked_at) VALUES (?, ?)
            ON CONFLICT (item_id) DO UPDATE SET asked_at = excluded.asked_at, sent_at = NULL, model = NULL, task = NULL, problem = NULL
            WHERE problem IS NOT NULL
            """, [.integer(item), .text(CoreDatabase.timestamp(time))])
    }

    /// 下一个：发出去过的先接着等，再照先后。还没发、已经在废纸篓里的不画了，省下这一张的钱
    func next() throws -> Job? {
        try database.execute("""
            DELETE FROM github_covers WHERE sent_at IS NULL AND item_id IN (SELECT id FROM items WHERE trashed_at IS NOT NULL)
            """)
        return try database.rows("""
            SELECT item_id, sent_at, model, task FROM github_covers WHERE problem IS NULL ORDER BY sent_at IS NULL, asked_at, item_id LIMIT 1
            """).first.flatMap { row in
            row[0].integer.map { Job(item: $0, sent: row[1].text.flatMap(CoreDatabase.date(from:)), model: row[2].text, task: row[3].text) }
        }
    }

    func sent(_ item: Int64, to model: String, at time: Date) throws {
        try database.execute("UPDATE github_covers SET sent_at = ?, model = ? WHERE item_id = ?",
                             [.text(CoreDatabase.timestamp(time)), .text(model), .integer(item)])
    }

    func got(_ task: String, for item: Int64) throws {
        try database.execute("UPDATE github_covers SET task = ? WHERE item_id = ?", [.text(task), .integer(item)])
    }

    func fail(_ item: Int64, _ problem: String) throws {
        try database.execute("UPDATE github_covers SET problem = ? WHERE item_id = ?", [.text(problem), .integer(item)])
    }

    func remove(_ item: Int64) throws { try database.execute("DELETE FROM github_covers WHERE item_id = ?", [.integer(item)]) }
    /// 没画成的那句收起来；正在画的不动
    func dismiss(_ item: Int64) throws { try database.execute("DELETE FROM github_covers WHERE item_id = ? AND problem IS NOT NULL", [.integer(item)]) }

    /// 在画的、排着的、没画成的，照点的先后
    func all(_ item: Int64? = nil) throws -> [Entry] {
        try database.rows("""
            SELECT item_id, author_handle || '/' || lead, sent_at, problem FROM github_covers JOIN items ON id = item_id
            WHERE trashed_at IS NULL AND (?1 IS NULL OR item_id = ?1) ORDER BY asked_at, item_id
            """, [item.map { .integer($0) } ?? .null]).compactMap { row in
            row[0].integer.map { Entry(item: $0, name: row[1].text ?? "", sent: row[2].text.flatMap(CoreDatabase.date(from:)), problem: row[3].text) }
        }
    }
}
