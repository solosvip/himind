import Foundation
import Shared

// 资料库里下载来的东西放在哪、怎么记（规格「资料库」「收件与处理流水线」）：
//   收藏/…/<这条>/图片/1.webp、2.mp4……  编号照 内容.md，原尺寸 WebP；X 的动图是 MP4、GitHub 说明书里的 SVG，原样存
//   收藏/<来源>/.头像/<作者编号>.webp      每人一份，换了头像就换掉
//   缓存/缩略图/<收藏编号>/1.webp……        列表里显示的图，宽按列表的两倍；丢了能重建
// 网上下载、转 WebP 这些慢活在下载工人那里做（Images/Downloads.swift），这里只记账和写文件：写都经过资料库这一个 actor。
// 要显示某条收藏的第 N 张图：在核心库里按收藏编号找到文件夹，再拼 图片/<N>.webp（imagesFolder）；列表用 thumbnailURL。
extension Library {
    static let imagesFolder = "图片"
    static let avatarsFolder = ".头像"
    static let thumbnailsFolder = "缩略图"

    /// 图片清晰度：真实质量 70～95，默认 80（规格「收件与处理流水线」；设置里的滑块照 Shared 的 SettingsAPI）
    static let qualityRange = SettingsAPI.imageQualities
    static let defaultQuality = SettingsAPI.defaultImageQuality
    private static let qualityKey = "image_quality"

    /// 超出 70～95 的按两头算
    static func clampedQuality(_ quality: Int) -> Int {
        min(max(quality, qualityRange.lowerBound), qualityRange.upperBound)
    }

    /// 一条收藏的 图片/ 文件夹
    static func imagesFolder(in item: URL) -> URL {
        item.appending(path: imagesFolder, directoryHint: .isDirectory)
    }

    /// 这条收藏里的一个文件在哪：视频在 视频/，别的在 图片/（媒体下载第 03 张）
    static func mediaFile(_ name: String, kind: Contents.File.Kind, in item: URL) -> URL {
        item.appending(path: kind.folder, directoryHint: .isDirectory).appending(path: name)
    }

    func imageQuality() throws -> Int {
        try database.setting(Self.qualityKey).flatMap(Int.init).map(Self.clampedQuality) ?? Self.defaultQuality
    }

    /// 只影响之后新存的图，已经存好的不重新压缩
    func setImageQuality(_ quality: Int) throws {
        try database.setSetting(Self.qualityKey, String(Self.clampedQuality(quality)))
    }

    /// 等着的这一张是原样存的 SVG（名字是 3.svg，VectorPicture）
    func waitsForVector(_ job: DownloadRecords.Job) throws -> Bool {
        guard case .file = job.target else { return false }
        return try database.downloads.waiting(job).contains { $0.name.hasSuffix(VectorPicture.ending) }
    }

    /// videos：只领视频，或者只领别的；不写两样都领
    func pendingDownloads(limit: Int, skipping stuck: Set<DownloadRecords.Job.Target>, videos: Bool? = nil) throws -> [DownloadRecords.Job] {
        try database.downloads.pending(limit: limit, skipping: stuck, videos: videos)
    }

    /// 下好的东西：图片、动图、头像是读进来的字节；视频（媒体下载第 03 张，几十上百 MB）是下到临时文件夹里的文件，挪过去不读进来
    enum Payload: Sendable {
        case data(Data)
        case file(URL)
    }

    /// 下好了：写进去（一张图在对话里出现两次就写两份），列表要的缩略图一起写。返回写到了哪些文件。
    /// 下载途中被重新抓取去掉了、换了头像的，什么都不写
    @discardableResult
    func store(_ job: DownloadRecords.Job, file: Data, thumbnail: Data?, quality: Int?) throws -> [URL] {
        try store(job, payload: .data(file), thumbnail: thumbnail, quality: quality)
    }

