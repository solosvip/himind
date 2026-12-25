import Foundation

/// 向 Instagram 要一条公开的帖子（Instagram这条线第 08 张）：不登录、不带任何用户信息，打开它的帖子页，页面里写着这一条和十来条评论，
/// 读成和插件交来的一个样（InsKeep）。2026-12-25 照真网站的回话写的：
/// - 要像浏览器打开网页那样说明是「打开一页」（Sec-Fetch-…），不说的只给一张「出错了」；
/// - 删掉的、要登录才看得到的，回的都是同一张「出错了」（200），分不出是哪种；
/// - 用了别人的歌的短视频，不登录给的没有声音：不收，请用户在 Chrome 里打开；
/// - 被叫去登录就是嫌太快了，由叫的地方停下来等，不想办法绕。
struct InsClient: Sendable {
    enum Trouble: Error, Equatable {
        /// 删掉了，或者要登录才看得到
        case hidden
        /// 配乐不登录拿不到，视频没有声音
        case mute
        /// 页面里没有要的那一份
        case unreadable
        case tooFast
        /// Instagram 自己出错
        case down
        case offline
    }

    private static let opening = ["Sec-Fetch-Mode": "navigate", "Sec-Fetch-Dest": "document", "Sec-Fetch-Site": "none"]
    private let pages: PublicPages

    init(network: URLSessionConfiguration, endpoints: PublicPages.Endpoints = .live) {
        pages = PublicPages(network: network, endpoints: endpoints)
    }

    static func page(_ code: String) -> String { InsPost.host + "/p/" + code + "/" }

    /// 这一条的 { media, comments }
    func read(_ code: String) async throws(Trouble) -> JSONValue {
        guard let url = URL(string: Self.page(code)) else { throw .unreadable }
        guard let (data, reply) = await pages.get(url, accept: "text/html,application/xhtml+xml", headers: Self.opening) else { throw .offline }
        switch reply.statusCode {
        case 200: break
        case 300..<400, 401, 403, 429: throw .tooFast
        case 404, 410: throw .hidden
        default: throw .down
        }
        let html = String(decoding: data, as: UTF8.self)
        var media: JSONValue?, comments: [JSONValue] = []
        for part in Self.written(in: html) { Self.look(in: part, for: code, &media, &comments) }
        guard let media else { throw html.contains("httpErrorPage") ? .hidden : .unreadable }
        var seen = Set<String>()
        comments = comments.filter { one in one["pk"].string.map { seen.insert($0).inserted } ?? true }
        if media["has_audio"] == .bool(false), media["clips_metadata"]["music_info"].isObject { throw .mute }
        return InsKeep.trimmed(.object(["media": media, "comments": .array(comments)]))
    }

    /// 写在页面里的几份数据里，有帖子、有评论的那几份
    private static func written(in html: String) -> [JSONValue] {
        html.components(separatedBy: "<script type=\"application/json\"").dropFirst().compactMap { piece in
            guard piece.contains("\"taken_at\"") || piece.contains("\"comment_like_count\""), let start = piece.firstIndex(of: ">"),
                  let end = piece.range(of: "</script>")?.lowerBound, start < end else { return nil }
            return try? JSONValue.parse(Data(piece[piece.index(after: start)..<end].utf8))
        }
    }

    /// 外面套着好多层、名字常换：照样子认，和插件的 页面数据.js 一样
    private static func look(in value: JSONValue, for code: String, _ media: inout JSONValue?, _ comments: inout [JSONValue]) {
        if let list = value.array {
            for one in list { look(in: one, for: code, &media, &comments) }
            return
        }
        guard case .object(let fields) = value else { return }
        if fields["taken_at"]?.int != nil, fields["code"]?.string != nil {
            if media == nil, fields["code"]?.string == code { media = value }
        } else if fields["text"]?.string != nil, fields["comment_like_count"] != nil {
            comments.append(value)
        }
        for child in fields.values where child.isObject || child.array != nil { look(in: child, for: code, &media, &comments) }
    }
}
