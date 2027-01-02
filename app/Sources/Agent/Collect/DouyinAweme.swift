import Foundation

/// 插件交来的一条抖音作品（抖音这条线第 02 张）：raw 是 { aweme, comments }，都照页面自己要来的原样——
/// aweme 是作品详情（/aweme/v1/web/aweme/detail/ 的 aweme_detail，推荐、列表里的每项也是这个样子），
/// comments 是页面已经要来的评论（/aweme/v1/web/comment/list/ 的 comments，回复在 reply_comment 里）。
/// 字段 2026-12-17 在真页面上核对过（规格的 Further Notes、第 02 张的 Comments）；抖音改版了字段名，只改这一份。
/// 视频记只带视频编号的地址（不带签名、不带来路也放得出来，能长期记）；封面的地址都带签名、两周左右过期，存的时候一定下（Contents.File.always）。
/// 图文作品（第 06 张）：images 里一张张图（每张几个带签名的地址，一个月左右过期，去掉签名回 403，2026-12-17 试过），存的时候一定下；
/// 带背景音乐的只记音乐名。有的图带一小段会动的（images[].video，clip_type 4、5，实况那种）：和视频一样记只带视频编号的地址
/// （列表请求里在 play_addr.uri，插件从页面流改写来的在 video.uri；小红书这条线第 07 张）；
/// 图文作品的 video 是抖音拿图和音乐拼的那一段，不当视频。直接打开的图文页插件照页面流里的那份改成这个样子交来（插件的 页面流.js）。
struct DouyinAweme: Sendable {
    struct Image: Sendable, Equatable {
        let url: String
        let width: Int
        let height: Int
        /// 图文作品里这张图会动的那一段（只带视频编号的地址）；不会动的、封面是 nil
        var live: String? = nil
    }

    struct Video: Sendable, Equatable {
        /// 只带视频编号的那个地址
        let url: String
        let width: Int
        let height: Int
        /// 多长（秒，至少 1）；页面没写是 nil
        let seconds: Int?
        /// 这一档多大（字节）；页面没写是 nil
        let bytes: Int64?
    }

    struct Comment: Sendable, Equatable {
        let id: String
        let name: String
        let avatar: String?
        let text: String
        let time: Date?
        let location: String
        let likes: Int?
        /// 作品作者自己写的（页面标「作者」）
        let byAuthor: Bool
        var replies: [Comment] = []
    }

    static let host = "https://www.douyin.com"
    /// 只带视频编号的播放地址：抖音跳两次到真的视频文件（2026-12-17 试过，不带来路、不带浏览器标识都回 206 video/mp4）
    static let playHost = "https://www.douyin.com/aweme/v1/play/?video_id="

    let id: String
    /// 文字：作者写的原样（话题就是正文里的「#名字」）
    let text: String
    /// 标题：作者另写了标题（item_title）就是它；没写的取文字第一行话题前面那一段（同一条在精选里有时带标题有时不带，取出来的和它一样）
    let title: String
    let topics: [String]
    let published: Date
    /// 作者编号：作者主页要的那个（/user/<编号>，页面叫 sec_uid）；页面没给时是数字编号
    let authorId: String
    /// 数字编号（评论里认哪条是作者自己写的）
    let authorUid: String
    let authorName: String
    let avatar: String?
    let likes: Int?
    let collects: Int?
    let commentCount: Int?
    let shares: Int?
    /// 视频作品的视频、封面；图文作品是 nil
    let video: Video?
    let cover: Image?
    /// 图文作品（第 06 张）读出来的图，按先后；视频作品是空的
    let images: [Image]
    /// 页面写了几张图（有图读不出地址的，收件时拒收，不存成缺图的一条）
    let photoCount: Int
    /// 图文作品的背景音乐：「歌名 - 作者」；视频作品、没写的是空的
    let music: String
    let comments: [Comment]

    /// 原文链接（内容.md 的「链接」、himind 里「在浏览器打开原文」）：图文作品是 /note/，视频是 /video/（打开错的抖音也会跳过去）
    var url: String { Self.host + (isPhotos ? "/note/" : "/video/") + id }
    var isPhotos: Bool { photoCount > 0 }
    /// 详情的简介：文字里标题后面那些（文字以标题开头时去掉标题，不写两遍）
    var summary: String {
        text.hasPrefix(title) ? String(text.dropFirst(title.count)).trimmingCharacters(in: .whitespacesAndNewlines) : text
    }

