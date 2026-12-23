import CryptoKit
import Foundation
@testable import Agent

// 编的旧推文数据库（第 35 张工单的检查）：照用户旧库的结构（只读过表、栏、键名，没看内容）建一个小的，内容全是虚构的。
// 和真的一样开着 WAL，推文表带着向量那一栏（BLOB）和 conversation_id 的索引。每写一回开一个连接、写完就关
// （和旧服务一样：关掉最后一个连接时 SQLite 把 WAL 合进库文件、删掉旁边的 -wal、-shm）。
struct OldTweetFixture {
    let url: URL

    private var database: SQLite {
        get throws { try SQLite(path: url.path) }
    }

    init(in folder: URL, name: String = "twitter.db") throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appending(path: name)
        let database = try SQLite(path: url.path)
        try database.execute("PRAGMA journal_mode = WAL")
        try database.script("""
            CREATE TABLE tweets (
              id TEXT PRIMARY KEY, link TEXT, text TEXT, lang TEXT, created_at TEXT, author_username TEXT, author_id TEXT,
              conversation_id TEXT, raw_json TEXT, fetched_at TEXT, provider TEXT, md_path TEXT, text_vec BLOB
            );
            CREATE INDEX idx_tweets_conv ON tweets(conversation_id);
            CREATE TABLE docs (doc_id TEXT PRIMARY KEY, md_path TEXT, content_text TEXT);
            """)
    }

    /// X 网页原始数据（twitter-web-exporter 抓的）：{web: <GraphQL 推文>}
    func web(_ tweet: JSONValue, conversation: String?, fetched: String = "2025-11-03T12:34:56.123456Z") throws {
        try insert(id: tweet["rest_id"].string!, conversation: conversation, raw: .object(["web": tweet]), fetched: fetched, provider: "web_exporter")
    }

    /// 整行就是 twitterapi.io 的推文
    func twitterAPI(_ tweet: JSONValue, fetched: String = "2025-11-04T00:00:00.000001Z") throws {
        try insert(id: tweet["id"].string!, conversation: tweet["conversationId"].string, raw: tweet, fetched: fetched, provider: "twitterapi.io")
    }

    /// 长文：推文只有 twitterapi.io 那份（api），长文在 web.article 里
    func article(_ tweet: JSONValue, title: String, fetched: String = "2025-11-05T00:00:00.000001Z") throws {
        let article: JSONValue = .object(["article_results": .object(["result": .object([
            "rest_id": .string("a-\(tweet["id"].string!)"), "title": .string(title), "preview_text": .string("虚构长文的开头"),
            "content_state": .object(["blocks": .array([.object(["key": .string("b1"), "type": .string("unstyled"), "text": .string("虚构长文的第一段"),
                                                                  "inlineStyleRanges": .array([]), "entityRanges": .array([])])]), "entityMap": .array([])]),
        ])])])
        try insert(id: tweet["id"].string!, conversation: tweet["conversationId"].string, raw: .object(["web": .object(["article": article]), "api": tweet]),
                   fetched: fetched, provider: "web_exporter")
    }

    func raw(id: String, conversation: String?, text: String, fetched: String = "2025-11-06T00:00:00Z") throws {
        try database.execute("INSERT INTO tweets (id, conversation_id, raw_json, fetched_at, provider) VALUES (?, ?, ?, ?, 'web_exporter')",
                             [.text(id), conversation.map { .text($0) } ?? .null, .text(text), .text(fetched)])
    }

    private func insert(id: String, conversation: String?, raw: JSONValue, fetched: String, provider: String) throws {
        try database.execute(
            "INSERT INTO tweets (id, conversation_id, raw_json, fetched_at, provider, text_vec) VALUES (?, ?, ?, ?, ?, zeroblob(64))",
            [.text(id), conversation.map { .text($0) } ?? .null, .text(String(decoding: try raw.encoded(), as: UTF8.self)), .text(fetched), .text(provider)]
        )
    }

    /// 库文件的校验值
    static func checksum(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }

    /// twitterapi.io 的推文（字段照旧库里这份数据的键名）
    static func apiTweet(_ id: String, handle: String, text: String, conversation: String? = nil, replyTo: String? = nil,
                         photo: Bool = false, link: (short: String, full: String)? = nil, quote: JSONValue? = nil) -> JSONValue {
        var tweet: [String: JSONValue] = [
            "type": .string("tweet"), "id": .string(id), "text": .string(text), "createdAt": .string(FakeTweets.createdAt),
            "conversationId": .string(conversation ?? id), "lang": .string("zh"), "likeCount": .int(3), "retweetCount": .int(1),
            "replyCount": .int(0), "quoteCount": .int(0), "viewCount": .int(42), "isReply": .bool(replyTo != nil),
            "inReplyToId": replyTo.map(JSONValue.string) ?? .null,
            "author": .object([
                "type": .string("user"), "userName": .string(handle), "id": .string("u-\(handle)"), "name": .string("虚构的 \(handle)"),
                "profilePicture": .string("https://pbs.twimg.com/profile_images/fake-\(handle)_normal.jpg"), "description": .string("虚构简介"),
            ]),
            "entities": .object(["urls": .array(link.map { [.object(["url": .string($0.short), "expanded_url": .string($0.full), "display_url": .string($0.full)])] } ?? [])]),
            "extendedEntities": .object(photo ? ["media": .array([.object([
                "type": .string("photo"), "url": .string("https://t.co/p\(id)"),
                "media_url_https": .string("https://pbs.twimg.com/media/fake-\(id).jpg"),
                "original_info": .object(["width": .int(800), "height": .int(600)]),
            ])])] : [:]),
            "quoted_tweet": quote ?? .null,
        ]
        if photo { tweet["text"] = .string(text + " https://t.co/p\(id)") }
        return .object(tweet)
    }
}
