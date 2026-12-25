import Foundation
import Shared

/// 哔哩哔哩页面数据里几样字段的读法（视频和图文共用）
enum BiliFields {
    static let host = "https://www.bilibili.com"

    /// 页面给的图地址常是 http 或 // 开头：换成 https；认不出的是 nil
    static func image(_ value: JSONValue) -> String? {
        guard var text = value.string, !text.isEmpty else { return nil }
        if text.hasPrefix("//") { text = "https:" + text }
        if text.hasPrefix("http://") { text = "https://" + text.dropFirst("http://".count) }
        guard let url = URL(string: text), url.scheme == "https", url.host != nil else { return nil }
        return text
    }

    /// 个数：读不出、是负数的是 nil
    static func count(_ value: JSONValue) -> Int? { value.int.flatMap { $0 >= 0 ? Int($0) : nil } }

    /// 一行字：前后空白去掉，没有是空的
    static func line(_ value: JSONValue) -> String { value.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }

    /// 编号：页面上有的写数字、有的写成字，只认全是数字的
    static func number(_ value: JSONValue) -> String? {
        if let int = value.int { return int > 0 ? String(int) : nil }
        guard let text = value.string, !text.isEmpty, text.allSatisfy(\.isNumber) else { return nil }
        return text
    }

    /// 秒数写的时间（页面上有的写数字、有的写成字）
    static func time(_ value: JSONValue) -> Date? {
        guard let seconds = value.int ?? value.string.flatMap({ Int64($0) }), seconds > 0 else { return nil }
        return Date(timeIntervalSince1970: Double(seconds))
    }
}

/// 插件交来的一条哔哩哔哩视频（哔哩哔哩这条线第 02 张）：raw 是 { videoData, tags, page }。
/// videoData 是视频页自带的那一份（__INITIAL_STATE__.videoData，插件只留下用得上的字段；手机发来的链接由后台问哔哩哔哩要，字段一样）：
/// bvid、title、desc（简介原文）、pubdate（秒）、duration（秒）、pic（封面）、owner { mid, name, face }、
/// stat { view, danmaku, reply, like, coin, favorite, share }、dimension { width, height, rotate }、
/// pages [{ cid, page, part, duration, dimension }]、ugc_season { id, title }（在合集里才有）、redirect_url（番剧借视频页的地址才有）。
/// tags 照页面是 [{ tag_name }]；page 是存的时候正在看第几集，在封面上存的没有这一样；captions 是那一集的字幕（BiliCaptions）。
/// 评论不在这里读（raw.comments，BiliComments）。字段 2026-12-23 在没登录的真页面上核对过。
/// 一个 BV 号一条，不管里面几集。番剧、课程不收。哪几集登记成要下的文件记在 raw 外面（filed），再存一次、重新抓取时并起来。
struct BiliVideo: Sendable {
    struct Part: Sendable, Equatable {
        let page: Int
        /// 这一集在哔哩哔哩的编号（BiliPlays 照它认播放地址是不是这一集的）
        let cid: Int64?
        let title: String
        let seconds: Int?
        /// 这一集画面的宽高（转过的已经换过来）；读不出是 nil
        let size: MediaDetail.Size?
    }

    struct Stat: Sendable, Equatable {
        let views: Int?
        let likes: Int?
        let coins: Int?
        let favorites: Int?
        let replies: Int?
        let shares: Int?
    }

    let id: String
    let title: String
    let description: String
    let authorId: String
    let authorName: String
    let avatar: String?
    let published: Date
    let seconds: Int?
    let cover: String?
    /// 第一集画面的宽高（转过的已经换过来）；读不出是 0
    let width: Int
    let height: Int
    let parts: [Part]
    /// 所在合集的名字；不在合集里是 nil
    let collection: String?
    let tags: [String]
    /// 存的时候正在看第几集（从 1 起）；在封面上存的没在看，是 nil
    let page: Int?
    /// 登记成文件的几集（第 06 张）：存的时候在看的那一集，和以前存过、点过的；从小到大，至少有一集
    let filed: [Int]
    /// 存的时候在看的那一集的字幕；在封面上存的、第 08 张以前存的没有
    let captions: BiliCaptions?
    let stat: Stat

