import Foundation
import Shared

/// Reddit 的收件适配器（Reddit这条线第 02 张）：一篇帖子是一条收藏，按帖子编号认（帖子页、版块和首页的列表里存的都是同一条）。
/// 作者编号就是用户名（Reddit 的用户名不能改；文件夹 收藏/Reddit/@用户名/）。评论是页面上已经显示的（插件不另去要），楼主回的标出来。
/// 列表里存的没有评论；点开帖子重新抓取照那一回的换掉（评论、赞数以最新的为准）。帖子的字、评论读不懂（XHTML 坏了）的拒收。
struct RedditAdapter: SourceAdapter {
    /// 原图、视频地址的开头（检查换成自己的假图片服务，FakeReddit.sources）
    var imageHost = RedditPost.imageHost
    var videoHost = RedditPost.videoHost

    /// 原始数据里那一篇（raw 是插件交来的 { post, comments }）
    private func parsed(_ raw: JSONValue) throws(Rejection) -> RedditPost {
        try RedditPost(raw, imageHost: imageHost, videoHost: videoHost)
    }

    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard request.kind == .post else { throw .badRequest("Reddit 的收件请求只能是帖子") }
        let post = try parsed(request.raw)
        guard request.rootId == post.id else { throw .badRequest("收件请求的编号和 Reddit 帖子的编号对不上") }
        do { _ = try RedditContents.render(post, saved: Date(), timeZone: .current) } catch {
            throw .badRequest("Reddit 帖子的字读不懂，请刷新页面后重试")
        }
        let file: JSONValue = .object([
            "version": .int(1),
            "source": .string(Source.reddit.id),
            "id": .string(post.id),
            "page_url": .string(request.pageURL),
            "captured_at": .string(request.capturedAt),
            "raw": request.raw,
        ])
        return Capture(source: .reddit, sourceId: post.id, action: request.action, url: post.url,
                       authorId: post.author, authorHandle: post.author, published: post.created,
                       lead: post.title, leadFallback: "帖子", memberIds: [post.id],
                       // 重新抓取照这次的换掉：新显示出来的评论、赞数以最新的为准
                       rawData: { _ in file },
                       contents: { raw, saved, timeZone, annotations in
                           try RedditContents.render(try parsed(raw["raw"]), saved: saved, timeZone: timeZone,
                                                     annotations: annotations)
                       })
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        try RedditContents.render(try parsed(raw["raw"]), saved: saved, timeZone: timeZone, annotations: annotations)
    }

    /// 能删的评论（第 11 张工单那一套）：照页面先后平铺，楼主写的算作者本人
    func comments(in raw: JSONValue) -> [Source.Comment]? {
        guard let post = try? parsed(raw["raw"]) else { return nil }
        func flat(_ comments: [RedditPost.Comment]) -> [Source.Comment] {
            comments.flatMap { [Source.Comment(id: $0.id, byAuthor: $0.author == post.author)] + flat($0.replies) }
        }
        return flat(post.comments)
    }

    /// 只拿掉这几条自己；回它们的照留（挂不回去的当最外层，RedditPost.tree）
    func removing(_ ids: Set<String>, from raw: JSONValue) -> JSONValue {
        guard !ids.isEmpty, case .object(var file) = raw, case .object(var inner) = file["raw"] ?? .null,
              let comments = inner["comments"]?.array else { return raw }
        inner["comments"] = .array(comments.filter { !ids.contains($0["id"].string ?? "") })
        file["raw"] = .object(inner)
        return .object(file)
    }

    func authorURL(id: String, handle: String) -> String { RedditPost.host + "/user/" + handle + "/" }

    /// 视频帖的视频（第 04 张）能转文字：认它的地址是 DASH 清单（内容.md、下载记录记的那个）；没下的只为转文字临时拿最小那档
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] {
        guard let post = try? parsed(raw["raw"]), let video = post.video else { return [] }
        let text = (try? RedditContents.markdown(post.body).plain) ?? ""
        return [SpeechVideo(url: video.manifest, smallest: video.manifest + "#" + DashVideo.smallestMark,
                            post: TranscriptTidier.Post(author: post.author, text: text, title: post.title, place: .reddit))]
    }

    /// 内容.md 里没下的视频写在线放的 HLS（记的 DASH 清单别处放不了）；图照原图地址
    func contentsLink(_ url: String) -> String {
        guard url.hasSuffix("/" + DashVideo.manifestName) else { return url }
        return String(url.dropLast(DashVideo.manifestName.count)) + "HLSPlaylist.m3u8"
    }

    /// 翻译：帖子的标题和原帖一回，评论各自一回（RedditTranslation）
    func translationUnits(in raw: JSONValue, part: String) throws -> [TranslationUnit] {
        try RedditTranslation.units(try parsed(raw["raw"]), part: part)
    }

    func detail(_ raw: JSONValue, saved: Date, lookup: DetailLookup, avatars: ([String]) throws -> [String: String]) throws -> DetailParts? {
        guard let post = try? parsed(raw["raw"]) else { return nil }
        func everyone(_ comments: [RedditPost.Comment]) -> [String] { comments.flatMap { [$0.author] + everyone($0.replies) } }
        var lookup = lookup
        lookup.avatars = try avatars(Set([post.author] + everyone(post.comments)).filter { !$0.isEmpty }.sorted())
        return try RedditDetail.detail(post, lookup: lookup)
    }
}
