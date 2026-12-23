import Foundation
@testable import Agent

// 照真 X 的 GraphQL 结构编的假推文，和插件检查的 浏览器插件/检查/仿推特数据.mjs 是同一套字段骨架；内容全是虚构的。
enum FakeTweets {
    /// 2026-10-22 08:00 UTC，和插件检查的假数据一样
    static let createdAt = "Thu Oct 22 08:00:00 +0000 2026"

    enum Media { case none, photos(Int), video }

    static func tweet(_ id: String, handle: String = "tester", name: String? = nil, text: String? = nil, conversation: String? = nil,
                      replyTo: String? = nil, likes: Int64 = 1, media: Media = .none, oldUserShape: Bool = false,
                      lang: String? = nil, quote: JSONValue? = nil) -> JSONValue {
        var user: [String: JSONValue] = ["__typename": .string("User"), "rest_id": .string("u-\(handle)")]
        var names: [String: JSONValue] = ["screen_name": .string(handle)]
        if let name { names["name"] = .string(name) }
        if oldUserShape { user["legacy"] = .object(names) }
        else { user["core"] = .object(names) }
        var legacy: [String: JSONValue] = [
            "id_str": .string(id),
            "user_id_str": .string("u-\(handle)"),
            "conversation_id_str": .string(conversation ?? id),
            "full_text": .string(text ?? "虚构推文 \(id)"),
            "favorite_count": .int(likes),
            "created_at": .string(createdAt),
        ]
        // X 标的语言（翻译看它，第 23 张工单）；不写就和以前的假推文一样，没有这一项
        if let lang { legacy["lang"] = .string(lang) }
        if let replyTo {
            legacy["in_reply_to_status_id_str"] = .string(replyTo)
            // 和真 X 一样：回复开头自动加的 @某某 不在显示范围里（按 Unicode 字符数）
            let mentions = (text ?? "").prefixMatch(of: /(@\w+\s+)+/).map { $0.output.0.unicodeScalars.count } ?? 0
            legacy["display_text_range"] = .array([.int(Int64(mentions)), .int(Int64((text ?? "").unicodeScalars.count))])
        }
        switch media {
        case .none: break
        case .photos(let count):
            legacy["extended_entities"] = .object(["media": .array((0..<count).map { n in .object([
                "type": .string("photo"),
                "url": .string("https://t.co/p\(id)"),
                "media_url_https": .string("https://pbs.twimg.com/media/fake-\(id)-\(n + 1).jpg"),
            ]) })])
        case .video:
            legacy["extended_entities"] = .object(["media": .array([.object([
                "type": .string("video"),
                "url": .string("https://t.co/v\(id)"),
                "expanded_url": .string("https://x.com/\(handle)/status/\(id)/video/1"),
                "media_url_https": .string("https://pbs.twimg.com/ext_tw_video_thumb/fake-\(id).jpg"),
            ])])])
        }
        var tweet: [String: JSONValue] = [
            "__typename": .string("Tweet"),
            "rest_id": .string(id),
            "core": .object(["user_results": .object(["result": .object(user)])]),
            "legacy": .object(legacy),
        ]
        if let quote { tweet["quoted_status_result"] = .object(["result": quote]) }
        return .object(tweet)
    }

    /// 插件发来的收件请求（浏览器插件/通用/协议.js 的 makeCollect）：推文放在 raw 里
    static func collect(_ action: String = "save", root: String, _ tweets: [JSONValue]) -> JSONValue {
        .object([
            "version": .int(PluginProtocol.version),
            "source": .string("x"),
            "action": .string(action),
            "page_url": .string("https://x.com/home"),
            "root": .object(["kind": .string("tweet"), "id": .string(root), "url": .string("https://x.com/i/status/\(root)")]),
            "raw": .object(["conversation_id": .string(root), "tweets": .array(tweets)]),
            "captured_at": .string("2026-11-10T01:00:00Z"),
        ])
    }

    /// 第 1 版插件的收件请求：推文放在最外层（旧插件还没更新时照收）
    static func collectV1(_ action: String = "save", root: String, _ tweets: [JSONValue]) -> JSONValue {
        .object([
            "version": .int(1),
            "source": .string("x"),
            "action": .string(action),
            "page_url": .string("https://x.com/home"),
            "root": .object(["kind": .string("tweet"), "id": .string(root), "url": .string("https://x.com/i/status/\(root)")]),
            "conversation_id": .string(root),
            "tweets": .array(tweets),
            "captured_at": .string("2026-11-10T01:00:00Z"),
        ])
    }

    /// 照插件的收件请求收成一条（和收件接口走同一条路）：不经接口、直接交给资料库的检查用
    static func capture(_ body: JSONValue) throws -> Capture {
        try Source.x.adapter.capture(CollectRequest(body: body))
    }

    static func query(_ ids: [String]) -> JSONValue {
        .object(["version": .int(PluginProtocol.version), "source": .string("x"), "ids": .array(ids.map(JSONValue.string))])
    }
}

extension JSONValue {
    /// 改掉（或去掉，value 写 nil）一个字段，可以往里走几层：tweet.setting(["legacy", "created_at"], nil)
    func setting(_ keys: [String], _ value: JSONValue?) -> JSONValue {
        guard let key = keys.first, case .object(var fields) = self else { return self }
        fields[key] = keys.count == 1 ? value : (fields[key] ?? .object([:])).setting(Array(keys.dropFirst()), value)
        return .object(fields)
    }
}
