import Foundation
import Shared

/// 插件交来的一个 YouTube 视频（YouTube这条线第 03 张）：raw 是 { video, captions, comments }，插件照页面自带的数据
/// （ytInitialPlayerResponse、ytInitialData、YouTube 换视频和往下翻评论时自己要的那几份）拼的，不另去要（规格 Further Notes）。YouTube 改版了，插件和这一份一起改。
/// - video：id（11 位视频编号）、title（原标题：播放器那份的 videoDetails.title；页面别处的标题会被 YouTube 照界面语言翻译掉）、description（简介原文）、
///   channel_id、channel（频道名）、handle（频道地址 @ 后面那段，没有是空的）、avatar（频道头像）、published（毫秒）、duration（秒）、views、likes、
///   category、language（原声语言）、thumbnail（封面，i.ytimg.com）、width、height（画面的宽高，Shorts 是竖的）、embeddable（作者许不许在别处放）、
///   shorts、chapters（[{ start 秒, title }]，YouTube 自己从简介里拆出来的章节）、has_captions（播放器那份里有没有字幕，没有的写 false；读不出不写）。
/// - captions：字幕，播放器自己带口令要回来的那份（json3，YouTubeCaptions 读）：language、kind（manual 人工、auto 自动）、name、events；没拿到没有这一项。
/// - comments：页面上已经显示的评论，照页面先后平铺：id、parent（回的是哪条评论，最外层的不写）、author（显示的名字，一般是 @handle）、channel_id、
///   avatar、published（页面上写的「1个月前」原样，YouTube 只给这种说法）、likes、replies（下面一共几条回复）、by_owner（频道主自己写的）、text。
/// 评论按 parent 挂回去；回的那条不在的当最外层。
struct YouTubeVideo: Sendable {
    struct Chapter: Sendable, Equatable {
        let start: Int
        let title: String
    }

    struct Captions: Sendable, Equatable {
        let language: String
        let auto: Bool
        let segments: [YouTubeCaptions.Segment]
    }

    struct Comment: Sendable, Equatable {
        let id: String
        let parent: String
        let author: String
        let channelId: String
        let avatar: String?
        /// 页面上写的「1个月前」（存的时候的说法）
        let published: String
        let likes: Int?
        /// 下面一共几条回复（页面上展开了几条看 replies.count）
        let replyCount: Int
        let byOwner: Bool
        let text: String
        var replies: [Comment] = []

        /// 页面上没展开的回复有几条
        var more: Int { max(replyCount - replies.count, 0) }
    }

    static let host = "https://www.youtube.com"

    let id: String
    let title: String
    let description: String
    let channelId: String
    let channel: String
    let handle: String
    let avatar: String?
    let published: Date
    let seconds: Int?
    let views: Int?
    let likes: Int?
    let language: String
    let thumbnail: String?
    let width: Int
    let height: Int
    let embeddable: Bool
    let shorts: Bool
    let chapters: [Chapter]
    /// 视频有没有字幕：false 是本来就没有（视频文字写「没有字幕」），nil 是插件没看出来
    let hasCaptions: Bool?
    let captions: Captions?
    /// 最外层的评论，按页面先后；回复挂在下面
    let comments: [Comment]

    /// 原文链接，也是 内容.md 里记的「视频」、视频文字认的那个地址（Shorts 也用这个，打开一样能看）
    var url: String { Self.watch(id) }
    static func watch(_ id: String) -> String { host + "/watch?v=" + id }

    /// 频道的地址：有 @handle 的写它，没有写 /channel/编号
    var channelURL: String { handle.isEmpty ? Self.host + "/channel/" + channelId : Self.host + "/@" + handle }

