import Foundation
import Shared

// 一条 X 推文的原始 GraphQL 数据，读出 himind 要的几样。读法和插件一样（浏览器插件/平台/推特/推文数据.js）：
// 编号 rest_id 或 legacy.id_str；作者名先看新结构 core.screen_name、再看旧的 legacy.screen_name。
// 受限推文 X 包了一层（TweetWithVisibilityResults.tweet），读的时候拆开；原始数据照插件交来的样子存，不拆。
struct XTweet: Sendable {
    /// 插件交来的样子（可能包着一层），存进 .原始数据.json 的就是它
    let original: JSONValue
    /// 拆掉外面那层以后的推文本身，下面的字段都从它读
    let raw: JSONValue
    let id: String
    let published: Date?

    init?(_ value: JSONValue) {
        let tweet = value["__typename"].string == "TweetWithVisibilityResults" ? value["tweet"] : value
        guard tweet.isObject, let id = tweet["rest_id"].string ?? tweet["legacy"]["id_str"].string, !id.isEmpty else { return nil }
        original = value
        raw = tweet
        self.id = id
        published = tweet["legacy"]["created_at"].string.flatMap(Self.date(from:))
    }

    /// 推文编号按数字比先后（99 在 100 前面）；X 的编号随发布时间变大，先后也就是发布的先后
    static func precedes(_ left: String, _ right: String) -> Bool {
        (left.count, left) < (right.count, right)
    }

    private var user: JSONValue { raw["core"]["user_results"]["result"] }
    var handle: String { user["core"]["screen_name"].string ?? user["legacy"]["screen_name"].string ?? "" }
    var name: String { user["core"]["name"].string ?? user["legacy"]["name"].string ?? handle }
    /// 写作者时的样子：「名字（@用户名）」，没有用户名只写名字（内容.md、翻译、整理视频文字都照它）
    var byline: String { handle.isEmpty ? name : "\(name)（@\(handle)）" }
    var authorId: String { raw["legacy"]["user_id_str"].string ?? user["rest_id"].string ?? "" }
    var replyTo: String? { raw["legacy"]["in_reply_to_status_id_str"].string }
    /// X 标的语言（比如 en、ja、zh；und 是没定下来）：外文的出「翻译」（XTranslation）。插件交来的写在 legacy.lang；
    /// 只有链接、himind 自己去拿的（手机、Telegram，XRemoteTweet）写在留着的接口原文里
    var lang: String? { raw["legacy"]["lang"].string ?? raw["_himind_remote"]["data"]["lang"].string }

