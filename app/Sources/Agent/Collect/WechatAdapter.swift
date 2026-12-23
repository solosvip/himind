import Foundation

/// 公众号的收件适配器（公众号这条线第 02 张）：一篇文章是一条收藏，按「公众号编号＋消息编号＋第几篇」认（短链接、长链接打开都是同一篇）。
/// 作者是公众号：编号用公众号编号，名字用公众号名（文件夹 收藏/公众号/@公众号名/）；署名另记在 内容.md 里，不当作者。
/// 没有评论区，不出翻译；详情（原版）在第 03 张。文章里的视频能转文字（视频转文字第 07 张）。只有字的短文（第 08 张）也是一条，原版照普通图文的样子拼（WechatTextPost）。
/// 小绿书（第 08 张）分到自己的来源（第 19 张，Source.wechatNote，文件夹 收藏/小绿书/@公众号名/），插件那边照旧说 wechat。
struct WechatAdapter: SourceAdapter {
    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard request.kind == .article else { throw .badRequest("公众号的收件请求只能是文章") }
        let article = try WechatArticle(request.raw)
        guard request.rootId == article.key else { throw .badRequest("收件请求的编号和公众号文章的编号对不上") }
        // 正文读不懂的这时就拒收，不等写 内容.md 时才出错（多转一遍，一篇文章几毫秒）
        do { _ = HTMLToMarkdown.convert(try article.whole(.current).body) { $0 } } catch {
            throw .badRequest("公众号文章的正文读不懂，请更新插件和 himind 后重试")
        }
        let source: Source = article.isPictures ? .wechatNote : .wechat
        let file: JSONValue = .object([
            "version": .int(1),
            "source": .string(source.id),
            "id": .string(article.key),
            "page_url": .string(request.pageURL),
            "captured_at": .string(request.capturedAt),
            "article": request.raw,
        ])
        return Capture(source: source, sourceId: article.key, action: request.action, url: article.url,
                       authorId: article.accountId, authorHandle: article.account, published: article.published,
                       lead: article.title, leadFallback: "文章", memberIds: [article.key],
                       // 重新抓取照这次的整篇换掉：文章发出去以后作者还能改，最新的为准
                       rawData: { _ in file },
                       contents: { raw, saved, timeZone, annotations in try self.contents(raw, saved: saved, timeZone: timeZone, annotations: annotations) })
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        try WechatContents.render(try WechatArticle(raw["article"]), saved: saved, timeZone: timeZone, annotations: annotations)
    }

    /// 文章里的几段视频（视频转文字第 07 张），照原版里的先后：记的不是能直接要的地址（WechatVideoFile），没下时临时拿由 MediaFetcher 去文章页现取；
    /// 交给整理的模型看标题和摘要（没写摘要的是正文开头）
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] {
        guard let article = try? WechatArticle(raw["article"]),
              let contents = try? WechatContents.render(article, saved: Date(), timeZone: .current) else { return [] }
        let post = TranscriptTidier.Post(author: article.account, text: contents.preview?.summary ?? article.summary, title: article.title, place: .wechat)
        return contents.files.filter { $0.kind == .video }.map { SpeechVideo(url: $0.url, post: post) }
    }

    /// 公众号的主页在浏览器里打不开（要在微信里看），没有可给的地址
    func authorURL(id: String, handle: String) -> String { "" }
}
