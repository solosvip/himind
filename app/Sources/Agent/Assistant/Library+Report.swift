import Foundation
import Shared

// 助手的报告（ReportRecords）和资料库里别的东西打交道的几样：给模型看的一条、摆进去的图现在在哪、凭的那几条现在叫什么、另存的 MD。
extension Library {
    typealias ReportRow = ReportRecords.Row

    /// 一条收藏给写报告用。source 是聊天里指着它的那几样（编号、标题、作者），原网站的地址、里面的图和视频在这里补上
    /// studied：拿去整理进知识库的（itemForReader）
    func reportItem(_ source: ReportRecords.Source, studied: Bool = false) throws -> ReportMaterial? {
        guard let id = try extractItem(source.key) else { return nil }
        let page = try itemForReader(source.key, studied: studied), material = try knowledgeMaterial(id)
        var source = source
        source.url = try lookup([id]).first?.url
        if !material.text.media.isEmpty { source.media = material.text.media.map { .init(kind: $0.kind, n: $0.n, url: $0.url, cover: $0.cover) } }
        return .init(source: source, page: page, full: material.head.text + "\n\n" + material.text.quotable, item: id)
    }

    // MARK: - 记

    func beginReport(_ title: String, for line: AssistantRecords.Line, model: String, _ sources: [ReportRecords.Source]) throws -> Int64 {
        let id = try database.together { try database.reports.begin(title, asked: line.said, line: line.id, model: model, sources, at: now()) }
        changes.recordAssistant()
        return id
    }

    /// 写到这里为止。一个字都没写出来的不另存 MD
    func endReport(_ id: Int64, _ state: ReportAPI.State, body: String, problem: String? = nil) throws {
        try database.reports.end(id, state, body: body, problem: problem, at: now())
        if !body.isEmpty { fileReport(id) }
        changes.recordAssistant()
    }

    func report(_ id: Int64) throws -> ReportRow? { try database.reports.row(id) }
    func reports() throws -> ReportAPI.List { try database.reports.list() }

    /// 改名。「报告」文件夹里的那份挪成新名字再重写一遍：里面也写着题目
    func renameReport(_ id: Int64, to title: String) throws {
        let title = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !title.isEmpty else { throw Rejection.badRequest("题目不能为空") }
        guard title.count <= ReportAPI.maxTitle else { throw Rejection.badRequest("题目最多 \(ReportAPI.maxTitle) 个字") }
        guard let row = try database.reports.row(id), !row.trashed else { throw Rejection(status: 404, message: "找不到这份报告，可能已被删除") }
        guard row.title != title else { return }
        try database.reports.setTitle(title, of: id)
        if let old = row.file {
            let parent = folder(.reports), from = parent.appending(path: old), file = reportFile(title, row.beganAt, now: old)
            // 挪不动的（那份被挪走了、删掉了），当没存过，下面另写一份
            let moved = file == old || (try? FileManager.default.moveItem(at: from, to: parent.appending(path: file))) != nil
            try database.reports.setFile(moved ? file : nil, of: id)
        }
        fileReport(id)
        changes.recordAssistant()
    }

    /// 彻底删除：不在废纸篓里的不动
    func purgeReports(_ ids: [Int64]) throws {
        try database.together { try database.reports.purge(ids) }
        changes.recordAssistant()
    }

    /// 移到废纸篓。没有这一份、已经在里面的回 false
    func removeReport(_ id: Int64) throws -> Bool {
        guard let row = try database.reports.row(id), !row.trashed else { return false }
        try database.reports.setTrashed(now(), id)
        if let file = row.file {
            try? FileManager.default.removeItem(at: folder(.reports).appending(path: file))
            try database.reports.setFile(nil, of: id)
        }
        changes.recordAssistant()
        return true
    }

    func restoreReport(_ id: Int64) throws -> Bool {
        guard let row = try database.reports.row(id), row.trashed else { return false }
        try database.reports.setTrashed(nil, id)
        fileReport(id)
        changes.recordAssistant()
        return true
    }

    /// 换上改好的正文，另存的 MD 跟着换
    func reviseReport(_ id: Int64, body: String, sources: [ReportRecords.Source], line: Int64) throws {
        try database.together { try database.reports.revise(id, body: body, sources: sources, line: line, at: now()) }
        fileReport(id)
        changes.recordAssistant()
    }

    /// 没改过、已经删了的回 false
    func undoReport(_ id: Int64) throws -> Bool {
        guard let row = try database.reports.row(id), !row.trashed, try database.together({ try database.reports.undo(id, at: now()) }) else { return false }
        fileReport(id)
        changes.recordAssistant()
        return true
    }

    func reportEdits(_ id: Int64) throws -> Int { try database.reports.edits(id) }

    /// 聊天里的这一句改过哪份报告，现在撤不撤得了；报告删了、后来又改过的是 nil
    func reportEdit(by line: Int64) throws -> (report: Int64, undo: AssistantAPI.Line.Undo)? {
        guard let edit = try database.reports.edit(by: line) else { return nil }
        if edit.undone { return (edit.report, .done) }
        guard edit.last, try database.reports.row(edit.report)?.trashed == false else { return nil }
        return (edit.report, .can)
    }

