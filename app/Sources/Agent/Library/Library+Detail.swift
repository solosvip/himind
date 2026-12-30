import Foundation
import Shared

// 打开一条时的详情（Shared 的 ItemDetail，第 1 段第 10 张工单）：照文件夹里的 .原始数据.json 现算（各来源的适配器画），图片下好没有、头像查核心库。
// 只读不写：算的时候插件正好送来新评论也不要紧，后台推送「这条变了」，网页会再要一次。
extension Library {
    /// 没有这一条、只存了链接还没内容、原始数据读不懂、这个来源还没有详情，都是 nil
    func detail(_ id: Int64) throws -> ItemDetail.Detail? {
        guard let item = try database.detailItem(id), !item.needsCompletion, let source = self.source(item.source) else { return nil }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { return nil }
        var lookup = try detailLookup(item: id, folder: folder)
        lookup.translations = Translations.read(in: folder)
        let avatars = { try self.avatars(source: item.source, authors: $0) }
        guard let parts = try source.adapter.detail(raw, saved: item.savedAt, lookup: lookup, avatars: avatars) else { return nil }
        let progress = try translationProgress(source, raw, lookup)
        return ItemDetail.Detail(id: id, source: item.source, url: item.url, savedAt: item.savedAt,
                                 file: contentPath(folder: item.folder), root: parts.root, thread: parts.thread, comments: parts.comments,
                                 backup: try database.tidy.detail(folder: item.folder, item: id), progress: progress,
                                 auto: try autoTranslation(of: id), translating: lookup.drafts.runningComments)
    }

    /// 正文翻到几成（正在翻，或者翻到一半停下了）
    private func translationProgress(_ source: Source, _ raw: JSONValue, _ lookup: DetailLookup) throws -> ItemDetail.TranslationProgress? {
        let main = TranslateAPI.Request.main
        guard !lookup.drafts.texts.isEmpty || lookup.drafts.running.contains(main) else { return nil }
        let units = try source.adapter.translationUnits(in: raw, part: main)
        let saved = Set(units.filter { lookup.translations[$0.id] != nil }.flatMap(\.pieces).map(\.id))
        // 只有评论的草稿：正文一段都没动过，或者早就翻全了
        let pieces = units.flatMap(\.pieces), drafted = pieces.contains { !saved.contains($0.id) && lookup.drafts[$0.text] != nil }
        guard drafted || lookup.drafts.running.contains(main) else { return nil }
        return lookup.drafts.progress(pieces, running: main) { saved.contains($0.id) }
    }

    /// 这几个人存在本机的头像，窗口能读的地址；还没下好的不在里面
    func avatars(source: String, authors: [String]) throws -> [String: String] {
        var found: [String: String] = [:]
        for (author, version) in try database.avatarVersions(source: source, authors: authors) {
            found[author] = ListImage(path: "/avatar/\(source)/\(author)", version: version)?.string
        }
        return found
    }

    /// 核心库里的状态给窗口看是哪种：排着慢慢下的（媒体下载第 02 张）还不在本地，照只记地址的画
    static func shown(_ state: DownloadRecords.State) -> ItemDetail.Medium.State {
        switch state {
        case .done: .done
        case .pending: .pending
        case .failed: .failed
        case .remote, .slow: .remote
        case .gone: .gone
        }
    }

    /// 详情要的那包连同视频文字：收藏文件夹的 .视频文字.json 和转文字队伍里排着、在转、没转成的（推文、视频、图文详情共用）
    func detailLookup(item: Int64, folder: URL) throws -> DetailLookup {
        var lookup = try detailLookup(item: item)
        lookup.drafts = translationDrafts(item, in: folder)
        lookup.transcripts = Transcripts.read(in: folder)
        lookup.transcripts.drafts = lookup.drafts
        lookup.transcribing = try database.transcriptions.states(of: item)
        return lookup
    }

    func detailLookup(item: Int64) throws -> DetailLookup {
        var lookup = DetailLookup(timeZone: timeZone, now: now())
        for file in try database.downloads.files(of: item) {
            let state = Self.shown(file.state)
            // 存好的读本机的；不下载的（媒体下载第 01 张）给原网站的地址，窗口从那里拿、不存；
            // 视频在下、没下成时也在线放原网站那档（第 03 张），图片照旧占位
            let src: String? = switch state {
            case .done: file.updatedAt.flatMap { ListImage(path: "/item/\(item)/\(file.name)", version: ItemPreviews.originalVersion($0))?.string }
            case .remote: file.download
            case .pending, .failed: file.kind == .video ? file.download : nil
            case .gone: nil
            }
            lookup.files[file.name] = .init(state: state, error: file.error, src: src, url: file.download, pick: file.pick, pickError: file.pickError)
        }
        return lookup
    }
}
