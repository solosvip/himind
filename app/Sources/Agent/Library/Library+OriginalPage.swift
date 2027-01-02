import Foundation
import Shared

extension Library {
    /// 一篇的原版.html（公众号这条线第 03 张）：窗口里装原版的框经外框来要（Shared 的 PageFile）。
    /// 没有这一条、这一条没有原版（推文、小绿书）的是 nil；只读这一条文件夹里的那一份，不跟着链接跳出资料库。
    func originalPage(item: Int64) throws -> Data? {
        guard let folder = try database.folder(of: item) else { return nil }
        let base = root.resolvingSymlinksInPath().standardizedFileURL
        let file = base.appending(path: folder).appending(path: Self.originalFile).resolvingSymlinksInPath().standardizedFileURL
        guard file.path.hasPrefix(base.path + "/"), (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        return try Data(contentsOf: file)
    }

    /// 一篇文章存下了什么（Shared 的 SavedArticle）：原版读不读得出来，是不是只有试读部分，没有原版时的正文，
    /// 只在备份里的图（和详情里同一份，待定第 154 张），其中原版里写着原地址的是哪个地址，原版里的视频转到哪了（第 25 张）。没有这一条是 nil
    func savedArticle(_ item: Int64) throws -> SavedArticle.Reply? {
        guard let folder = try database.folder(of: item) else { return nil }
        if let project = try savedProject(item: item, folder: folder) { return project }
        let original: Bool
        do {
            // 文件在、可是空的、写坏了的：公众号的里面找不到正文那一块，网页的没有拆的时候写的记号，打开是一块空白，当没有
            original = try originalPage(item: item).map { page in ["js_content", PagePack.mark].contains { page.range(of: Data($0.utf8)) != nil } } ?? false
        } catch {
            AgentLog.write("原版没读成，详情改看正文：\(error)")
            original = false
        }
        let backup = try database.tidy.detail(folder: folder, item: item)
        // 只在备份里、原版里写着原地址的（删了已下载的）：原版里照原地址认出是哪一张
        let links = try backup.map { found in try database.downloads.remoteFiles(item: item, untilStored: true).filter { found.images.contains($0.key) } }
        let linked = links?.isEmpty == false ? links : nil
        let videos = try articleVideos(item: item, folder: folder)
        let page = try webPage(item: item, folder: folder)
        guard let contents = try? String(contentsOfFile: contentPath(folder: folder), encoding: .utf8) else {
            return SavedArticle.Reply(original: original, trial: false, text: nil, backup: backup, links: linked, videos: videos, page: page)
        }
        let (lines, body) = FrontMatter.split(contents)
        let shown = try page == nil ? Source.withoutPictureWords(body) : originalBody(folder: folder) ?? body
        return SavedArticle.Reply(original: original, trial: lines.contains(WechatContents.trialLine),
                                  // 网页的原版和正文能来回切换，有原版也带着正文
                                  text: original && page == nil ? nil : try readable(shown, item: item),
                                  backup: backup, links: linked, videos: videos, page: page)
    }

    /// 网页的正文照原始数据现写，不带 内容.md 末尾的「译文」一节（详情里译文另画）；原始数据不在了是 nil
    private func originalBody(folder: String) throws -> String? {
        guard let raw = try existingRawData(in: root.appending(path: folder, directoryHint: .isDirectory)) else { return nil }
        let text = try WebContents.render(try WebPage(raw["raw"]), saved: now(), timeZone: timeZone).text
        return FrontMatter.split(text).body
    }

    /// 普通网页开头写的作者、发布时间（网页这条线第 02 张）；别的来源是 nil
    private func webPage(item: Int64, folder: String) throws -> SavedArticle.Page? {
        guard try database.detailItem(item)?.source == Source.web.id,
              let raw = try existingRawData(in: root.appending(path: folder, directoryHint: .isDirectory)) else { return nil }
        var page = WebAdapter.facts(in: raw)
        page?.problem = pageProblem(folder: folder)?.rawValue
        page?.live = try liveShelf(item: item).flatMap { LiveAddress(item: item, place: $0.catalog.at).url?.absoluteString }
        return page
    }

    /// GitHub 的项目（GitHub这条线第 04 张）：说明书照原始数据现写（留着页内跳转、小标题照原来的级，内容.md 里不是这样），
    /// 加上话题、官网这几样和中文介绍；别的来源、原始数据不在了是 nil
    private func savedProject(item: Int64, folder: String) throws -> SavedArticle.Reply? {
        guard try database.detailItem(item)?.source == Source.github.id,
              let raw = try existingRawData(in: root.appending(path: folder, directoryHint: .isDirectory)),
              case (var facts, let readme, let natural)? = GitHubAdapter.page(in: raw) else { return nil }
        let home = root.appending(path: folder, directoryHint: .isDirectory)
        facts.intro = GitHubIntro.read(in: home)
        facts.draft = introDraft(in: home, now: facts.intro)
        facts.covers = covers(of: item, in: home, natural: natural ?? ProjectCover.look(in: home)?.found)
        facts.redraw = try redraw(of: item)
        facts.introState = try introState(of: item, written: facts.intro != nil)
        if readme == nil { facts.readme = try database.readmes.state(of: item).map { .init(problem: $0.isEmpty ? nil : $0) } }
        return SavedArticle.Reply(original: false, trial: false, text: try readme.map { try readable($0, item: item) },
                                  backup: try database.tidy.detail(folder: folder, item: item), project: facts)
    }

    /// 内容.md 里写 图片/<n>.webp 的图，换成窗口能读的地址；还没下好的写原地址
    private func readable(_ text: String, item: Int64) throws -> String {
        let files = try detailLookup(item: item).files.compactMapValues { $0.src ?? $0.url }
        return Self.linking(text, remote: files)
    }
}
