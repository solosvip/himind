import Foundation

/// 插件交来的一条 Instagram（Instagram这条线第 02 张）：raw 是 { media, comments }，照网页自己的数据原样（只留 InsKeep 那几样）。
/// 字段 2026-12-24 在不登录的公开帖子上核对过（单张图、多张图、有原声的短视频）；多张图里夹着视频的、登录以后的还没见过真的。
/// 这里读成资料库要的样子；Instagram 改了字段名，只改这一份。
struct InsPost: Sendable {
    struct Video: Sendable, Equatable {
        /// 带签名的地址，画面和声音在一个文件里
        let url: String
        let width: Int
        let height: Int
        /// 多长（秒，至少 1）；页面没写是 nil
        let seconds: Int?
        /// 页面说没有声音（配乐因为版权被去掉的）
        let silent: Bool
    }

    /// 一张图，或者一段视频和它的封面
    struct Medium: Sendable, Equatable {
        /// Instagram 给这一张的编号
        let key: String
        /// 图、视频封面带签名的地址，最大的那一档
        let picture: String
        let width: Int
        let height: Int
        let video: Video?
    }

    struct Comment: Sendable, Equatable {
        let id: String
        let authorId: String
        let name: String
        let avatar: String?
        let text: String
        let time: Date?
        let likes: Int?
        let byAuthor: Bool
        var replies: [Comment] = []
        /// 还有几条回复存的时候页面上没展开
        var more = 0
    }

    static let host = "https://www.instagram.com"

    let code: String
    let text: String
    let topics: [String]
    let published: Date
    let authorId: String
    /// 账号（@ 后面那一串）
    let handle: String
    /// 作者写的名字；没写的用账号
    let authorName: String
    let avatar: String?
    /// 一起发布的别的账号
    let coauthors: [String]
    let location: String
    /// 「歌名 - 歌手」；没有配乐的、用自己原声的是空的
    let music: String
    /// 作者藏起来的是 nil
    let likes: Int?
    let views: Int?
    let commentCount: Int?
    /// 照页面上的先后；读不出图的不在里面，和 mediaCount 对不上就是有漏的
    let media: [Medium]
    let mediaCount: Int
    /// 单独一段视频（Reels 和以前的视频帖）
    let isVideo: Bool
    let isReel: Bool
    let comments: [Comment]

    var url: String { Self.host + (isReel ? "/reel/" : "/p/") + code + "/" }
    /// 「名字（@账号）」；没写名字的只有账号
    var byline: String { authorName == handle ? "@" + handle : "\(authorName)（@\(handle)）" }

