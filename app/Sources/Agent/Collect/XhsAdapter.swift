import Foundation

/// 小红书的收件适配器（小红书这条线第 02 张）：一篇笔记是一条收藏，按笔记编号认（点开的那一层、直接打开的笔记页都是同一篇）。
/// 作者编号用小红书的用户编号，名字用昵称（文件夹 收藏/小红书/@昵称/）。评论是页面上已经显示的（插件不另去要），作者自己回的标出来。
/// 视频笔记（第 06 张）：封面（图片的第一张）和视频（XhsVideo 挑的那档）；读不出视频的拒收，不存成一条没有视频的。
struct XhsAdapter: SourceAdapter {
    /// 原图从哪取：正式的是小红书的原图域名；检查换成本机的假图片服务，看图片照「下载媒体」下到资料库（第 03 张）
    var imageHost = XhsNote.imageHost

    func contentsLink(_ url: String) -> String { XhsImageLink.readable(url) }

    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard request.kind == .note else { throw .badRequest("小红书的收件请求只能是笔记") }
        let note = try XhsNote(request.raw, imageHost: imageHost)
        guard request.rootId == note.id else { throw .badRequest("收件请求的编号和小红书笔记的编号对不上") }
        guard !note.isVideo || note.video != nil else { throw .badRequest("这篇视频笔记没有读到视频，请刷新页面后重试") }
        guard !note.images.isEmpty else {
            throw .badRequest(note.isVideo ? "这篇视频笔记没有读到封面，请刷新页面后重试" : "这篇小红书笔记没有读到图片，请刷新页面后重试")
        }
        let file: JSONValue = .object([
            "version": .int(1),
            "source": .string(Source.xhs.id),
            "id": .string(note.id),
            "page_url": .string(request.pageURL),
            "captured_at": .string(request.capturedAt),
            "raw": request.raw,
        ])
        return Capture(source: .xhs, sourceId: note.id, action: request.action, url: note.url,
                       authorId: note.authorId, authorHandle: note.authorName, published: note.published,
                       lead: note.title.isEmpty ? note.text : note.title, leadFallback: "笔记", memberIds: [note.id],
                       // 重新抓取照这次的换掉：作者改过的、新显示出来的评论以最新的为准
                       rawData: { _ in file },
                       contents: { raw, saved, timeZone, annotations in try rendered(raw, saved: saved, timeZone: timeZone, annotations: annotations) })
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        try rendered(raw, saved: saved, timeZone: timeZone, annotations: annotations)
    }

    private func rendered(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws(Rejection) -> Contents {
        try XhsContents.render(try XhsNote(raw["raw"], imageHost: imageHost), saved: saved, timeZone: timeZone, annotations: annotations)
    }

    /// 视频笔记的那个视频（视频转文字第 07 张）：没下时临时拿最小的一档（各档存的都是不带签名、隔几天还取得到的地址，XhsVideo）；
    /// 交给整理的模型看标题和正文
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] {
        guard let note = try? XhsNote(raw["raw"], imageHost: imageHost), let video = note.video else { return [] }
        let post = TranscriptTidier.Post(author: note.authorName, text: note.text, title: note.title.isEmpty ? nil : note.title, place: .xhs)
        return [SpeechVideo(url: video.preferred.url, smallest: video.variants.first?.url, post: post)]
    }

    func authorURL(id: String, handle: String) -> String { XhsNote.host + "/user/profile/" + id }

    func saves(in raw: JSONValue) -> Int? { (try? XhsNote(raw["raw"], imageHost: imageHost))?.collects }
}
