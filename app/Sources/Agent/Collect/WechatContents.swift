import Foundation

// 每篇公众号文章交给资料库的那一份（Contents）：内容.md 给 AI 读（公众号这条线第 02 张，规格「内容.md」）。开头两条横线夹住来源、公众号、署名、发布、保存、原文链接、
// 原创标记、付费文章只存了试读部分（第 07 张；没有署名、不是原创、不是没买的付费文章的不写那一行）；下面是标题，再下面是正文（HTMLToMarkdown 从插件交来的整页的正文区转，不另取一遍）。
// 封面不在正文里，不写进来（重新排版照 内容.md 核对图一张不少，写进来就逼着排版多放一张原文没有的图）；它只是列表那一行的图，照样要下载。
// 图片编号：封面是 1，正文的图按在 md 里出现的顺序往下编，同一张图出现几次只编一个号；md 里写相对路径，不下载的由资料库换成原地址（Library.linking）。
// 小绿书的「封面」就是第一张图（WechatArticle.listCover），微信另给的那张方块封面不下、不记。
// 原版.html 也在这里一起生成（WechatOriginal，第 03 张）：先转 内容.md 再写原版，两份的图共用一套编号（原版里 内容.md 没有的图接着往下编）。
// 原版里的视频（第 23 张）排在所有图后面接着编号，记成 视频/<编号>.mp4（WechatVideoFile）：内容.md 不写它们，原版里照旧是微信那个小部件，
// 点了由窗口放（存好的放本机那份，没存的去微信现取）；下不下照设置「下载媒体」公众号那一行的视频那格。
// 转好的视频文字（视频转文字第 07 张）写在正文后面（「视频文字」一节，几段视频标第几个，Transcripts.markdown），也进两种搜索。
// 这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum WechatContents {
    /// 列表那一行的封面：页面没给尺寸，照公众号封面的标准比例（2.35:1）先排，列表本来就按格子裁（小绿书照第一张图的，WechatArticle.coverSize）
    static let coverSize = (width: 900, height: 383)
    /// 没买的付费文章开头的那一行；详情照它标「只存了试读部分」（Library.savedArticle）
    static let trialLine = "付费: 仅保存了试读部分"
    /// 没写摘要时拿正文开头顶上，最多这么多个字
    static let summaryLength = 120

    /// 正文读不懂抛 XHTML.Unreadable（收件时先试过一遍，拒收了；重写时碰上说明原始数据坏了）
    static func render(_ article: WechatArticle, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) throws -> Contents {
        let images = Images()
        let cover = article.listCover.map(images.name)
        var lines = ["---", "来源: " + (article.isPictures ? Source.wechatNote : Source.wechat).folder, "公众号: \(FrontMatter.quoted(article.account))"]
        if !article.byline.isEmpty { lines.append("署名: \(FrontMatter.quoted(article.byline))") }
        lines += ["发布: \(LocalTime.minute(article.published, timeZone))", "保存: \(LocalTime.minute(saved, timeZone))", "链接: \(article.url)"]
        if article.original { lines.append("原创: 是") }
        if article.trial { lines.append(trialLine) }
        lines += ["---", "", "# " + HTMLToMarkdown.escaped(article.title)]
        let page = try article.whole(timeZone)
        let body = HTMLToMarkdown.convert(page.body) { "图片/" + images.name($0) }
        if !body.lines.isEmpty { lines += [""] + body.lines }

        // 小绿书不写原版（第 08 张），用图文的详情
        let original = article.isPictures ? nil : WechatOriginal.page(page.root, title: article.title) { "图片/" + images.name($0) }

        let videos = original.map(WechatVideoFile.videos(inOriginal:)) ?? []
        let videoFiles = videos.enumerated().map { index, video in
            Contents.File(name: "\(images.count + index + 1).mp4", url: WechatVideoFile.address(video), kind: .video)
        }
        let transcripts = annotations.transcripts
        let addresses = videoFiles.map(\.url)
        let transcribed = transcripts.markdown(videos: addresses)
        if !transcribed.isEmpty { lines += [""] + transcribed }
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: images.files(listed: article.listCover) + videoFiles)
        contents.original = original
        // 短文（第 08 张）不用页面的摘要（多半就是整段字），从标题后面接着取，列表那一行不把第一行写两遍
        let summary = article.words.map { Self.lead(WechatTextPost.afterTitle($0, title: article.title)) }
            ?? (article.summary.isEmpty ? Self.lead(body.plain) : article.summary)
        let size = article.coverSize
        contents.preview = ListPreview(authorName: article.account,
                                       media: cover.map { [.init(name: $0, kind: .image, width: size.width, height: size.height)] } ?? [],
                                       summary: summary.isEmpty ? nil : summary)
        if case .pictures(let pictures, _) = article.kind { contents.preview?.noteCount = pictures.count }
        contents.avatars = article.avatar.map { [Contents.Avatar(authorId: article.accountId, url: $0)] } ?? []
        // 关键词搜索：公众号名、署名、标题、摘要、正文、视频文字；按意思搜：标题连正文一块（长的由 Passages 切）、每段视频的文字一块，图另算
        contents.search = ([article.account, article.byline, article.title, article.summary, body.plain] + transcripts.searchText(videos: addresses))
            .filter { !$0.isEmpty }.joined(separator: "\n")
        contents.passages = Passages.make(body: [article.title + "\n" + body.plain] + transcripts.passages(videos: addresses), comments: [])
            + Passages.media(contents.files)
        return contents
    }

    /// 正文开头一段（几块并成一行），截到 summaryLength 个字
    private static func lead(_ plain: String) -> String {
        let line = plain.split(whereSeparator: \.isNewline).joined(separator: " ")
        return line.count > summaryLength ? String(line.prefix(summaryLength)) + "…" : line
    }

    /// 按出现顺序给图编号：同一个地址只编一个号
    private final class Images {
        private var order: [String] = []
        private var names: [String: String] = [:]

        func name(_ url: String) -> String {
            if let name = names[url] { return name }
            order.append(url)
            let name = "\(order.count).webp"
            names[url] = name
            return name
        }

        /// 编了几个号（视频接着往下编）
        var count: Int { order.count }

        /// 要下载的图；封面要缩略图（列表那一行显示它）
        func files(listed cover: String?) -> [Contents.File] {
            order.map { url in Contents.File(name: names[url]!, url: url, kind: .image, listed: url == cover) }
        }
    }
}
