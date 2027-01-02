import Foundation

/// 插件交来的一篇小红书笔记（小红书这条线第 02 张）：raw 是 { note, comments }，都照页面自己的笔记表原样（分享凭证只带这一篇自己的），
/// 字段见规格的 Further Notes（2026-12-16 在真页面上核对）。这里读成资料库要的样子；小红书改版了字段名，只改这一份。
/// 话题在正文里写成「#名字[话题]#」，读成「#名字」；图片记的是去掉时间签名的原图地址（originalImage）。
/// 实况图（livePhoto，小红书这条线第 07 张）的 stream 里按编码分几组（EF4 是 H.264，2026-12-18 看存下的 14 张实况图都只有这一组有），
/// 每组一档，地址照视频笔记的取法（XhsVideo.address：不带签名的备用地址）；几组都有时按组名先后取第一个取得到的。
struct XhsNote: Sendable {
    struct Image: Sendable, Equatable {
        let url: String
        let width: Int
        let height: Int
        /// 实况图会动的那一段（MP4）；不是实况图、取不到能用的地址是 nil
        var live: String? = nil
    }

    struct Comment: Sendable, Equatable {
        let id: String
        let name: String
        let avatar: String?
        let text: String
        let time: Date?
        let location: String
        let likes: Int?
        /// 笔记作者自己写的（页面标「作者」）
        let byAuthor: Bool
        var replies: [Comment] = []
    }

    static let host = "https://www.xiaohongshu.com"
    /// 原图：不带签名、不带来路、不登录取得到（2026-12-16 试过，返回原图 JPEG）；带签名那个域名去掉签名是 403
    static let imageHost = "https://sns-img-qc.xhscdn.com/"

    let id: String
    /// 这一篇自己的分享凭证（页面笔记表里没有时插件用地址里的补上）：电脑上打开笔记要带着它，不然小红书说「当前笔记暂时无法浏览」、
    /// 让扫码（2026-12-16 用户验收「查看原文」碰到；作者主页、老的分享地址不带也一样打不开）。没有、写法不对的是 nil
    let shareToken: String?
    /// normal 是图文，video 是视频（视频笔记在第 06 张）
    let type: String
    /// 视频笔记的视频（XhsVideo）；图文、视频那一块读不出能放的是 nil
    let video: XhsVideo?
    let title: String
    /// 正文：话题读成「#名字」，分行照原样
    let text: String
    let topics: [String]
    let published: Date
    let location: String
    let authorId: String
    let authorName: String
    let avatar: String?
    let likes: Int?
    let collects: Int?
    let commentCount: Int?
    let images: [Image]
    let comments: [Comment]

    /// 原文链接（内容.md 的「链接」、himind 里「在浏览器打开原文」）：带着分享凭证，xsec_source 写 pc_feed（和发现页点开的一样）；
    /// 没有凭证的只能是光编号那个（电脑上打开要扫码）
    var url: String {
        let page = Self.host + "/explore/" + id
        guard let shareToken else { return page }
        let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return page + "?xsec_token=" + (shareToken.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "") + "&xsec_source=pc_feed"
    }
    var isVideo: Bool { type == "video" }

    /// imageHost：原图从哪取（检查换成本机的假图片服务；正式的是 Self.imageHost）
    init(_ raw: JSONValue, imageHost: String = Self.imageHost) throws(Rejection) {
        let note = raw["note"]
        guard let id = note["noteId"].string, id.wholeMatch(of: /[0-9a-f]{24}/) != nil else {
            throw .badRequest("没有读到这篇小红书笔记的编号，请更新插件和 himind 后重试")
        }
        guard let time = note["time"].int, let authorId = note["user"]["userId"].string, !authorId.isEmpty else {
            throw .badRequest("这篇小红书笔记缺了作者或发布时间，请更新插件和 himind 后重试")
        }
        self.id = id
        shareToken = note["xsecToken"].string.flatMap { $0.wholeMatch(of: /[A-Za-z0-9+\/=_\-]{8,300}/) != nil ? $0 : nil }
        type = note["type"].string ?? "normal"
        video = type == "video" ? XhsVideo(note["video"]) : nil
        title = Self.trimmed(note["title"].string)
        text = Self.readable(note["desc"].string ?? "")
        topics = (note["tagList"].array ?? []).filter { $0["type"].string == "topic" }.compactMap { $0["name"].string }.filter { !$0.isEmpty }
        published = Date(timeIntervalSince1970: Double(time) / 1000)
        location = Self.trimmed(note["ipLocation"].string)
        self.authorId = authorId
        let name = Self.trimmed(note["user"]["nickname"].string)
        authorName = name.isEmpty ? "小红书用户" : name
        avatar = Self.link(note["user"]["avatar"].string)
        let counts = note["interactInfo"]
        likes = Self.count(counts["likedCount"])
        collects = Self.count(counts["collectedCount"])
        commentCount = Self.count(counts["commentCount"])
        images = (note["imageList"].array ?? []).compactMap { Self.image($0, host: imageHost) }
        comments = (raw["comments"].array ?? []).compactMap(Self.comment)
    }

