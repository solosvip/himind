import Foundation
import Shared

/// GitHub 项目的收件适配器（GitHub这条线第 02 张）：一个项目一条，按 GitHub 自己的项目编号认，改名、转让都还是它。
/// 作者是项目挂在谁名下（人或组织，编号也用 GitHub 的）。项目没有发布时间，文件夹名、排先后照存的时候算。
/// 原始数据只留名单上的几样（GitHubProject.kept）：项目页里夹着登录凭证，插件不该交，交了也不存。
struct GitHubAdapter: SourceAdapter {
    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard request.kind == .project else { throw .badRequest("GitHub 的收件请求只能是项目") }
        let raw = GitHubProject.kept(request.raw)
        let project = try GitHubProject(raw)
        guard request.rootId == project.id else { throw .badRequest("收件请求的编号和 GitHub 项目的编号对不上") }
        do { _ = try GitHubContents.render(project, saved: Date(), timeZone: .current) } catch {
            throw .badRequest("项目的说明书读不懂，请刷新页面后重试")
        }
        let file: JSONValue = .object([
            "version": .int(1),
            "source": .string(Source.github.id),
            "id": .string(project.id),
            "page_url": .string(project.link.url),
            "captured_at": .string(request.capturedAt),
            "raw": raw,
        ])
        return Capture(source: .github, sourceId: project.id, action: request.action, url: project.link.url,
                       authorId: project.ownerId, authorHandle: project.link.owner, published: Date(),
                       lead: project.link.name, leadFallback: "项目", memberIds: [project.id],
                       // 重新抓取照这次的整页换掉：星数、简介、说明书都会变，最新的为准
                       rawData: { _ in file },
                       contents: { raw, saved, timeZone, annotations in
                           try self.contents(raw, saved: saved, timeZone: timeZone, annotations: annotations)
                       })
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        try GitHubContents.render(try GitHubProject(raw["raw"]), saved: saved, timeZone: timeZone, annotations: annotations)
    }

    /// 翻译（第 04 张）：原简介、说明书按段翻，和网页正文同一套（WebTranslation）
    func translationUnits(in raw: JSONValue, part: String) throws -> [TranslationUnit] {
        try WebTranslation.units(try GitHubContents.article(try GitHubProject(raw["raw"])), part: part)
    }

    /// 详情要翻译时照它画：标题是原简介，正文是按段分好的说明书，翻过的带着译文。窗口平时照「存下了什么」（SavedArticle）画，不走这里
    func detail(_ raw: JSONValue, saved: Date, lookup: DetailLookup, avatars: ([String]) throws -> [String: String]) throws -> DetailParts? {
        let project = try GitHubProject(raw["raw"])
        let article = try GitHubContents.article(project)
        let root = ItemDetail.Post(id: project.id, url: project.link.url, authorHandle: project.link.owner, authorName: project.link.owner,
                                   avatar: try avatars([project.ownerId])[project.ownerId], text: "", publishedAt: nil, stats: nil, media: [],
                                   article: WebTranslation.shown(article, lookup),
                                   translatable: WebTranslation.translatable(article) ? true : nil,
                                   translation: WebTranslation.shownTranslation(article, lookup).map { .init(text: "", article: $0) })
        return DetailParts(root: root)
    }

    /// 详情上半截写的几样，加上说明书（图写 图片/<n>.webp）、项目自己的封面在哪个网址；原始数据读不懂是 nil
    static func page(in raw: JSONValue) -> (facts: SavedArticle.Project, readme: String?, cover: String?)? {
        guard let project = try? GitHubProject(raw["raw"]), let (article, cover) = try? GitHubContents.page(project) else { return nil }
        let facts = SavedArticle.Project(topics: project.topics, website: project.website, license: project.license, archived: project.archived)
        return (facts, article.blocks.isEmpty ? nil : article.blocks.joined(separator: "\n\n") + "\n", cover)
    }

    func authorURL(id: String, handle: String) -> String { "https://github.com/" + handle }

    /// 多少人存了：就是星数
    func saves(in raw: JSONValue) -> Int? { (try? GitHubProject(raw["raw"]))?.stars }
}
