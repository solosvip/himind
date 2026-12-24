import Foundation
import Shared

/// 普通网页的收件适配器（网页这条线第 02 张）：一个网址是一条收藏（WebLink 定哪些网址算同一个）。
/// 「作者」是网站：编号、文件夹用域名（收藏/网页/@sspai.com/），不用网站自己写的名字——同一个网站有的页写、有的页不写，名字会变；
/// 列表、详情里显示网站自己写的名字。写文章的人记在 内容.md 里，能搜到。
struct WebAdapter: SourceAdapter {
    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard request.kind == .article else { throw .badRequest("网页的收件请求只能是文章") }
        let page = try WebPage(request.raw)
        guard request.rootId == page.link.key else { throw .badRequest("收件请求的编号和网页的网址对不上，请更新插件和 himind 后重试") }
        do { _ = try WebContents.render(page, saved: Date(), timeZone: .current) } catch {
            throw .badRequest("网页的正文读不懂，请刷新页面后重试")
        }
        let file: JSONValue = .object([
            "version": .int(1),
            "source": .string(Source.web.id),
            "id": .string(page.link.key),
            "page_url": .string(request.pageURL),
            "captured_at": .string(request.capturedAt),
            "raw": request.raw,
        ])
        // 项目主页该存成 GitHub 项目：插件没认出来（页面改版了，或者插件还是旧的）才会到这里
        if GitHubLink(page.link.url) != nil { AgentLog.write("GitHub 项目主页没认出项目编号，存成了网页") }
        return Capture(source: .web, sourceId: page.link.key, action: request.action, url: page.link.url,
                       authorId: page.link.siteId, authorHandle: page.link.host,
                       // 没写发布时间的，文件夹名、排先后照存的时候算；详情和 内容.md 不写发布时间
                       published: page.published ?? Date(),
                       lead: page.title, leadFallback: "网页", memberIds: [page.link.key],
                       // 重新抓取照这次的整页换掉：网页会改，最新的为准
                       rawData: { _ in file },
                       contents: { raw, saved, timeZone, annotations in
                           try self.contents(raw, saved: saved, timeZone: timeZone, annotations: annotations)
                       })
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        try WebContents.render(try WebPage(raw["raw"]), saved: saved, timeZone: timeZone, annotations: annotations)
    }

    func authorURL(id: String, handle: String) -> String { "https://" + handle }

    /// 翻译（网页这条线第 06 张）：正文按段翻（WebTranslation）
    func translationUnits(in raw: JSONValue, part: String) throws -> [TranslationUnit] {
        try WebTranslation.units(try WebContents.article(try WebPage(raw["raw"])), part: part)
    }

    /// 详情的「正文」要翻译时照它画：标题、按段分好的正文（图换成窗口能读的地址），翻过的带着译文。窗口平时照 内容.md 画正文，不走这里
    func detail(_ raw: JSONValue, saved: Date, lookup: DetailLookup, avatars: ([String]) throws -> [String: String]) throws -> DetailParts? {
        let page = try WebPage(raw["raw"])
        let article = try WebContents.article(page)
        let files = lookup.files.compactMapValues { $0.src ?? $0.url }
        let shown = { (text: String) in Library.linking(text, remote: files) }
        let translation = WebTranslation.translation(article, lookup.translations).map { found in
            var linked = found
            linked.blocks = found.blocks.map { $0.map(shown) }
            return linked
        }
        let site = page.link.siteId
        let root = ItemDetail.Post(id: page.link.key, url: page.link.url, authorHandle: page.link.host, authorName: page.site,
                                   avatar: try avatars([site])[site], text: "", publishedAt: page.published, stats: nil, media: [],
                                   article: .init(title: article.title, cover: nil, blocks: article.blocks.map { .init(kind: .markdown, text: shown($0)) }),
                                   translatable: WebTranslation.translatable(article) ? true : nil,
                                   translation: translation.map { .init(text: "", article: $0) })
        return DetailParts(root: root)
    }

    /// 详情开头写的作者、发布时间，认没认出正文；原始数据读不懂是 nil
    static func facts(in raw: JSONValue) -> SavedArticle.Page? {
        guard let page = try? WebPage(raw["raw"]) else { return nil }
        return SavedArticle.Page(byline: page.byline.isEmpty ? nil : page.byline, published: page.published, recognized: page.recognized)
    }
}
