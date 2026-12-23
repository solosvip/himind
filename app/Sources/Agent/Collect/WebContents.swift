import Foundation

// 每个网页交给资料库的那一份（Contents，网页这条线第 02 张）：内容.md 给 AI 读。开头两条横线夹住来源、网站、作者、发布、保存、链接
// （网页没写的不写那一行）；没认出正文的写明下面是整页的字；再下面是标题和正文（HTMLToMarkdown 从插件交来的正文转）。
// 图按在正文里出现的先后编号，照设置「下载媒体」网页那一行下，没存好的写原地址（Source.remoteUntilStored）。
// 列表那一行：标题、网页自己的简介（没写的是正文开头）、网站的名字和图标；右边的缩略图用网页的封面。
// 没写封面的、封面是全站统一宣传图的（插件不交）、写了可取不到的，用存好的原版拍第一屏（CoverShot，网页这条线第 10 张）；
// 原版没有、拍不成的才退回正文第一张图，再没有就没有图。
// 那一张是列表的样子，不管「下载媒体」勾没勾都存一份（Contents.File.always，网页这条线第 07 张）：有的网站不许别处直接引用它的图，
// 照原地址画是一块空白。
// 封面不在正文里的不写进 内容.md，也不算进按意思搜图片（多半是网站统一的宣传图），只给列表用。
// 翻过的（WebTranslation）正文后面加「译文」一节，列表那一行换成译文、译文也进要搜的字（网页这条线第 06 张）。
// 这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum WebContents {
    /// 没认出正文时开头多的那一行
    static let wholePageLine = "正文: 未识别出正文，以下为整页可见的文字"
    static let summaryLength = 120
    /// 网页不说封面多大：照分享图常见的比例先排，列表本来就按格子裁
    static let coverSize = (width: 1200, height: 630)

    /// 正文读不懂抛 XHTML.Unreadable
    static func render(_ page: WebPage, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) throws -> Contents {
        let images = Images()
        let body = try converted(page, images)
        let article = WebTranslation.Article(title: page.title, blocks: MarkdownBlocks.split(body.lines))
        let translations = annotations.translations
        // 网页自己给的封面取不到的当没给
        let own = page.cover == annotations.lostCover ? nil : page.cover
        let listed = own ?? CoverShot.address(fallback: images.first)
        let inBody = images.contains(listed)
        let cover = images.name(listed)

        var lines = ["---", "来源: " + Source.web.folder, "网站: \(FrontMatter.quoted(page.site))"]
        if !page.byline.isEmpty { lines.append("作者: \(FrontMatter.quoted(page.byline))") }
        if let published = page.published { lines.append("发布: \(LocalTime.minute(published, timeZone))") }
        lines += ["保存: \(LocalTime.minute(saved, timeZone))", "链接: \(page.link.url)"]
        if !page.recognized { lines.append(wholePageLine) }
        lines += ["---", "", "# " + HTMLToMarkdown.escaped(page.title)]
        if !body.lines.isEmpty { lines += [""] + body.lines }
        lines += WebTranslation.markdown(article, translations)

        let files = images.order.enumerated().map { index, url in
            Contents.File(name: Images.name(index), url: url, kind: .image, listed: url == listed, poster: url == listed && !inBody,
                          always: url == listed)
        }
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: files)
        let translated = WebTranslation.blocks(article, translations).map(MarkdownPlain.text).filter { !$0.isEmpty }
        let summary = !translated.isEmpty ? lead(translated.joined(separator: "\n")) : page.summary.isEmpty ? lead(body.plain) : lead(page.summary)
        contents.translatedLead = WebTranslation.title(article, translations)
        contents.preview = ListPreview(authorName: page.site, media: [.init(name: cover, kind: .image, width: coverSize.width, height: coverSize.height)],
                                       summary: summary.isEmpty ? nil : summary)
        contents.avatars = page.icon.map { [Contents.Avatar(authorId: page.link.siteId, url: $0)] } ?? []
        // 关键词搜索：网站的名字和域名、作者、标题、简介、正文；按意思搜：标题连正文一块（长的由 Passages 切），图另算
        contents.search = ([page.site, page.link.host, page.byline, page.title, page.summary, body.plain, contents.translatedLead ?? ""] + translated)
            .filter { !$0.isEmpty }.joined(separator: "\n")
        contents.passages = Passages.make(body: [page.title + "\n" + body.plain], comments: []) + Passages.media(files)
        return contents
    }

    /// 标题和按段分好的正文（翻译、详情照它按段对）
    static func article(_ page: WebPage) throws -> WebTranslation.Article {
        WebTranslation.Article(title: page.title, blocks: MarkdownBlocks.split(try converted(page, Images()).lines))
    }

    private static func converted(_ page: WebPage, _ images: Images) throws -> HTMLToMarkdown.Result {
        page.content.allSatisfy(\.isWhitespace) ? .init(lines: [], plain: "") : try HTMLToMarkdown.convert(page.content) { "图片/" + images.name($0) }
    }

    /// 开头一段（几块并成一行），截到 summaryLength 个字
    private static func lead(_ plain: String) -> String {
        let line = plain.split(whereSeparator: \.isNewline).joined(separator: " ")
        return line.count > summaryLength ? String(line.prefix(summaryLength)) + "…" : line
    }

    /// 按出现先后给图编号：同一个地址只编一个号
    private final class Images {
        private(set) var order: [String] = []
        var first: String? { order.first }

        static func name(_ index: Int) -> String { "\(index + 1).webp" }
        func contains(_ url: String) -> Bool { order.contains(url) }

        func name(_ url: String) -> String {
            if let index = order.firstIndex(of: url) { return Self.name(index) }
            order.append(url)
            return Self.name(order.count - 1)
        }
    }
}