    init(_ raw: JSONValue) throws(Rejection) {
        let video = raw["video"]
        guard let id = video["id"].string, Self.isVideoId(id) else { throw .badRequest("YouTube 视频没有读到编号，请刷新页面后重试") }
        guard let title = video["title"].string?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
            throw .badRequest("YouTube 视频没有读到标题，请刷新页面后重试")
        }
        guard let channelId = Self.word(video["channel_id"].string), !channelId.isEmpty else {
            throw .badRequest("YouTube 视频没有读到频道，请刷新页面后重试")
        }
        guard let published = video["published"].int else { throw .badRequest("YouTube 视频没有读到发布时间，请刷新页面后重试") }
        self.id = id
        self.title = title
        description = video["description"].string ?? ""
        self.channelId = channelId
        channel = video["channel"].string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        handle = Self.handle(video["handle"].string)
        avatar = Self.https(video["avatar"].string)
        self.published = Date(timeIntervalSince1970: Double(published) / 1000)
        seconds = video["duration"].int.flatMap { $0 > 0 ? Int($0) : nil }
        views = video["views"].int.flatMap { $0 >= 0 ? Int($0) : nil }
        likes = video["likes"].int.flatMap { $0 >= 0 ? Int($0) : nil }
        language = video["language"].string ?? ""
        thumbnail = Self.https(video["thumbnail"].string)
        width = Int(video["width"].int ?? 0)
        height = Int(video["height"].int ?? 0)
        embeddable = video["embeddable"] != .bool(false)
        shorts = video["shorts"] == .bool(true)
        chapters = (video["chapters"].array ?? []).compactMap(Self.chapter)
        hasCaptions = video["has_captions"] == .bool(true) ? true : video["has_captions"] == .bool(false) ? false : nil
        captions = Self.captions(raw["captions"])
        comments = Self.tree((raw["comments"].array ?? []).compactMap(Self.comment))
    }

    /// 视频编号：11 位，字母、数字、- 和 _
    static func isVideoId(_ text: String) -> Bool { text.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil }

    private static func word(_ text: String?) -> String? {
        guard let text, text.wholeMatch(of: /[A-Za-z0-9_.-]{0,64}/) != nil else { return nil }
        return text
    }

    /// 频道地址里 @ 后面那段（插件交来的带不带 @ 都认）；认不出是空的
    private static func handle(_ text: String?) -> String {
        guard var text = text?.trimmingCharacters(in: .whitespaces) else { return "" }
        if text.hasPrefix("@") { text.removeFirst() }
        return text.wholeMatch(of: /[\p{L}\p{N}_.\-·]{1,100}/) == nil ? "" : text
    }

    private static func https(_ text: String?) -> String? {
        guard let text, let url = URL(string: text), url.scheme == "https", url.host != nil else { return nil }
        return text
    }

    private static func chapter(_ raw: JSONValue) -> Chapter? {
        guard let start = raw["start"].int, start >= 0, let title = raw["title"].string?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty
        else { return nil }
        return Chapter(start: Int(start), title: title)
    }

    private static func captions(_ raw: JSONValue) -> Captions? {
        guard let events = raw["events"].array else { return nil }
        return Captions(language: raw["language"].string ?? "", auto: raw["kind"].string == "auto", segments: YouTubeCaptions.segments(events))
    }

    private static func comment(_ raw: JSONValue) -> Comment? {
        guard let id = word(raw["id"].string), !id.isEmpty, let text = raw["text"].string else { return nil }
        return Comment(id: id, parent: word(raw["parent"].string) ?? "", author: raw["author"].string?.trimmingCharacters(in: .whitespaces) ?? "",
                       channelId: word(raw["channel_id"].string) ?? "", avatar: https(raw["avatar"].string),
                       published: raw["published"].string?.trimmingCharacters(in: .whitespaces) ?? "",
                       likes: raw["likes"].int.flatMap { $0 >= 0 ? Int($0) : nil }, replyCount: Int(max(raw["replies"].int ?? 0, 0)),
                       byOwner: raw["by_owner"] == .bool(true), text: text)
    }

    /// 平铺的评论照 parent 挂成一层层；回的那条不在的当最外层，同一条交来两回只留第一回
    private static func tree(_ flat: [Comment]) -> [Comment] {
        var children: [String: [Comment]] = [:]
        var roots: [Comment] = []
        var seen = Set<String>()
        for comment in flat where seen.insert(comment.id).inserted {
            if !comment.parent.isEmpty, seen.contains(comment.parent), comment.parent != comment.id {
                children[comment.parent, default: []].append(comment)
            } else {
                roots.append(comment)
            }
        }
        func attach(_ comment: Comment) -> Comment {
            var comment = comment
            comment.replies = (children[comment.id] ?? []).map(attach)
            return comment
        }
        return roots.map(attach)
    }
}