    /// 开始改、改完了：窗口来看一眼
    func touchedReport() { changes.recordAssistant() }

    /// 另存的那份 MD 在哪；被挪走了、删掉了的先重写一份
    func reportPlace(_ id: Int64) throws -> FilePlace {
        let missing = Rejection(status: 404, message: "找不到这份报告，可能已被删除")
        guard let row = try database.reports.row(id), !row.trashed, !row.body.isEmpty else { throw missing }
        func place(_ file: String?) -> URL? {
            file.map { folder(.reports).appending(path: $0) }.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        }
        if place(row.file) == nil { fileReport(id) }
        guard let file = place(try database.reports.row(id)?.file) else { throw Rejection(status: 500, message: "无法保存这份报告的文件，详细信息已记录在后台日志中") }
        return .init(path: file.path)
    }

    // MARK: - 凭哪几条

    /// 这几条现在是什么样，照四组排；用户自己看的，标了「不给其他 AI 看」的照样列。标题照现在的，没有了的照写报告那时候的
    func reportSources(_ sources: [ReportRecords.Source]) throws -> [ReportAPI.Source] {
        let shown = try sources.map { one -> ReportAPI.Source in
            var shown = ReportAPI.Source(key: one.key, group: one.group, kind: one.kind, title: one.title)
            switch one.kind {
            case .item: if let id = try extractItem(one.key), let item = try lookup([id]).first {
                (shown.id, shown.item, shown.title) = (id, item, KnowledgeStore.title(item.lead))
            }
            case .topic: if let home = try knowledge.home(one.key), let spot = try knowledge.shape[home] {
                shown.title = spot.name
                shown.note = try knowledge.shape.path(to: home).map(\.name).joined(separator: " › ")
                return shown
            }
            case .entry: if let entry = try? knowledge.entry(one.key) {
                shown.title = entry.title
                return shown
            }
            case .prompt: if let id = Int64(one.key.dropFirst()), let prompt = try database.prompts.list(only: [id]).first, prompt.trashed == nil {
                (shown.id, shown.title) = (id, prompt.title)
                shown.note = [prompt.kind.name + "提示词", prompt.model].compactMap(\.self).joined(separator: " · ")
            }
            case .web:
                (shown.note, shown.url) = (one.author, one.url)
                return shown
            case .report, .edit: break
            }
            if shown.id == nil { shown.gone = true }
            return shown
        }
        return ReportAPI.Source.Group.allCases.flatMap { group in shown.filter { $0.group == group } }
    }

    // MARK: - 摆进去的图

    /// 一张图、一段视频现在从哪儿读
    struct ReportPicture: Sendable {
        var src: String?, poster: String?
        var width: Int?, height: Int?
        /// 量多大用的：图本身，或者视频的封面
        var file: URL?
        /// 另存的 MD 里写的：在资料库里的路径，不在电脑上的是原网站的地址
        var place: String?
    }

    /// 照 ReportText.Figure.spot 认。读不出来的（收藏删了、图没下也拿不到了）不在里面
    func reportPictures(_ figures: [ReportText.Figure], _ sources: [ReportRecords.Source]) throws -> [String: ReportPicture] {
        var found: [String: ReportPicture] = [:]
        for (key, some) in Dictionary(grouping: figures, by: \.key) {
            if key.hasPrefix("p") {
                if let picture = try Int64(key.dropFirst()).flatMap(promptPicture) { for one in some { found[one.spot] = picture } }
                continue
            }
            let media = sources.first { $0.key == key }?.media ?? []
            var wanted: [(String, ReportRecords.Source.Medium)] = []
            for one in some { if let medium = media.first(where: { one.shows($0) }) { wanted.append((one.spot, medium)) } }
            guard !wanted.isEmpty, let item = try extractItem(key) else { continue }
            let pictures = try pictures(of: item, wanted.map(\.1))
            for ((spot, _), picture) in zip(wanted, pictures) where picture.src != nil || picture.poster != nil { found[spot] = picture }
        }
        return found
    }

    private func pictures(of item: Int64, _ media: [ReportRecords.Source.Medium]) throws -> [ReportPicture] {
        var urls: [String] = []
        for one in media { for url in [one.url, one.cover] { if let url, !urls.contains(url) { urls.append(url) } } }
        let small = try database.previews.thumbs(item: item, urls: urls), kept = try database.downloads.kept(of: item, urls), own = try localOriginal(item)
        let folder = try database.folder(of: item) ?? "", home = try database.detailItem(item).flatMap { source($0.source) }
        /// 在电脑上的读那一份；不在的从原网站读：原地址是网页、自己不是图的（Instagram）读小一档，视频只有直接是 mp4 的放得了
        func read(_ url: String, film: Bool) -> (src: String?, file: URL?, place: String?) {
            if let own, url.hasPrefix("himind-local:") {
                return (ListImage.local(item: item).string, own, "\(folder)/\(own.lastPathComponent)")
            }
            guard let one = kept[url] else { return (nil, nil, url.hasPrefix("http") ? url : nil) }
            if one.stored {
                let path = "\(folder)/\(one.kind.folder)/\(one.name)"
                return (ListImage(path: "/item/\(item)/\(one.name)", version: one.version)?.string, root.appending(path: path), path)
            }
            if film {
                let link = URL(string: one.download), plays = link?.scheme == "https" && link?.pathExtension == "mp4"
                return (plays ? one.download : nil, nil, url)
            }
            let shown: String? = one.gone ? nil : home?.expires == true ? small[url] : one.download
            let link: String? = home?.adapter.contentsLink(one.download)
            return (shown, nil, link)
        }
        return media.map { one in
            let film = one.kind == .video, main = read(one.url, film: film)
            guard film else { return .init(src: main.src, file: main.file, place: main.place) }
            let cover = one.cover.map { read($0, film: false) }
            return .init(src: main.src, poster: cover?.src, file: cover?.file, place: main.place)
        }
    }

