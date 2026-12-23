import Foundation

/// 插件交来的一篇 Reddit 帖子（Reddit这条线第 02 张）：raw 是 { post, comments }，插件照页面上 shreddit-post、shreddit-comment 的属性和那几块拼的
/// （Reddit 的页面不另去要数据，帖子、评论都写在页面里；2026-12-17 在真页面上核对过，规格的 Further Notes）。Reddit 改版了，插件和这一份一起改。
/// - post：id（帖子编号，不带 t3_）、title、author（用户名，不带 u/；也当作者编号用，Reddit 的用户名不能改）、avatar、created（毫秒）、
///   score、upvote_ratio、comment_count、subreddit（r/版块，个人主页上发的是 u/名字）、type（text、image、gallery、video、link……）、
///   language、permalink（/r/…/comments/编号/…）、flair、body（原帖的字：浏览器 XMLSerializer 序列化的 XHTML，翻译插件塞的块已经去掉）、
///   link（链接帖指向的外面网址；转帖是原帖的地址）、crosspost（转帖：原帖在哪个版块，r/版块；第 07 张）、
///   images（图和几张图的每一张：url 原图地址、width、height、caption 那一张的说明；第 03 张）、
///   video（视频帖，第 04 张：id 是 v.redd.it 的视频编号，poster 封面、duration 秒、width、height；页面上能直接放的地址带签名、当天就过期，不要）、
///   clip（动图帖，第 08 张：url 页面上放的那段 mp4，preview.redd.it 把 gif 转好的；poster 它的静态图；width、height）。
/// - comments：页面上已经显示的评论，照页面先后一条条平铺：id（不带 t1_）、parent（回的是哪条评论，回帖子的不写）、author、avatar、
///   created（毫秒）、score、body（同上，XHTML）、more（下面还有几条回复页面上没展开）。
/// 评论按 parent 挂回去；回的那条不在（页面上没展开）的当最外层。
struct RedditPost: Sendable {
    struct Comment: Sendable, Equatable {
        let id: String
        let parent: String
        let author: String
        let avatar: String?
        let created: Date?
        let score: Int?
        /// 原样的 XHTML；写 内容.md、详情时转成 Markdown
        let body: String
        /// 下面还有几条回复页面上没展开（存的时候用户没点开）
        let more: Int
        var replies: [Comment] = []
    }

    struct Image: Sendable, Equatable {
        let url: String
        let width: Int
        let height: Int
        let caption: String
    }

    struct Video: Sendable, Equatable {
        /// v.redd.it 的视频编号
        let id: String
        let poster: String?
        let seconds: Int?
        let width: Int
        let height: Int
        /// 在线放的（HLS，不带签名、不过期）：详情里没下的放它，内容.md 里没下的写它
        let play: String
        /// 下载的（DASH 清单，也不过期）：画面、声音各挑一档下来合成一个 mp4（DashVideo）；也是认这个视频的地址（下载记录、视频文字）
        let manifest: String
    }

    /// 动图帖（第 08 张）：照推文的动图（X 的 animated_gif）那样存那段 mp4，列表、详情左下角写「GIF」、自己循环放
    struct Clip: Sendable, Equatable {
        /// preview.redd.it 转好的 mp4（带 s= 签名）：收下就下到资料库（always），不跟「下载媒体」的设置
        let url: String
        /// 它的静态图（还没下好时列表里先画它）
        let poster: String?
        let width: Int
        let height: Int
    }

    static let host = "https://www.reddit.com"
    /// 原图地址的开头：i.redd.it 的原图不带签名、谁都取得到，下载、没下时在线看都用它（检查换成自己的假图片服务）
    static let imageHost = "https://i.redd.it/"
    /// 视频地址的开头：v.redd.it/<编号>/HLSPlaylist.m3u8、DASHPlaylist.mpd 不登录都取得到（检查换成自己的假视频服务）
    static let videoHost = "https://v.redd.it/"
    /// 动图转好的 mp4、静态图的开头（检查和原图一起换成假图片服务）
    static let previewHost = "https://preview.redd.it/"

    let id: String
    let title: String
    let author: String
    let avatar: String?
    let created: Date
    let score: Int?
    let upvoteRatio: Double?
    let commentCount: Int?
    /// r/版块（个人主页上发的是 u/名字）
    let board: String
    let type: String
    let language: String
    let permalink: String
    let flair: String
    let body: String
    let link: String?
    /// 转帖（第 07 张）：原帖在哪个版块（r/版块，个人主页上发的是 u/名字）；link 是原帖的地址。存成一篇链接帖，原帖要存就点开原帖再存
    let crosspost: String?
    let images: [Image]
    let video: Video?
    let clip: Clip?
    /// 最外层的评论，按页面先后；回复挂在下面
    let comments: [Comment]

    /// 原文链接（内容.md 的「链接」、himind 里「在浏览器打开原文」）
    var url: String { Self.host + permalink }