    /// 同上；视频另挑一档下好的换掉原来那份（同一个文件名，资料库里一个视频只留一份）
    @discardableResult
    func store(_ job: DownloadRecords.Job, payload: Payload, thumbnail: Data?, quality: Int?) throws -> [URL] {
        var written: [URL] = []
        switch job.target {
        case .file(let item, _):
            let names = try database.downloads.waiting(job)
            guard !names.isEmpty else { return [] }
            guard let folder = try database.folder(of: item) else {
                try database.downloads.fail(job, reason: "此收藏不存在", at: now())
                return []
            }
            let itemFolder = root.appending(path: folder, directoryHint: .isDirectory)
            guard FileManager.default.fileExists(atPath: itemFolder.path) else {
                try database.downloads.fail(job, reason: "此收藏的文件夹不在原位置（\(folder)）", at: now())
                return []
            }
            let media = itemFolder.appending(path: job.kind.folder, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
            for (name, listed) in names {
                let target = media.appending(path: name)
                switch payload {
                case .data(let data): try data.write(to: target, options: .atomic)
                case .file(let file): try Self.place(written.first ?? file, at: target, moving: written.isEmpty)
                }
                written.append(target)
                if listed, let thumbnail { try writeThumbnail(thumbnail, item: item, name: name) }
            }
        case .avatar(let source, let author):
            guard try database.downloads.isWaiting(avatar: job) else { return [] }
            guard let folder = self.source(source)?.folder else {
                try database.downloads.fail(job, reason: "不支持的来源 \(source)", at: now())
                return []
            }
            let avatars = root.appending(path: Area.items.rawValue).appending(path: folder).appending(path: Self.avatarsFolder, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: avatars, withIntermediateDirectories: true)
            let target = avatars.appending(path: "\(author).webp")
            switch payload {
            case .data(let data): try data.write(to: target, options: .atomic)
            case .file(let file): try Self.place(file, at: target, moving: true)
            }
            written.append(target)
        }
        let slowly = (try? database.backfill.isSlow(job)) ?? false
        try database.downloads.finish(job, quality: quality, thumbnail: thumbnail != nil, at: now())
        switch job.target {
        case .file(let item, let url):
            mediaArrived(item: item, slowly: slowly)
            // 视频另挑的那档（媒体下载第 03 张）下好以前，内容.md 可能写的是原地址（关着下载时只记地址）：改成本地路径。一个视频改一次，不费事
            if job.kind == .video {
                relinkContents(item: item)
                // 选了「下载完视频马上转」（视频转文字第 04 张）：排上。排不上（核心库出错）不算这个视频没下好，记一笔接着走
                do { try transcribeAfterDownload(item: item, video: url) } catch { AgentLog.write("视频下好了，排转文字没排上（第 \(item) 条）：\(error)") }
            } else if !slowly {
                relinkWhenStored(item: item)  // 公众号：这一篇的图都下完了，原版改回本地的图（补下载的由 backfilled 改）
            }
            changes.record([item])
            // 提示词在等这个文件（先整理、后下好的视频），或者在等这条收藏的图；配过图以后才下好的一张，重新配一遍
            let rematch = job.kind != .video && (try? database.promptJobs.rematch(item)) == true
            if rematch || (try? database.promptJobs.awaits(item)) == true || (try? database.prompts.awaits(url, of: item)) == true { promptBell.ring() }
        case .avatar(let source, let author): changes.record(try database.previews.itemsWithAvatar(source: source, author: author))
        }
        return written
    }

    /// 图片、视频下到本机了：这条的画面要（重新）算向量（搜索第 07 张）。存的时候顺手下的马上算；补下载的慢慢下，画面也夜里慢慢算
    private func mediaArrived(item: Int64, slowly: Bool) {
        guard slowly else { return queueSemantic([item]) }
        guard let saved = try? database.detailItem(item)?.savedAt else { return }
        queueSemantic([item], later: [item: CoreDatabase.timestamp(saved)])
    }

    /// 把下好的文件放到 target：已经有一份的整个换掉（换的那一下要么是旧的、要么是新的，不会只剩半个）。moving：挪过去，不然拷一份
    static func place(_ file: URL, at target: URL, moving: Bool) throws {
        let files = FileManager.default
        var source = file
        if !moving {
            source = target.deletingLastPathComponent().appending(path: ".下载中-" + UUID().uuidString)
            try files.copyItem(at: file, to: source)
        }
        if files.fileExists(atPath: target.path) {
            _ = try files.replaceItemAt(target, withItemAt: source)
        } else {
            try files.moveItem(at: source, to: target)
        }
    }

    /// 下载或转换失败：记下给人看的原因，等重试
    func failed(_ job: DownloadRecords.Job, reason: String) throws {
        try database.downloads.fail(job, reason: reason, at: now())
        if case .file(let item, _) = job.target { relinkWhenStored(item: item) }
    }

    /// 原网站说没有了：记成拿不到（不再试）；收藏里的，这条的 内容.md 改写原地址，窗口画「原图已不可访问」
    func gone(_ job: DownloadRecords.Job, reason: String) throws {
        try database.downloads.gone(job, reason: reason, at: now())
        guard case .file(let item, _) = job.target else { return }  // 头像：窗口照没有头像的样子画，内容.md 里没有它
        relinkContents(item: item)
        changes.record([item])
    }

    /// 没连上的这几件，隔一会儿自己再下
    func downloadAgain(_ targets: [DownloadRecords.Job.Target]) throws { try database.downloads.again(targets, at: now()) }

    /// 失败的都重新排队（重开后台时、设置里点「重试」）
    func retryFailedDownloads() throws {
        try database.downloads.retryFailed(at: now())
    }

    /// 缓存/缩略图/<收藏编号>/<编号>.webp（动图的缩略图也是 WebP）
    func thumbnailURL(item: Int64, name: String) -> URL {
        thumbnailFolder(item: item).appending(path: (name as NSString).deletingPathExtension + ".webp")
    }

    /// 缓存/缩略图/<收藏编号>/（彻底删除时整个删掉）
    func thumbnailFolder(item: Int64) -> URL {
        thumbnails.appending(path: String(item), directoryHint: .isDirectory)
    }

    /// 后来做好的缩略图（动图的、重建的）：按地址找这张图现在叫什么，写到那几个名字下
    func storeThumbnail(_ data: Data, for file: DownloadRecords.StoredFile) throws {
        let names = try database.downloads.listedNames(item: file.item, url: file.url, kind: file.kind)
        // 先撤销旧版本再换图：即使写后记账失败或退出，也不能把新字节挂到旧 v 上；重开会重做。
        try database.downloads.forgetThumbnails(item: file.item, names: names)
        for name in names { try writeThumbnail(data, item: file.item, name: name) }
        try database.downloads.thumbnailDone(item: file.item, names: names)
        if !names.isEmpty { changes.record([file.item]) }
    }

    /// 缩略图那个文件夹没了（整个缓存被清掉）就建回来、记着全部要重做
    private func ensureThumbnails() throws {
        guard !FileManager.default.fileExists(atPath: thumbnails.path) else { return }
        try FileManager.default.createDirectory(at: thumbnails, withIntermediateDirectories: true)
        try database.downloads.forgetAllThumbnails()
    }

    /// 电脑上的文件现做的那张小图（LocalThumbnails）：不记账。先看那个文件夹在不在，免得顺手建了它、下载的那些缩略图就不重做了
    func storeLocalThumbnail(_ data: Data, item: Int64, name: String) throws {
        try ensureThumbnails()
        try writeThumbnail(data, item: item, name: name)
    }

    /// 要做缩略图的：整个缓存被清掉了就全部重做，平时只有上次没做成的。每件带着从哪个文件做
    func thumbnailsToMake() throws -> [(file: DownloadRecords.StoredFile, source: URL)] {
        try ensureThumbnails()
        return try database.downloads.missingThumbnails().compactMap { file in
            guard let folder = try database.folder(of: file.item) else { return nil }
            return (file, Self.mediaFile(file.name, kind: file.kind, in: root.appending(path: folder, directoryHint: .isDirectory)))
        }
    }

    /// 重新抓取后编号挪了：图片和它的缩略图一起改名、删掉不要的。
    /// 没改成的不硬撑：图片重新下载、缩略图重做，免得核心库说存好了、文件却对不上号
    func rename(_ plan: DownloadRecords.Plan, item: Int64, in itemFolder: URL) {
        guard !plan.renames.isEmpty || !plan.removed.isEmpty else { return }
        let renamed = plan.renames.map(\.to)
        do {
            try Self.apply(plan) { Self.mediaFile($0, kind: plan.kinds[$0] ?? .image, in: itemFolder) }
        } catch {
            AgentLog.write("收藏 \(item) 的图片改名没改成，这几张重新下载（\(renamed)）：\(error)")
            for folder in Contents.File.Kind.folders { Self.removeLeftovers(in: itemFolder.appending(path: folder, directoryHint: .isDirectory)) }
            try? database.downloads.requeue(item: item, names: renamed, at: now())
        }
        do {
            try Self.apply(plan) { thumbnailURL(item: item, name: $0) }
        } catch {
            AgentLog.write("收藏 \(item) 的缩略图改名没改成，重做：\(error)")
            Self.removeLeftovers(in: thumbnails.appending(path: String(item)))
            try? database.downloads.forgetThumbnails(item: item, names: renamed)
        }
    }

    private var thumbnails: URL {
        root.appending(path: Area.cache.rawValue).appending(path: Self.thumbnailsFolder, directoryHint: .isDirectory)
    }

    private func writeThumbnail(_ data: Data, item: Int64, name: String) throws {
        let url = thumbnailURL(item: item, name: name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    private static let renamingPrefix = ".改名中-"

    /// 先把要改名的挪到临时名字，再删不要的，最后放到新名字：新旧编号互相占着也不会冲掉
    private static func apply(_ plan: DownloadRecords.Plan, location: (String) -> URL) throws {
        let files = FileManager.default
        func temporary(_ name: String) -> URL {
            let url = location(name)
            return url.deletingLastPathComponent().appending(path: renamingPrefix + url.lastPathComponent)
        }
        let moving = plan.renames.filter { files.fileExists(atPath: location($0.from).path) }
        for rename in moving { try files.moveItem(at: location(rename.from), to: temporary(rename.to)) }
        for name in plan.removed { try? files.removeItem(at: location(name)) }
        for rename in moving {
            try? files.removeItem(at: location(rename.to))
            try files.moveItem(at: temporary(rename.to), to: location(rename.to))
        }
    }

    /// 改名改到一半留下的临时文件
    private static func removeLeftovers(in folder: URL) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasPrefix(renamingPrefix) { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
    }
}
