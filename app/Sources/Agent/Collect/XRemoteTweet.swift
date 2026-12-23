import Foundation

// 免费接口的推文（还有旧推文数据库里 twitterapi.io 的，第 35 张工单）转成现有 X 适配器认得的字段，继续共用分串、写 md、图片编号和下载。
// 完整的接口原文留在 _himind_remote，插件后来补 GraphQL 数据时也不丢它。
// 字段依据：FxEmbed/FxEmbed 的 docs/specs/fxtwitter-openapi.json（APITwitterStatus）。
enum XRemoteTweet {
    static func fx(_ value: JSONValue) -> JSONValue? {
        guard value["type"].string != "tombstone", let id = value["id"].string,
              let text = value["text"].string, let handle = value["author"]["screen_name"].string,
              !handle.isEmpty, let authorId = value["author"]["id"].string,
              let created = createdAt(value) else { return nil }
        var legacy: [String: JSONValue] = [
            "id_str": .string(id), "user_id_str": .string(authorId), "full_text": .string(text),
            "created_at": .string(created), "favorite_count": value["likes"], "retweet_count": value["reposts"],
            "reply_count": value["replies"],
            // Fx 的 text 已是给人读的文字，不把用户自己写在开头的 @某人 当成 X 隐藏的回复前缀去掉。
            "display_text_range": .array([.int(0), .int(Int64(text.unicodeScalars.count))]),
            "extended_entities": .object(["media": .array(XRemoteMedia.fx(value["media"], tweetURL: "https://x.com/\(handle)/status/\(id)"))]),
        ]
        if let parent = value["replying_to"]["status"].string { legacy["in_reply_to_status_id_str"] = .string(parent) }
        let user: JSONValue = .object([
            "rest_id": .string(authorId),
            "core": .object(["screen_name": .string(handle), "name": value["author"]["name"]]),
            "avatar": .object(["image_url": value["author"]["avatar_url"]]),
        ])
        var tweet: [String: JSONValue] = [
            "rest_id": .string(id), "legacy": .object(legacy),
            "core": .object(["user_results": .object(["result": user])]),
            "_himind_remote": .object(["provider": .string("fxtwitter"), "data": value]),
            "views": .object(["count": value["views"]]),
        ]
        if let quote = fx(value["quote"]) { tweet["quoted_status_result"] = .object(["result": quote]) }
        if let article = XRemoteArticle.fx(value["article"]) {
            tweet["article"] = .object(["article_results": .object(["result": article])])
        }
        return .object(tweet)
    }

    /// 旧推文数据库（第 35 张工单）里 twitterapi.io 的推文。字段依据：旧库里这份数据的键名和类型（只读了结构，没看内容）；
    /// entities、extendedEntities 的写法和 X 的 legacy 一样，原样搬过去，图片、动图、视频照旧由 XMedia 读。
    /// 完整的原文留在 _himind_remote（引用的那条在外面这份的原文里，不再另存一份）
    static func twitterAPI(_ value: JSONValue, keepingOriginal: Bool = true) -> JSONValue? {
        guard let id = value["id"].string, !id.isEmpty, let text = value["text"].string,
              let handle = value["author"]["userName"].string, !handle.isEmpty, let authorId = value["author"]["id"].string,
              let created = value["createdAt"].string else { return nil }
        var legacy: [String: JSONValue] = [
            "id_str": .string(id), "user_id_str": .string(authorId), "full_text": .string(text), "created_at": .string(created),
            "favorite_count": value["likeCount"], "retweet_count": value["retweetCount"], "reply_count": value["replyCount"],
            "quote_count": value["quoteCount"], "bookmark_count": value["bookmarkCount"],
            "entities": value["entities"], "extended_entities": value["extendedEntities"],
        ]
        if let lang = value["lang"].string { legacy["lang"] = .string(lang) }
        if let conversation = value["conversationId"].string { legacy["conversation_id_str"] = .string(conversation) }
        if let parent = value["inReplyToId"].string { legacy["in_reply_to_status_id_str"] = .string(parent) }
        let author = value["author"]
        let user: JSONValue = .object([
            "rest_id": .string(authorId),
            "core": .object(["screen_name": .string(handle), "name": author["name"]]),
            "avatar": .object(["image_url": author["profilePicture"]]),
            // 简介和里面的链接，作者页的资料卡用（XTweet.bio）
            "legacy": .object(["description": author["description"], "entities": author["entities"]]),
        ])
        var tweet: [String: JSONValue] = [
            "rest_id": .string(id), "legacy": .object(legacy),
            "core": .object(["user_results": .object(["result": user])]),
            "views": .object(["count": value["viewCount"]]),
        ]
        if keepingOriginal { tweet["_himind_remote"] = .object(["provider": .string("twitterapi.io"), "data": value]) }
        if let quote = twitterAPI(value["quoted_tweet"], keepingOriginal: false) { tweet["quoted_status_result"] = .object(["result": quote]) }
        return .object(tweet)
    }

    private static func createdAt(_ value: JSONValue) -> String? {
        if let stamp = value["created_timestamp"].int { return xDate(Date(timeIntervalSince1970: TimeInterval(stamp))) }
        guard let text = value["created_at"].string else { return nil }
        return text
    }

    static func xDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE MMM dd HH:mm:ss Z yyyy"
        return formatter.string(from: date)
    }
}
