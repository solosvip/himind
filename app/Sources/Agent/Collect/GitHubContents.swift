import Foundation
import Shared

// 每个 GitHub 项目交给资料库的那一份（Contents，GitHub这条线第 02 张）：内容.md 给 AI 读。开头两条横线夹住来源、作者、语言、许可证、星标、
// 话题、官网、保存时间、链接（没有的不写那一行）；再是名字、GitHub 上的原简介，最后「说明书」一节是 README 全文（GitHubReadme）。
// 中文介绍（GitHubIntro，第 06、08 张）写在原简介和说明书中间，有了它列表那句话写它的一句话，标签写在开头。翻过的（WebTranslation，和网页正文同一套，第 04 张）最后加「译文」一节：
// 简介、说明书的译文，列表那句话（没有中文介绍时）换成译文，译文也进要搜的字。
// 封面：另外换上的（ProjectCover，第 06 张）→ 项目自己传的 → 说明书里第一张像样的图 → 仓库里找来的截图（第 18 张，ShotFinder）→ 没有（窗口照编号画星图，第 03 张）。封面不管设置都下，说明书里的图默认也下（Source.keeps）。
// 这份由后台生成，收下、重新抓取时重写，手改会被覆盖。
enum GitHubContents {
    /// GitHub 上的分享图、照它做的封面都是 2:1
    static let coverSize = (width: 1280, height: 640)
    static let readmeTitle = "## 说明书"

    /// 说明书读不懂抛 XHTML.Unreadable
    static func render(_ project: GitHubProject, saved: Date, timeZone: TimeZone, annotations: Annotations = .none) throws -> Contents {
        let translations = annotations.translations, intro = annotations.intro
        let images = NumberedImages(vectors: true)
        let readme = try GitHubReadme(project.readme, of: project.link) { "图片/" + images.name($0) }
        let cover = annotations.cover ?? project.cover ?? readme.cover ?? annotations.shot
        let inReadme = cover.map(images.contains) ?? false
        let coverName = cover.map(images.name)

        var lines = ["---", "来源: " + Source.github.folder, "作者: \(FrontMatter.quoted(project.link.owner))"]
        if let language = project.language { lines.append("语言: \(FrontMatter.quoted(language))") }
        if let license = project.license { lines.append("许可证: \(FrontMatter.quoted(license))") }
        if let stars = project.stars { lines.append("星标: \(stars)") }
        if !project.topics.isEmpty { lines.append("话题: \(FrontMatter.quoted(project.topics.joined(separator: "、")))") }
        if let tags = intro.map(GitHubIntro.tags), !tags.isEmpty { lines.append("标签: \(FrontMatter.quoted(tags.joined(separator: "、")))") }
        if let website = project.website { lines.append("官网: \(website)") }
        if project.archived { lines.append("状态: 已归档，作者不再更新") }
        lines += ["保存: \(LocalTime.minute(saved, timeZone))", "链接: \(project.link.url)", "---", "", "# " + HTMLToMarkdown.escaped(project.link.name)]
        if !project.description.isEmpty { lines += ["", HTMLToMarkdown.plainLine(project.description)] }
        lines += intro.map(GitHubIntro.markdown) ?? []
        if !readme.lines.isEmpty { lines += ["", readmeTitle, ""] + readme.lines }
        // 没翻过的不用再理一遍说明书
        let article = translations.isEmpty ? WebTranslation.Article(title: "", blocks: []) : try self.article(project)
        lines += WebTranslation.markdown(article, translations)
        let chinese = WebTranslation.title(article, translations)

        let files = images.order.map { url in
            let isCover = url == cover
            return Contents.File(name: images.name(url), url: url, kind: .image, listed: isCover, poster: isCover && !inReadme, always: isCover)
        }
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: files)
        let stats = WindowAPI.Stats(replies: nil, reposts: project.forks.map(Int64.init), likes: project.stars.map(Int64.init), views: nil)
        let medium = coverName.map { [ListPreview.Medium(name: $0, kind: .image, width: coverSize.width, height: coverSize.height)] } ?? []
        let line = [intro?.line, chinese].compactMap { $0 }.first { !$0.isEmpty } ?? project.description
        // 没写简介的写成空的、不是不写：网页看有没有这一样认它是一篇有版块的，不写的话语言跟着丢
        contents.preview = ListPreview(authorName: project.link.owner, media: medium, stats: stats,
                                       summary: line, place: project.language)
        contents.avatars = project.avatar.map { [Contents.Avatar(authorId: project.ownerId, url: $0)] } ?? []
        // 关键词搜索：作者、名字（带不带作者都搜得到）、中文介绍、原简介、话题、语言、说明书；
        // 按意思搜：名字、中文介绍、简介、话题连说明书一块（长的由 Passages 切，介绍在最前面一段），图另算
        let about = (intro.map(GitHubIntro.words) ?? []) + [project.description, project.topics.joined(separator: "、")].filter { !$0.isEmpty }
        let translated = [chinese ?? ""] + WebTranslation.blocks(article, translations).map(MarkdownPlain.text)
        contents.search = ([project.link.fullName] + about + [project.language ?? "", readme.plain] + translated)
            .filter { !$0.isEmpty }.joined(separator: "\n")
        let body = ([project.link.name] + about + [readme.plain]).filter { !$0.isEmpty }.joined(separator: "\n")
        contents.passages = Passages.make(body: [body], comments: []) + Passages.media(files.filter { GitHubPictures.isScene($0.url) })
        return contents
    }

    /// 详情和翻译照它（第 04 张）：原简介、按段分好的说明书。小标题照原来的级，指到自己别的小节的链接留着；图的编号和 内容.md 一样
    static func article(_ project: GitHubProject) throws -> WebTranslation.Article { try page(project).article }

    /// 同上，加上项目自己的封面：作者传的，没有就是说明书里第一张像样的；都没有是 nil
    static func page(_ project: GitHubProject) throws -> (article: WebTranslation.Article, cover: String?) {
        let images = NumberedImages(vectors: true)
        let readme = try GitHubReadme(project.readme, of: project.link, deeper: 0, jumps: true) { "图片/" + images.name($0) }
        return (WebTranslation.Article(title: project.description, blocks: MarkdownBlocks.split(readme.lines)), project.cover ?? readme.cover)
    }
}