    var url: String { Self.watch(id) }
    static func watch(_ id: String) -> String { BiliFields.host + "/video/" + id }
    /// 第几集的地址
    func url(page: Int) -> String { page <= 1 ? url : url + "?p=\(page)" }

    /// 详情现在放哪一集：最近一回存的时候在看的；在封面上存的是登记了的头一集
    var current: BiliPart { BiliPart(id: id, page: page ?? filed[0]) }

    /// 这一集为什么没带来字幕；带来了的、真没有的是 nil。字幕只跟着存的时候在看的那一集来
    func uncaptioned(_ asked: Int) -> MediaDetail.Uncaptioned? {
        guard let page, page == asked else { return .unopened }
        guard let captions, captions.page == page else { return .unread }
        switch captions.state {
        case .have, .none: return nil
        case .login: return .login
        case .unread: return .unread
        }
    }

    /// filed 是原始数据里记着的那几集（BiliAdapter.filedKey）；以前存的没有这一样
    init(_ raw: JSONValue, filed: JSONValue = .null) throws(Rejection) {
        let video = raw["videoData"]
        guard let id = video["bvid"].string, id.wholeMatch(of: /BV[A-Za-z0-9]{10}/) != nil else {
            throw .badRequest("哔哩哔哩视频没有读到编号，请刷新页面后重试")
        }
        if let redirect = video["redirect_url"].string, redirect.contains("/bangumi/") || redirect.contains("/cheese/") {
            throw .badRequest("番剧、课程和直播暂不支持保存")
        }
        let title = BiliFields.line(video["title"])
        guard !title.isEmpty else { throw .badRequest("哔哩哔哩视频没有读到标题，请刷新页面后重试") }
        guard let authorId = BiliFields.number(video["owner"]["mid"]) else { throw .badRequest("哔哩哔哩视频没有读到 UP 主，请刷新页面后重试") }
        guard let published = BiliFields.time(video["pubdate"]) else { throw .badRequest("哔哩哔哩视频没有读到发布时间，请刷新页面后重试") }
        self.id = id
        self.title = title
        // 没写简介的页面上给一个「-」
        let text = BiliFields.line(video["desc"])
        description = text == "-" ? "" : text
        self.authorId = authorId
        let name = BiliFields.line(video["owner"]["name"])
        authorName = name.isEmpty ? "哔哩哔哩用户" : name
        avatar = BiliFields.image(video["owner"]["face"])
        self.published = published
        seconds = BiliFields.count(video["duration"]).flatMap { $0 > 0 ? $0 : nil }
        cover = BiliFields.image(video["pic"])
        let size = Self.size(video["dimension"])
        (width, height) = (size?.width ?? 0, size?.height ?? 0)
        parts = (video["pages"].array ?? []).compactMap { part in
            guard let page = BiliFields.count(part["page"]), page > 0 else { return nil }
            let name = BiliFields.line(part["part"])
            return Part(page: page, cid: part["cid"].int, title: name.isEmpty ? "第 \(page) 集" : name, seconds: BiliFields.count(part["duration"]),
                        size: Self.size(part["dimension"]))
        }
        let season = BiliFields.line(video["ugc_season"]["title"])
        collection = season.isEmpty ? nil : season
        tags = (raw["tags"].array ?? []).map { BiliFields.line($0["tag_name"]) }.filter { !$0.isEmpty }
        let watching = BiliFields.count(raw["page"]).map { max($0, 1) }
        page = watching
        let before = (filed.array ?? []).compactMap { BiliFields.count($0) }.filter { $0 > 0 }
        self.filed = Set(before + [watching ?? before.first ?? 1]).sorted()
        captions = BiliCaptions(raw["captions"])
        let stat = video["stat"]
        self.stat = Stat(views: BiliFields.count(stat["view"]), likes: BiliFields.count(stat["like"]), coins: BiliFields.count(stat["coin"]),
                         favorites: BiliFields.count(stat["favorite"]), replies: BiliFields.count(stat["reply"]),
                         shares: BiliFields.count(stat["share"]))
    }

    private static func size(_ value: JSONValue) -> MediaDetail.Size? {
        guard let wide = BiliFields.count(value["width"]), let tall = BiliFields.count(value["height"]), wide > 0, tall > 0 else { return nil }
        return value["rotate"].int == 1 ? .init(width: tall, height: wide) : .init(width: wide, height: tall)
    }
}