    init(_ raw: JSONValue, imageHost: String = RedditPost.imageHost, videoHost: String = RedditPost.videoHost) throws(Rejection) {
        let post = raw["post"]
        guard let id = Self.word(post["id"].string), !id.isEmpty else { throw .badRequest("Reddit 帖子没有读到编号，请刷新页面后重试") }
        guard let title = post["title"].string?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
            throw .badRequest("Reddit 帖子没有读到标题，请刷新页面后重试")
        }
        guard let author = Self.word(post["author"].string), !author.isEmpty else { throw .badRequest("Reddit 帖子没有读到作者，请刷新页面后重试") }
        guard let created = post["created"].int else { throw .badRequest("Reddit 帖子没有读到发帖时间，请刷新页面后重试") }
        guard let permalink = post["permalink"].string, Self.isPermalink(permalink, id: id) else {
            throw .badRequest("Reddit 帖子的地址读不懂，请刷新页面后重试")
        }
        self.id = id
        self.title = title
        self.author = author
        avatar = Self.https(post["avatar"].string)
        self.created = Date(timeIntervalSince1970: Double(created) / 1000)
        score = post["score"].int.map(Int.init)
        upvoteRatio = post["upvote_ratio"].number.flatMap { (0...1).contains($0) ? $0 : nil }
        commentCount = post["comment_count"].int.flatMap { $0 >= 0 ? Int($0) : nil }
        board = post["subreddit"].string ?? ""
        type = post["type"].string ?? "text"
        language = post["language"].string ?? ""
        self.permalink = permalink
        flair = post["flair"].string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        body = post["body"].string ?? ""
        link = Self.https(post["link"].string)
        crosspost = link == nil ? nil : post["crosspost"].string.flatMap { $0.wholeMatch(of: /[ru]\/[A-Za-z0-9_-]{1,64}/) == nil ? nil : $0 }
        images = (post["images"].array ?? []).compactMap { Self.image($0, host: imageHost) }
        video = Self.video(post["video"], host: videoHost, imageHost: imageHost)
        clip = Self.clip(post["clip"], host: imageHost)
        comments = Self.tree((raw["comments"].array ?? []).compactMap(Self.comment))
    }

    /// 编号、用户名这种：字母、数字、下划线、连字符；别的字是 nil
    private static func word(_ text: String?) -> String? {
        guard let text, text.wholeMatch(of: /[A-Za-z0-9_-]{0,64}/) != nil else { return nil }
        return text
    }

    /// 帖子的地址：/r/版块/comments/编号/… 或 /user/名字/comments/编号/…，编号和帖子的对得上
    private static func isPermalink(_ path: String, id: String) -> Bool {
        let parts = path.split(separator: "/").map(String.init)
        return path.hasPrefix("/") && parts.count >= 4 && ["r", "user", "u"].contains(parts[0]) && parts[2] == "comments" && parts[3] == id
    }

    private static func https(_ text: String?) -> String? {
        guard let text, let url = URL(string: text), url.scheme == "https", url.host != nil else { return nil }
        return text
    }

    private static func image(_ raw: JSONValue, host: String) -> Image? {
        guard let url = https(raw["url"].string) else { return nil }
        return Image(url: moved(url, to: host), width: Int(raw["width"].int ?? 0), height: Int(raw["height"].int ?? 0),
                     caption: raw["caption"].string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
    }

    /// i.redd.it、preview.redd.it 的地址换个开头（检查换成假图片服务）；别的网站的照原样
    private static func moved(_ url: String, to host: String) -> String {
        guard host != imageHost else { return url }
        for prefix in [imageHost, previewHost] where url.hasPrefix(prefix) { return host + url.dropFirst(prefix.count) }
        return url
    }

    private static func clip(_ raw: JSONValue, host: String) -> Clip? {
        guard let url = https(raw["url"].string) else { return nil }
        return Clip(url: moved(url, to: host), poster: https(raw["poster"].string).map { moved($0, to: host) },
                    width: Int(max(raw["width"].int ?? 0, 0)), height: Int(max(raw["height"].int ?? 0, 0)))
    }

    private static func video(_ raw: JSONValue, host: String, imageHost: String) -> Video? {
        guard let id = word(raw["id"].string), !id.isEmpty else { return nil }
        let poster = https(raw["poster"].string).map { moved($0, to: imageHost) }
        return Video(id: id, poster: poster, seconds: raw["duration"].int.flatMap { $0 > 0 ? Int($0) : nil },
                     width: Int(raw["width"].int ?? 0), height: Int(raw["height"].int ?? 0),
                     play: host + id + "/HLSPlaylist.m3u8", manifest: host + id + "/" + DashVideo.manifestName)
    }

    private static func comment(_ raw: JSONValue) -> Comment? {
        guard let id = word(raw["id"].string), !id.isEmpty, let body = raw["body"].string else { return nil }
        return Comment(id: id, parent: word(raw["parent"].string) ?? "", author: word(raw["author"].string) ?? "",
                       avatar: https(raw["avatar"].string), created: raw["created"].int.map { Date(timeIntervalSince1970: Double($0) / 1000) },
                       score: raw["score"].int.map(Int.init), body: body, more: Int(max(raw["more"].int ?? 0, 0)))
    }

    /// 平铺的评论按 parent 挂成一层层：回的那条在前面出现过的挂到它下面，不在的当最外层；同一编号出现两回只留第一回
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
