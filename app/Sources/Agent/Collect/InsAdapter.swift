import Foundation

/// Instagram 的收件适配器（Instagram这条线第 02 张）：一条帖子（单张图、多张图、短视频）是一条收藏，按网址里那一段编号认。
/// 作者编号用 Instagram 的用户编号，文件夹和主页用账号（收藏/Instagram/@账号/）。快拍、精选不收（2026-12-23 用户定）。
/// 评论是页面上已经显示的，插件不另去要。
struct InsAdapter: SourceAdapter {
    /// 检查里图和视频从本机的假图片服务取
    var allowsLocal = false

    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard request.kind == .post else { throw .badRequest("Instagram 的收件请求只能是帖子") }
        guard request.raw["media"]["product_type"].string != "story" else { throw .badRequest("暂不支持保存 Instagram 快拍") }
        guard request.raw["media"]["product_type"].string != "ad" else { throw .badRequest("Instagram 广告不保存") }
        let raw = InsKeep.trimmed(request.raw)
        let post = try InsPost(raw, allowsLocal: allowsLocal)
        guard request.rootId == post.code else { throw .badRequest("收件请求的编号和 Instagram 帖子的编号对不上") }
        guard post.media.count == post.mediaCount else {
            throw .badRequest(post.isVideo ? "这条 Instagram 短视频没有读到视频，请刷新页面后重试" : "这条 Instagram 帖子有图片或视频没有读到，请刷新页面后重试")
        }
        let file: JSONValue = .object([
            "version": .int(1),
            "source": .string(Source.ins.id),
            "id": .string(post.code),
            "page_url": .string(InsPost.host + "/p/" + post.code + "/"),
            "captured_at": .string(request.capturedAt),
            "raw": raw,
        ])
        return Capture(source: .ins, sourceId: post.code, action: request.action, url: post.url,
                       authorId: post.authorId, authorHandle: post.handle, published: post.published,
                       lead: post.text, leadFallback: post.isVideo ? "短视频" : "帖子", memberIds: [post.code],
                       rawData: { existing in Self.keepingComments(file, after: existing) },
                       contents: { raw, saved, timeZone, annotations in try contents(raw, saved: saved, timeZone: timeZone, annotations: annotations) })
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        let post = try InsPost(raw["raw"], allowsLocal: allowsLocal)
        guard !post.media.isEmpty else { throw Rejection.badRequest("这条 Instagram 帖子的原始数据里没有图片和视频") }
        return InsContents.render(post, saved: saved, timeZone: timeZone, annotations: annotations)
    }

    /// 能转文字的视频（第 07 张）：短视频那一段，几张里夹着的每一段；页面说没有声音的不列。记的是不变的地址（InsMedia），
    /// 没下的临时拿时和下载一样换成带签名的（MediaFetcher），过期了说重新抓取
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] {
        guard let post = try? InsPost(raw["raw"], allowsLocal: allowsLocal) else { return [] }
        let about = TranscriptTidier.Post(author: post.byline, text: post.text, title: nil, place: .ins)
        return post.media.filter { $0.video?.silent == false }.map { SpeechVideo(url: InsContents.address(of: $0, in: post), post: about) }
    }

    func authorURL(id: String, handle: String) -> String { InsPost.host + "/" + handle + "/" }

    /// 作者和留言的人：详情里头像用存在本机的那一份，网上的几天就失效
    func people(in raw: JSONValue) -> [String] {
        guard let post = try? InsPost(raw["raw"], allowsLocal: allowsLocal) else { return [] }
        return InsContents.avatars(post).map(\.authorId)
    }

    /// 记着的一张图、一段视频现在去哪下（带签名的地址）；这条里没有它是 nil
    func signed(_ media: InsMedia, in raw: JSONValue) -> String? {
        guard let post = try? InsPost(raw["raw"], allowsLocal: allowsLocal), let one = post.media.first(where: { $0.key == media.key }) else { return nil }
        return media.video ? one.video?.url : one.picture
    }

    /// 重新抓取时评论一条都没显示出来的，留着上一回存的
    private static func keepingComments(_ file: JSONValue, after existing: [JSONValue]) -> JSONValue {
        guard file["raw"]["comments"].array?.isEmpty != false, case .object(var fields) = file, case .object(var raw) = file["raw"],
              let before = existing.map({ $0["raw"]["comments"] }).last(where: { $0.array?.isEmpty == false }) else { return file }
        raw["comments"] = before
        fields["raw"] = .object(raw)
        return .object(fields)
    }
}