    /// 页面上的图片地址换成原图地址：先认 fileId，没有就从带签名的地址里取（/<时间>/<签名>/<编号>!<格式>）
    static func originalImage(fileId: String?, signed: String?, host: String = imageHost) -> String? {
        let pattern = /[0-9A-Za-z_-]{1,80}(\/[0-9A-Za-z_-]{1,80}){0,3}/
        if let fileId, fileId.wholeMatch(of: pattern) != nil { return host + fileId }
        guard let signed, let path = URL(string: signed)?.path else { return nil }
        let parts = path.split(separator: "/").dropFirst(2).joined(separator: "/")
        let name = String(parts.split(separator: "!").first ?? "")
        return name.wholeMatch(of: pattern) != nil ? host + name : nil
    }

    /// 「1.2万」「10万+」「1,234」读成数；空的、读不懂的是 nil
    static func count(_ value: JSONValue) -> Int? {
        if let number = value.int { return Int(number) }
        guard var text = value.string?.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        if text.hasSuffix("+") { text.removeLast() }
        let scale: Double = text.hasSuffix("万") ? 10_000 : text.hasSuffix("亿") ? 100_000_000 : 1
        if scale > 1 { text.removeLast() }
        return Double(text).map { Int(($0 * scale).rounded()) }
    }

    /// 话题「#名字[话题]#」读成「#名字」
    static func readable(_ text: String) -> String {
        text.replacing(/#([^#\[\]\n]{1,60})\[话题\]#/) { "#" + $0.1 }.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func image(_ raw: JSONValue, host: String) -> Image? {
        let signed = raw["urlDefault"].string ?? raw["infoList"].array?.last?["url"].string
        guard let url = originalImage(fileId: raw["fileId"].string, signed: signed, host: host) else { return nil }
        return Image(url: url, width: Int(raw["width"].int ?? 0), height: Int(raw["height"].int ?? 0), live: live(raw))
    }

    /// 实况图会动的那一段：组名排好先后（EF4、EF5……），第一个取得到的
    private static func live(_ raw: JSONValue) -> String? {
        guard raw["livePhoto"] == .bool(true), case .object(let groups) = raw["stream"] else { return nil }
        return groups.keys.sorted().lazy.flatMap { groups[$0]?.array ?? [] }.compactMap(XhsVideo.address).first
    }

    /// 这条评论是作者自己写的：页面给它挂着「作者」
    static func isAuthor(_ comment: JSONValue) -> Bool { (comment["showTags"].array ?? []).contains(.string("is_author")) }

    private static func comment(_ raw: JSONValue) -> Comment? {
        guard let id = raw["id"].string, !id.isEmpty else { return nil }
        let text = trimmed(raw["content"].string)
        guard !text.isEmpty || raw["subComments"].array?.isEmpty == false else { return nil }
        return Comment(id: id, name: trimmed(raw["userInfo"]["nickname"].string), avatar: link(raw["userInfo"]["image"].string), text: text,
                       time: raw["createTime"].int.map { Date(timeIntervalSince1970: Double($0) / 1000) },
                       location: trimmed(raw["ipLocation"].string), likes: count(raw["likeCount"]), byAuthor: isAuthor(raw),
                       replies: (raw["subComments"].array ?? []).compactMap(comment))
    }

    private static func trimmed(_ text: String?) -> String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 网上的地址才要（头像）；别的写法不认
    private static func link(_ text: String?) -> String? {
        guard let text, text.hasPrefix("https://") || text.hasPrefix("http://") else { return nil }
        return text.hasPrefix("http://") ? "https://" + text.dropFirst(7) : text
    }
}
