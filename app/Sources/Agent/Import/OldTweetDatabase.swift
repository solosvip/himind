import Foundation

// 旧的推文保存服务的数据库（twitter.db，第 35 张工单）：只读打开，一批批读出对话。
// 结构照用户的旧库定（2026-11-21 只读过结构：表、栏、条数、原始数据的键名和类型，没看内容）：
// tweets 表一条推文一行，同一个对话的 conversation_id 一样；raw_json 是抓到的原始数据（怎么读在 OldTweetFormat）；
// fetched_at 是抓到的时间（UTC，2025-11-03T12:34:56.123456Z 这样）。conversation_id 空着的几行各算一个对话。
// 对话按 conversation_id 的字面先后排（编号一样长时就是发布先后），走旧库自己的 conversation_id 索引：
// 游标记的是导到哪个对话了，旧库后来新添的对话排在后面；一批只读这一批的推文，旧库再大内存也不跟着涨。
struct OldTweetDatabase {
    struct Row: Sendable {
        let id: String
        let raw: String
        let fetchedAt: String?
    }

    struct Conversation: Sendable {
        /// 对话的编号（第一条推文的编号）；conversation_id 空着的是这条推文自己的编号
        let key: String
        let rows: [Row]
    }

    /// 选的文件不是旧推文数据库：说给用户听
    struct NotOldDatabase: Error, CustomStringConvertible {
        let description: String
    }

    /// 读得懂的旧库要有的几栏
    static let columns: Set<String> = ["id", "conversation_id", "raw_json", "fetched_at"]

    private let database: SQLite

    init(path: String) throws {
        guard FileManager.default.isReadableFile(atPath: path) else { throw NotOldDatabase(description: "无法读取文件：\(path)") }
        let names: Set<String>
        do {
            database = try SQLite(path: path, readOnly: true)
            names = Set(try database.rows("PRAGMA table_info(tweets)").compactMap { $0[1].text })
        } catch {
            throw NotOldDatabase(description: "无法打开此文件：它不是 SQLite 数据库，或已损坏")
        }
        guard Self.columns.isSubset(of: names) else {
            throw NotOldDatabase(description: "此文件不是旧推文数据库：其中没有存放推文的表（tweets，带 \(Self.columns.sorted().joined(separator: "、"))）")
        }
    }

    /// 排在 cursor 后面的对话有几个；cursor 是空的就是一共几个
    func conversationCount(after cursor: String = "") throws -> Int {
        Int(try database.rows("SELECT count(*) FROM (\(Self.keys))", [.text(cursor)])[0][0].integer ?? 0)
    }

    /// 排在 cursor 后面的 limit 个对话，连同各自的推文（按编号先后）。读完了是空的
    func conversations(after cursor: String, limit: Int) throws -> [Conversation] {
        let keys = try database.rows("SELECT key FROM (\(Self.keys)) ORDER BY key LIMIT ?", [.text(cursor), .integer(Int64(limit))])
            .compactMap { $0[0].text }
        guard !keys.isEmpty else { return [] }
        let marks = Array(repeating: "?", count: keys.count).joined(separator: ", ")
        let rows = try database.rows(
            """
            SELECT conversation_id, id, raw_json, fetched_at FROM tweets WHERE conversation_id IN (\(marks))
            UNION ALL
            SELECT id, id, raw_json, fetched_at FROM tweets WHERE (conversation_id IS NULL OR conversation_id = '') AND id IN (\(marks))
            """,
            (keys + keys).map { .text($0) }
        )
        var grouped: [String: [Row]] = [:]
        for row in rows {
            guard let key = row[0].text, let id = row[1].text, let raw = row[2].text else { continue }
            grouped[key, default: []].append(Row(id: id, raw: raw, fetchedAt: row[3].text))
        }
        return keys.map { key in
            Conversation(key: key, rows: (grouped[key] ?? []).sorted { XTweet.precedes($0.id, $1.id) })
        }
    }

    /// 排在 ?1 后面的对话编号：有 conversation_id 的按它分（走索引），空着的各算一个
    private static let keys = """
        SELECT conversation_id AS key FROM tweets WHERE conversation_id > ?1 GROUP BY conversation_id
        UNION
        SELECT id AS key FROM tweets WHERE (conversation_id IS NULL OR conversation_id = '') AND id > ?1
        """
}