    /// 提示词的效果图：有片子的是头一段片子，没有的是头一张图
    private func promptPicture(_ id: Int64) throws -> ReportPicture? {
        guard let one = try database.prompts.list(only: [id]).first else { return nil }
        let made = one.media.indices.filter { [.image, .video].contains(one.media[$0].role) && one.media[$0].src != nil }
        guard let at = made.first(where: { one.media[$0].role == .video }) ?? made.first else { return nil }
        let main = one.media[at], film = main.role == .video, next = one.media.indices.contains(at + 1) ? one.media[at + 1] : nil
        let place = main.file.map { [Area.prompts.rawValue, one.folder, $0].joined(separator: "/") }
        return .init(src: main.src, poster: film ? (next?.role == .cover ? next?.src : nil) ?? main.frames?.first?.src : nil,
                     width: main.width, height: main.height, place: place)
    }

    // MARK: - 给助手接着用的

    /// 写过的一份给助手看：引了删掉的、标了「不给其他 AI 看」的那几句拿掉
    func reportForReader(_ id: Int64) throws -> String {
        guard let row = try database.reports.row(id), !row.trashed, !row.body.isEmpty else { throw Rejection(status: 404, message: "找不到这份报告，可能已被删除") }
        let report = ReportText(row.body), known = Set(try assistantRefs(report.keys).map(\.key))
        return ["# 报告：\(row.title)", "用户当时说的：\(row.asked)", "写于 \(LocalTime.minute(row.beganAt, timeZone))", "",
                ReportCheck.citing(only: known, report).keeping { known.contains($0.key) }.markdown].joined(separator: "\n")
    }

    // MARK: - 另存一份

    /// 「报告」文件夹里叫什么：哪天写的、题目开头那段，重了的后面加数字。now 是它现在的名字，不算重了
    private func reportFile(_ title: String, _ began: Date, now: String? = nil) -> String {
        FolderName.unique(FolderName.title(published: began, text: title, fallback: "报告", timeZone: timeZone)) { name in
            name + ".md" != now && FileManager.default.fileExists(atPath: folder(.reports).appending(path: name + ".md").path)
        } + ".md"
    }

    /// 写进「报告」文件夹：不靠 himind 也打得开。改了题目才换名字（renameReport）。没写成只记日志：报告自己已经记在库里了
    private func fileReport(_ id: Int64) {
        do {
            guard let row = try database.reports.row(id), !row.trashed, !row.body.isEmpty else { return }
            let report = ReportText(row.body), parent = folder(.reports), keys = Set(report.keys)
            let sources = try reportSources(row.sources.filter { keys.contains($0.key) })
            let links = Dictionary(row.sources.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
            let page = ReportFile.page(row, report, sources, links, try reportPictures(report.figures, row.sources).compactMapValues(\.place), timeZone)
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            let file = row.file ?? reportFile(row.title, row.beganAt)
            try Data(page.utf8).write(to: parent.appending(path: file), options: .atomic)
            if row.file == nil { try database.reports.setFile(file, of: id) }
        } catch {
            AgentLog.write("第 \(id) 份报告没存成 MD：\(error)")
        }
    }
}

extension DownloadRecords {
    struct Kept {
        let name: String, kind: Contents.File.Kind, stored: Bool, version: String?
        /// 原网站上也没有了
        let gone: Bool
        /// 现在存着、在线放的那一档
        let download: String
    }

    /// 这条收藏里这几个下载地址各是哪个文件
    func kept(of item: Int64, _ urls: [String]) throws -> [String: Kept] {
        let rows = try database.rows("SELECT url, name, kind, state, updated_at, COALESCE(variant, url) FROM files WHERE item_id = ?", [.integer(item)])
        return rows.reduce(into: [:]) { found, row in
            guard let url = row[0].text, urls.contains(url), let name = row[1].text, let kind = row[2].text.flatMap(Contents.File.Kind.init) else { return }
            found[url] = Kept(name: name, kind: kind, stored: row[3].text == State.done.rawValue, version: row[4].text.map(ItemPreviews.originalVersion),
                              gone: row[3].text == State.gone.rawValue, download: row[5].text ?? url)
        }
    }
}