    /// 作者的简介（作者页的资料卡）：旧结构在 legacy.description、新结构在 profile_bio.description；t.co 短链换回原链接。没写是 nil
    var bio: String? {
        guard var text = user["legacy"]["description"].string ?? user["profile_bio"]["description"].string ?? remoteBio else { return nil }
        for link in user["legacy"]["entities"]["description"]["urls"].array ?? [] {
            if let short = link["url"].string, let full = link["expanded_url"].string { text = text.replacingOccurrences(of: short, with: full) }
        }
        text = text.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 只有链接、himind 自己去拿的（手机、Telegram，XRemoteTweet）：留着的接口原文里 author.raw_description（待定第 141 张）。
    /// 用原文加链接表、照插件那样把 t.co 换成原链接；接口另给的 description 已经改写过（链接有时写成 [显示](地址)），不用它
    private var remoteBio: String? {
        let raw = self.raw["_himind_remote"]["data"]["author"]["raw_description"]
        guard var text = raw["text"].string else { return nil }
        for facet in raw["facets"].array ?? [] where facet["type"].string == "url" {
            if let short = facet["original"].string, let full = facet["replacement"].string { text = text.replacingOccurrences(of: short, with: full) }
        }
        return text
    }

    /// 头像，换成约 200×200 的那一档（X 默认给的 _normal 只有 48×48）
    var avatarURL: String? {
        guard let url = user["avatar"]["image_url"].string ?? user["legacy"]["profile_image_url_https"].string else { return nil }
        return url.replacingOccurrences(of: "_normal.", with: "_200x200.")
    }

    var url: String { "https://x.com/\(handle.isEmpty ? "i" : handle)/status/\(id)" }

    /// 长推文用全文（note_tweet），否则用 full_text
    var rawText: String { raw["note_tweet"]["note_tweet_results"]["result"]["text"].string ?? raw["legacy"]["full_text"].string ?? "" }

    /// 给人读的正文：回复开头 X 自动加的那串 @某某 去掉（X 上也不显示），t.co 短链换回原链接，
    /// 配图和引用推文的短链去掉，&amp; 这类换回字符
    var text: String {
        var text = withoutReplyMentions(rawText)
        // 引用推文的链接 X 也写在正文末尾；引用会另写在下面，这里去掉（引用的那条没加载到时留着）
        if quote != nil, let permalink = raw["legacy"]["quoted_status_permalink"]["url"].string {
            text = text.replacingOccurrences(of: permalink, with: "")
        }
        let note = raw["note_tweet"]["note_tweet_results"]["result"]
        for link in (note["entity_set"]["urls"].array ?? []) + (raw["legacy"]["entities"]["urls"].array ?? []) {
            if let short = link["url"].string, let full = link["expanded_url"].string { text = text.replacingOccurrences(of: short, with: full) }
        }
        for item in mediaEntities {
            if let short = item["url"].string { text = text.replacingOccurrences(of: short, with: "") }
        }
        return Self.decodingEntities(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// X 在 display_text_range 里记着正文从第几个字开始显示（按 Unicode 字符数），前面是自动加的 @某某。
    /// 只在前面那段确实全是 @某某 时去掉；用户自己在开头写的 @某人 X 照样显示，这里也留着。
    /// 没有这个字段时退回去掉开头所有的 @某某
    private func withoutReplyMentions(_ text: String) -> String {
        guard replyTo != nil else { return text }
        guard let start = raw["legacy"]["display_text_range"].array?.first?.int else {
            return text.replacing(/^(@\w+\s+)+/, with: "")
        }
        let scalars = text.unicodeScalars
        guard start > 0, start <= scalars.count else { return text }
        let index = scalars.index(scalars.startIndex, offsetBy: Int(start))
        guard String(scalars[..<index]).wholeMatch(of: /(@\w+\s*)+/) != nil else { return text }
        return String(scalars[index...])
    }

    var media: [XMedia] { mediaEntities.compactMap(XMedia.init(entity:)) }

    private var mediaEntities: [JSONValue] {
        raw["legacy"]["extended_entities"]["media"].array ?? raw["legacy"]["entities"]["media"].array ?? []
    }

    var quote: XTweet? { XTweet(raw["quoted_status_result"]["result"]) }

    var article: XArticle? { XArticle(raw["article"]["article_results"]["result"], tweetURL: url) }

    var stats: WindowAPI.Stats? {
        func number(_ value: JSONValue) -> Int64? { value.int ?? value.string.flatMap(Int64.init) }
        let stats = WindowAPI.Stats(replies: number(raw["legacy"]["reply_count"]), reposts: number(raw["legacy"]["retweet_count"]),
                                    likes: number(raw["legacy"]["favorite_count"]), views: number(raw["views"]["count"]))
        return stats.hasValues ? stats : nil
    }

    /// 多少人存进了书签
    var bookmarks: Int64? { raw["legacy"]["bookmark_count"].int ?? raw["legacy"]["bookmark_count"].string.flatMap(Int64.init) }

    /// X 给的正文里 & < > 写成了 &amp; &lt; &gt;
    static func decodingEntities(_ text: String) -> String {
        text.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&")
    }

    /// X 的时间写法：「Thu Oct 22 08:00:00 +0000 2026」
    private static func date(from text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE MMM dd HH:mm:ss Z yyyy"
        return formatter.date(from: text)
    }
}

/// 推文里的一个媒体。图片、动图、视频封面照「下载媒体」下到本地；视频本身挑最接近 720p 的那档下（媒体下载第 03 张），也留去 X 上看的链接
struct XMedia: Sendable, Equatable {
    enum Kind: Sendable { case photo, gif, video }
    let kind: Kind
    /// 图片、动图：下载的地址；视频：X 上看它的链接
    let url: String
    /// 视频的封面；动图的静态图（不下载时列表里显示它）
    var poster: String? = nil
    var width = 0
    var height = 0
    /// 视频：X 给的各档 MP4（媒体下载第 03 张）；没写的（只有封面的旧数据）是空的，只能去 X 上看
    var variants: [Variant] = []
    /// 视频多长（秒）；没写是 nil，算不出大小
    var duration: Double? = nil

    /// 视频的一档
    struct Variant: Sendable, Equatable {
        let url: String
        /// 码率（每秒多少位）；没写是 0
        let bitrate: Int64
        /// 画面多大：X 的地址里写着（…/vid/avc1/1280x720/…），读不出是 0
        let width: Int
        let height: Int

        /// 几 p：竖着的视频按短的那边算（720×1280 算 720p，不然竖视频会挑到 405×720 那档）
        var lines: Int { width > 0 && height > 0 ? min(width, height) : max(width, height) }

        /// 按时长和码率估多大（字节）；两样缺一样是 nil
        func bytes(duration: Double?) -> Int64? {
            guard let duration, duration > 0, bitrate > 0 else { return nil }
            return Int64((Double(bitrate) * duration / 8).rounded())
        }
    }

    /// 自动下的那档：最接近 720p 的，一样近取小的（规格用户故事 41）；读不出画面大小的按码率排在最后
    var preferred: Variant? {
        variants.min { a, b in
            let da = a.lines > 0 ? abs(a.lines - 720) : Int.max, db = b.lines > 0 ? abs(b.lines - 720) : Int.max
            return da != db ? da < db : (a.lines, a.bitrate) < (b.lines, b.bitrate)
        }
    }

    init?(entity: JSONValue) {
        switch entity["type"].string {
        case "photo":
            guard let url = entity["media_url_https"].string else { return nil }
            self.init(kind: .photo, url: Self.original(url))
        case "animated_gif":
            guard let url = Self.sharpestMP4(entity["video_info"]["variants"]) else { return nil }
            self.init(kind: .gif, url: url, poster: entity["media_url_https"].string)
        case "video":
            guard let url = entity["expanded_url"].string ?? entity["media_url_https"].string else { return nil }
            self.init(kind: .video, url: url, poster: entity["media_url_https"].string)
            variants = Self.mp4s(entity["video_info"]["variants"]).compactMap { variant in
                guard let url = variant["url"].string else { return nil }
                let size = Self.frame(url)
                return Variant(url: url, bitrate: Self.rate(variant), width: size?.0 ?? 0, height: size?.1 ?? 0)
            }
            duration = entity["video_info"]["duration_millis"].number.map { $0 / 1000 }
        default:
            return nil
        }
        width = Int(entity["original_info"]["width"].int ?? entity["sizes"]["large"]["w"].int ?? 0)
        height = Int(entity["original_info"]["height"].int ?? entity["sizes"]["large"]["h"].int ?? 0)
    }

    init(kind: Kind, url: String, poster: String? = nil) {
        self.kind = kind
        self.url = url
        self.poster = poster
    }

    /// X 图床（pbs.twimg.com/media/）的图不带尺寸参数时给的不一定是原图，加 name=orig 要原尺寸
    static func original(_ url: String) -> String { sized(url, "orig") }

    /// 不下载时列表里显示的小一档（X 图床 name=small，约 680 像素宽）；不是 X 图床的原样用
    static func small(_ url: String) -> String { sized(url, "small") }

    private static func sized(_ url: String, _ name: String) -> String {
        guard var parts = URLComponents(string: url), parts.host == "pbs.twimg.com", parts.path.hasPrefix("/media/") else { return url }
        parts.queryItems = (parts.queryItems ?? []).filter { $0.name != "name" } + [URLQueryItem(name: "name", value: name)]
        return parts.string ?? url
    }

    /// X 的动图其实是一小段 MP4（规格「收件与处理流水线」），挑码率最高的那个
    static func sharpestMP4(_ variants: JSONValue) -> String? {
        mp4s(variants).max(by: { rate($0) < rate($1) })?["url"].string
    }

    private static func mp4s(_ variants: JSONValue) -> [JSONValue] {
        (variants.array ?? []).filter { $0["content_type"].string == "video/mp4" }
    }

    /// 推文里写 bitrate，长文里可能写 bit_rate
    private static func rate(_ variant: JSONValue) -> Int64 { variant["bitrate"].int ?? variant["bit_rate"].int ?? 0 }

    /// X 视频地址里的「宽x高」那一段（…/vid/avc1/1280x720/…、…/vid/720x1280/…）
    private static func frame(_ url: String) -> (Int, Int)? {
        guard let path = URL(string: url)?.path else { return nil }
        for part in path.split(separator: "/") {
            let numbers = part.split(separator: "x", omittingEmptySubsequences: false)
            if numbers.count == 2, let width = Int(numbers[0]), let height = Int(numbers[1]), width > 0, height > 0 { return (width, height) }
        }
        return nil
    }
}
