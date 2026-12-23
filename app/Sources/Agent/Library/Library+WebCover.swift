import Foundation
import Shared

// 网页列表那一张用原版截图的几件事（网页这条线第 10 张）：原版在哪、拍好的换上、网页自己给的封面取不到换成截图、以前收的补上。
// 怎么拍在 CoverShot，什么时候拍在 CoverShots：这里只改记录和文件。
extension Library {
    /// 原版.html 在哪（只认这一条文件夹里的那一份，不跟着链接跳出资料库）；没有是 nil
    func originalFile(item: Int64) throws -> URL? {
        guard let folder = try database.folder(of: item) else { return nil }
        let base = root.resolvingSymlinksInPath().standardizedFileURL
        let file = base.appending(path: folder).appending(path: Self.originalFile).resolvingSymlinksInPath().standardizedFileURL
        guard file.path.hasPrefix(base.path + "/"), (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        return file
    }

    /// 这一条里 url 那张图存在本机的那一份；没存、文件不在了是 nil
    func storedImage(item: Int64, url: String) throws -> URL? {
        guard let folder = try database.folder(of: item) else { return nil }
        let files = try database.downloads.files(of: item)
        guard let file = files.first(where: { $0.download == url && $0.kind == .image && $0.state == .done }) else { return nil }
        let stored = Self.mediaFile(file.name, kind: .image, in: root.appending(path: folder, directoryHint: .isDirectory))
        return FileManager.default.fileExists(atPath: stored.path) ? stored : nil
    }

    /// 这一条要重拍的那一件；网页自己有封面的、用户删掉了下载的是 nil
    func coverJob(item: Int64) throws -> DownloadRecords.Job? { try database.downloads.cover(of: item) }

    /// 重拍好的换上。改回等着、存上在这一步里一起做完，列表不会先空一下
    func swapCover(_ job: DownloadRecords.Job, file: Data, thumbnail: Data?, quality: Int) throws {
        guard case .file(let item, _) = job.target else { return }
        try database.downloads.reopenCover(of: item, at: now())
        try store(job, file: file, thumbnail: thumbnail, quality: quality)
    }

    /// 没拍出封面：画面没画出来的记一笔，下次开后台再拍；画出来了、几乎什么都没有的不再试
    func noteCover(item: Int64, _ shot: CoverShot.Shot) throws {
        if case .missed = shot { try database.downloads.noteCover(of: item, missed: true) } else { try database.downloads.noteCover(of: item, missed: false) }
    }

    func missedCovers() throws -> [Int64] { try database.downloads.missedCovers() }

    /// 网页自己给的封面没取到：记下是哪个地址，照这一笔重写这一条（WebContents 当它没给封面）。别的下载什么都不做
    func standInForCover(_ job: DownloadRecords.Job) {
        guard case .file(let item, let url) = job.target else { return }
        do {
            guard let found = try database.detailItem(item), found.source == Source.web.id, !found.needsCompletion else { return }
            let folder = root.appending(path: found.folder, directoryHint: .isDirectory)
            guard let raw = try existingRawData(in: folder), try WebPage(raw["raw"]).cover == url else { return }
            try addShot(item, raw, saved: found.savedAt, in: folder, lost: url)
        } catch {
            AgentLog.write("第 \(item) 条网页的封面没换成截图：\(error)")
        }
    }

    /// 照原始数据重写这一条，就多出截图那一件。lost 是网页自己给的、取不到的封面：记一笔，以后不再去要
    private func addShot(_ item: Int64, _ raw: JSONValue, saved: Date, in folder: URL, lost: String? = nil) throws {
        if let lost { try Data(lost.utf8).write(to: folder.appending(path: Annotations.lostCoverFile), options: .atomic) }
        try rebuild(item: item, source: .web, raw: raw, saved: saved, in: folder, rule: DownloadRecords.Rule(download: try downloadsMedia(.web)))
    }

    /// 以前收的、网页没给封面的：重写一条就多出截图那一件（以前拿正文第一张图顶的，那张退回当拍不成时用的）
    static let webShotCoversKey = "web_shot_covers"

    /// 要补的那几条，新收的在前；补过了是空的
    func webItemsWantingShot() throws -> [Int64] {
        guard sources.contains(.web), try database.setting(Self.webShotCoversKey) == nil else { return [] }
        return try database.moves.items(source: Source.web.id).map(\.id).sorted(by: >)
    }

    /// 补一条：重写了（排上了一件截图）回 true；网页给了封面的不动，早就记成原网站没有了的除外（那种不会再去要，等不到 standInForCover）
    func addShotCover(item: Int64) throws -> Bool {
        guard let found = try database.detailItem(item), !found.needsCompletion else { return false }
        let folder = root.appending(path: found.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { return false }
        let own = try WebPage(raw["raw"]).cover
        if let own, try !database.downloads.files(of: item).contains(where: { $0.download == own && $0.state == .gone }) { return false }
        try addShot(item, raw, saved: found.savedAt, in: folder, lost: own)
        return true
    }

    func webShotCoversDone() throws {
        try database.setSetting(Self.webShotCoversKey, "1")
    }
}