    /// allowsLocal：检查里图从本机的假图片服务取；正式的只认网上的 https 地址
    init(_ raw: JSONValue, allowsLocal: Bool = false) throws(Rejection) {
        let post = raw["media"], user = post["user"]
        guard let code = post["code"].string, code.wholeMatch(of: /[A-Za-z0-9_\-]{5,60}/) != nil else {
            throw .badRequest("没有读到这条 Instagram 帖子的编号，请更新插件和 himind 后重试")
        }
        guard let time = post["taken_at"].int, let authorId = Self.number(user["pk"]) ?? Self.number(user["id"]),
              let handle = user["username"].string, handle.wholeMatch(of: /[A-Za-z0-9._]{1,60}/) != nil else {
            throw .badRequest("这条 Instagram 帖子缺了作者或发布时间，请更新插件和 himind 后重试")
        }
        self.code = code
        text = Self.line(post["caption"]["text"])
        var seen = Set<String>()
        topics = text.matches(of: /#([\p{L}\p{N}_]+)/).map { String($0.1) }.filter { seen.insert($0.lowercased()).inserted }
        published = Date(timeIntervalSince1970: Double(time))
        self.authorId = authorId
        self.handle = handle
        let name = Self.line(user["full_name"])
        authorName = name.isEmpty ? handle : name
        avatar = Self.link(user["profile_pic_url"], allowsLocal)
        coauthors = (post["coauthor_producers"].array ?? []).compactMap { $0["username"].string }.filter { !$0.isEmpty && $0 != handle }
        location = Self.line(post["location"]["name"])
        music = [post["clips_metadata"], post["music_metadata"]].lazy.map { Self.music($0, author: handle) }.first { !$0.isEmpty } ?? ""
        let hidden = post["like_and_view_counts_disabled"] == .bool(true)
        likes = hidden ? nil : Self.count(post["like_count"])
        views = hidden ? nil : Self.count(post["play_count"]) ?? Self.count(post["view_count"])
        commentCount = Self.count(post["comment_count"])
        let several = post["carousel_media"].array ?? []
        let items = several.isEmpty ? [post] : several
        media = items.enumerated().compactMap { index, item in Self.medium(item, at: index, allowsLocal) }
        mediaCount = items.count
        isVideo = several.isEmpty && Self.isVideo(post)
        isReel = post["product_type"].string == "clips"
        comments = Self.threads(raw["comments"].array ?? [], author: authorId, allowsLocal)
    }

    // MARK: - 图和视频

    private static func isVideo(_ raw: JSONValue) -> Bool { raw["media_type"].int == 2 || raw["video_versions"].array?.isEmpty == false }

    /// 视频读不出地址的整张不要（和 mediaCount 对不上，收件时拒收），不存成一张不会动的图
    private static func medium(_ raw: JSONValue, at index: Int, _ allowsLocal: Bool) -> Medium? {
        let candidates = (raw["image_versions2"]["candidates"].array ?? []).compactMap { one in
            link(one["url"], allowsLocal).map { (url: $0, width: count(one["width"]) ?? 0, height: count(one["height"]) ?? 0) }
        }
        // 不登录的页面不写每一档多大，头一个就是最大的
        let widest = candidates.enumerated().max { ($0.element.width, -$0.offset) < ($1.element.width, -$1.offset) }?.element
        guard let picture = widest?.url ?? link(raw["display_uri"], allowsLocal) else { return nil }
        // 写了多大的照拿到的这一档：原图 3072×4096 的，网页最大只给 1080×1440（2026-12-24 登录着看到的）
        let sized = widest.flatMap { $0.width > 0 && $0.height > 0 ? $0 : nil }
        let width = sized?.width ?? count(raw["original_width"]) ?? 0, height = sized?.height ?? count(raw["original_height"]) ?? 0
        let clip = isVideo(raw) ? video(raw, width: width, height: height, allowsLocal) : nil
        guard clip != nil || !isVideo(raw) else { return nil }
        // 编号有的写成「帖子_作者」：要前一半。都没有的用第几张，同一条帖子里的先后不会变
        let key = number(raw["pk"]) ?? raw["id"].string?.split(separator: "_").first.flatMap { number(.string(String($0))) } ?? "n\(index + 1)"
        return Medium(key: key, picture: picture, width: width, height: height, video: clip)
    }

    /// 写了宽高的挑最接近 720p 的；没写的要第一个（2026-12-24 看到的是 720p、画面声音在一起）
    private static func video(_ raw: JSONValue, width: Int, height: Int, _ allowsLocal: Bool) -> Video? {
        let versions = (raw["video_versions"].array ?? []).compactMap { one in
            link(one["url"], allowsLocal).map { (url: $0, width: count(one["width"]) ?? 0, height: count(one["height"]) ?? 0) }
        }
        let sized = versions.filter { $0.width > 0 && $0.height > 0 }
        guard let best = sized.min(by: { abs(min($0.width, $0.height) - 720) < abs(min($1.width, $1.height) - 720) }) ?? versions.first else { return nil }
        let known = best.width > 0 && best.height > 0
        return Video(url: best.url, width: known ? best.width : width, height: known ? best.height : height,
                     seconds: seconds(raw), silent: raw["has_audio"] == .bool(false))
    }

    /// 直接写着的秒数；没有就从分轨清单里读（mediaPresentationDuration="PT1M4.6S"）
    private static func seconds(_ raw: JSONValue) -> Int? {
        var found = raw["video_duration"].number
        if found == nil, let match = raw["video_dash_manifest"].string?.firstMatch(of: /mediaPresentationDuration="PT(?:(\d+)H)?(?:(\d+)M)?(?:([\d.]+)S)?"/) {
            found = (match.1.flatMap { Double($0) } ?? 0) * 3600 + (match.2.flatMap { Double($0) } ?? 0) * 60 + (match.3.flatMap { Double($0) } ?? 0)
        }
        return found.flatMap { $0 > 0 && $0 < 86_400 ? max(1, Int($0.rounded())) : nil }
    }

    /// 用了别人的歌、别人的原声才写；自己的原声不写
    private static func music(_ raw: JSONValue, author: String) -> String {
        let song = raw["music_info"]["music_asset_info"], sound = raw["original_sound_info"]
        let owner = line(sound["ig_artist"]["username"])
        let parts = song.isObject ? [line(song["title"]), line(song["display_artist"])]
            : owner.isEmpty || owner == author ? [] : [line(sound["original_audio_title"]), "@" + owner]
        return parts.filter { !$0.isEmpty }.joined(separator: " - ")
    }

    // MARK: - 评论

    /// 页面给的是平的一串，回复写着回的是哪一条（parent_comment_id）：排到那一条下面；那一条不在的单独列
    private static func threads(_ list: [JSONValue], author: String, _ allowsLocal: Bool) -> [Comment] {
        let all = list.compactMap { raw in comment(raw, author: author, allowsLocal).map { (comment: $0, parent: number(raw["parent_comment_id"])) } }
        let ids = Set(all.map(\.comment.id))
        let tops = Set(all.filter { one in one.parent.map { !ids.contains($0) } ?? true }.map(\.comment.id))
        let replies = Dictionary(grouping: all.filter { one in one.parent.map { tops.contains($0) } ?? false }, by: { $0.parent ?? "" })
        return all.filter { one in one.parent.map { !tops.contains($0) } ?? true }.map { one in
            var comment = one.comment
            comment.replies = (replies[comment.id] ?? []).map(\.comment)
            comment.more = max(0, comment.more - comment.replies.count)
            return comment
        }
    }

    /// 这条评论是谁写的
    static func writer(_ comment: JSONValue) -> String? { number(comment["user"]["pk"]) ?? number(comment["user"]["id"]) }

    private static func comment(_ raw: JSONValue, author: String, _ allowsLocal: Bool) -> Comment? {
        guard let id = number(raw["pk"]) ?? number(raw["id"]) else { return nil }
        let text = line(raw["text"]), user = raw["user"], who = writer(raw) ?? ""
        guard !text.isEmpty else { return nil }
        let name = line(user["username"])
        return Comment(id: id, authorId: who, name: name.isEmpty ? "Instagram 用户" : name, avatar: link(user["profile_pic_url"], allowsLocal), text: text,
                       time: raw["created_at"].int.map { Date(timeIntervalSince1970: Double($0)) },
                       likes: count(raw["comment_like_count"]).flatMap { $0 > 0 ? $0 : nil }, byAuthor: !who.isEmpty && who == author,
                       more: count(raw["child_comment_count"]) ?? 0)
    }

    // MARK: - 小工具

    /// 编号有时写成数、有时写成文字
    private static func number(_ value: JSONValue) -> String? {
        if let number = value.int { return String(number) }
        return value.string.flatMap { $0.wholeMatch(of: /\d{1,40}/) != nil ? $0 : nil }
    }

    /// 藏起来的数有时写成 -1
    private static func count(_ value: JSONValue) -> Int? { value.int.flatMap { $0 >= 0 ? Int(exactly: $0) : nil } }

    private static func line(_ value: JSONValue) -> String { (value.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 只认网上的 https 地址，不指着本机和局域网
    private static func link(_ value: JSONValue, _ allowsLocal: Bool) -> String? {
        guard let text = value.string, let url = URLComponents(string: text), let host = url.host else { return nil }
        if allowsLocal, url.scheme == "http", host == "127.0.0.1" { return text }
        return url.scheme == "https" && !PageButton.isLocal(host) ? text : nil
    }
}