    /// playHost：视频从哪取（检查换成本机的假视频服务；正式的是 Self.playHost）
    init(_ raw: JSONValue, playHost: String = Self.playHost) throws(Rejection) {
        let aweme = raw["aweme"]
        guard let id = aweme["aweme_id"].string, id.wholeMatch(of: /[0-9]{8,25}/) != nil else {
            throw .badRequest("没有读到这条抖音作品的编号，请更新插件和 himind 后重试")
        }
        guard let time = aweme["create_time"].int, let uid = aweme["author"]["uid"].string, !uid.isEmpty else {
            throw .badRequest("这条抖音作品缺了作者或发布时间，请更新插件和 himind 后重试")
        }
        self.id = id
        text = Self.trimmed(aweme["desc"].string)
        let named = Self.trimmed(aweme["item_title"].string)
        title = named.isEmpty ? Self.heading(text) : named
        topics = (aweme["text_extra"].array ?? []).compactMap { $0["hashtag_name"].string }.filter { !$0.isEmpty }
        published = Date(timeIntervalSince1970: Double(time))
        authorUid = uid
        authorId = aweme["author"]["sec_uid"].string.flatMap { $0.wholeMatch(of: /[A-Za-z0-9_\-]{8,120}/) != nil ? $0 : nil } ?? uid
        let name = Self.trimmed(aweme["author"]["nickname"].string)
        authorName = name.isEmpty ? "抖音用户" : name
        avatar = Self.link(aweme["author"]["avatar_thumb"]["url_list"].array?.first?.string)
        let counts = aweme["statistics"]
        likes = counts["digg_count"].int.map(Int.init)
        collects = counts["collect_count"].int.map(Int.init)
        commentCount = counts["comment_count"].int.map(Int.init)
        shares = counts["share_count"].int.map(Int.init)
        let photos = aweme["images"].array ?? []
        photoCount = photos.count
        images = photos.compactMap { Self.photo($0, host: playHost) }
        music = photos.isEmpty ? "" : Self.music(aweme["music"])
        video = photos.isEmpty ? Self.video(aweme["video"], milliseconds: aweme["duration"].int, host: playHost) : nil
        // 封面先要作者自己挑的那张（dynamic_cover：竖着、最清楚，2026-12-17 量过 590×788～1618×2160，不是动图；页面写的宽高不准），
        // 再是同一张的小图、第一帧（360p）、裁过的方图
        let covers = ["dynamic_cover", "cover_original_scale", "origin_cover", "cover"]
        cover = photos.isEmpty ? covers.lazy.compactMap { Self.image(aweme["video"][$0]) }.first : nil
        comments = (raw["comments"].array ?? []).compactMap { Self.comment($0, author: uid) }
    }

    /// 文字第一行话题前面那一段；一开头就是话题的，整个第一行
    static func heading(_ text: String) -> String {
        let line = text.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
        let head = (line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? "")
            .trimmingCharacters(in: .whitespaces)
        return head.isEmpty ? line.trimmingCharacters(in: .whitespaces) : head
    }

    private static func video(_ raw: JSONValue, milliseconds: Int64?, host: String) -> Video? {
        guard let uri = raw["play_addr"]["uri"].string, uri.wholeMatch(of: /[0-9a-z]{16,80}/) != nil else { return nil }
        let millis = raw["duration"].int ?? milliseconds
        return Video(url: host + uri, width: Int(raw["width"].int ?? raw["play_addr"]["width"].int ?? 0),
                     height: Int(raw["height"].int ?? raw["play_addr"]["height"].int ?? 0),
                     seconds: millis.flatMap { $0 > 0 ? max(1, Int((Double($0) / 1000).rounded())) : nil },
                     bytes: raw["play_addr"]["data_size"].int.flatMap { $0 > 0 ? $0 : nil })
    }

    /// 「歌名 - 作者」：只有歌名的写歌名
    private static func music(_ raw: JSONValue) -> String {
        [trimmed(raw["title"].string), trimmed(raw["author"].string)].filter { !$0.isEmpty }.joined(separator: " - ")
    }

    private static func image(_ raw: JSONValue) -> Image? {
        guard let url = link(raw["url_list"].array?.first?.string) else { return nil }
        return Image(url: url, width: Int(raw["width"].int ?? 0), height: Int(raw["height"].int ?? 0))
    }

    /// 图文作品的一张图，带上它会动的那一段（有的话）
    private static func photo(_ raw: JSONValue, host: String) -> Image? {
        guard var image = image(raw) else { return nil }
        let clip = raw["video"]
        if let uri = clip["play_addr"]["uri"].string ?? clip["uri"].string, uri.wholeMatch(of: /[0-9a-z]{16,80}/) != nil { image.live = host + uri }
        return image
    }

    /// 这条评论是作者自己写的
    static func isAuthor(_ comment: JSONValue, _ author: String) -> Bool {
        comment["user"]["uid"].string == author || comment["label_text"].string == "作者"
    }

    private static func comment(_ raw: JSONValue, author: String) -> Comment? {
        guard let id = raw["cid"].string, !id.isEmpty else { return nil }
        let text = trimmed(raw["text"].string)
        let replies = (raw["reply_comment"].array ?? []).compactMap { comment($0, author: author) }
        guard !text.isEmpty || !replies.isEmpty else { return nil }
        let user = raw["user"]
        return Comment(id: id, name: trimmed(user["nickname"].string), avatar: link(user["avatar_thumb"]["url_list"].array?.first?.string), text: text,
                       time: raw["create_time"].int.map { Date(timeIntervalSince1970: Double($0)) }, location: trimmed(raw["ip_label"].string),
                       likes: raw["digg_count"].int.map(Int.init), byAuthor: isAuthor(raw, author),
                       replies: replies)
    }

    private static func trimmed(_ text: String?) -> String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 网上的地址才要（头像、封面）；别的写法不认
    private static func link(_ text: String?) -> String? {
        guard let text, text.hasPrefix("https://") || text.hasPrefix("http://") else { return nil }
        return text.hasPrefix("http://") ? "https://" + text.dropFirst(7) : text
    }
}
