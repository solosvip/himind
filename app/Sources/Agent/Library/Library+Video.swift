import Foundation
import Shared

// 详情里给一个视频另下一档（媒体下载第 03 张，规格用户故事 43～45）、导出一档（下载与导出第 04 张）：认哪个视频、要的那档在不在，
// 都照这条的 .原始数据.json 现算，和详情一样。
// 核心库里这个视频的 url 照旧是自动下的那档（拿它认文件）；另挑的先记在 pick、排进马上下，下好的照同一个文件名换掉原来那份，换成 variant。
// 以前存的收藏（这一版之前只存视频封面）开后台时补记一遍视频：照原始数据重写 内容.md、重记文件（编号往后挪的图片跟着改名），
// 视频只记地址、不排队，算进设置里「还有几个视频没下」，等用户自己点补；都补成了记在设置里，以后不再过（没补成的下次开后台再试）。
// 公众号文章原版里的视频（公众号这条线第 23 张）也这样补记一遍，单独记过没过完；小红书、抖音图文里实况图会动的那一段（小红书这条线第 07 张）也是；
// 哔哩哔哩的视频（哔哩哔哩这条线第 06 张）也是。
extension Library {
    private static let videosRecordedKey = "videos-recorded"
    private static let wechatVideosRecordedKey = "wechat-videos-recorded"
    private static let xhsLiveRecordedKey = "xhs-live-recorded"
    private static let douyinLiveRecordedKey = "douyin-live-recorded"
    private static let biliVideosRecordedKey = "bili-videos-recorded"

    /// 连着这么多条都没补成：多半是资料库读不到了（被删、被移走、外接硬盘拔了），这一回不再一条条试（每条一行日志，几十万条能刷几百 MB）
    static let videosGiveUpAfter = 50

    /// 以前存的收藏补记视频：一条一条来，每条之间让窗口、收件的请求插进来；都补成了才记下「过完了」，没补成的下次开后台再试。
    /// 后台停了（AgentService.stop 叫停这件活）、连着 giveUpAfter 条没补成，就停下，下次开后台再从没补的接着。推文过完再过公众号
    func recordOldVideos(giveUpAfter: Int = videosGiveUpAfter) async {
        await recordOldVideos(of: .x, key: Self.videosRecordedKey, giveUpAfter: giveUpAfter)
        guard !Task.isCancelled else { return }
        await recordOldVideos(of: .wechat, key: Self.wechatVideosRecordedKey, giveUpAfter: giveUpAfter)
        guard !Task.isCancelled else { return }
        await recordOldVideos(of: .xhs, key: Self.xhsLiveRecordedKey, giveUpAfter: giveUpAfter)
        guard !Task.isCancelled else { return }
        await recordOldVideos(of: .douyin, key: Self.douyinLiveRecordedKey, giveUpAfter: giveUpAfter)
        guard !Task.isCancelled else { return }
        await recordOldVideos(of: .bili, key: Self.biliVideosRecordedKey, giveUpAfter: giveUpAfter)
    }

    private func recordOldVideos(of source: Source, key: String, giveUpAfter: Int) async {
        do {
            guard try database.setting(key) == nil else { return }
            var all = true
            var failedInRow = 0
            for id in try database.downloads.itemsWithoutVideos(source: source.id) {
                guard !Task.isCancelled else { return }
                if recordVideos(item: id) {
                    failedInRow = 0
                } else {
                    all = false
                    failedInRow += 1
                    if failedInRow >= giveUpAfter {
                        AgentLog.write("连着 \(failedInRow) 条收藏的视频没补记成，这一回先不补了，下次开后台再试")
                        return
                    }
                }
                await Task.yield()
            }
            if all, !Task.isCancelled { try database.setSetting(key, "1") }
        } catch {
            AgentLog.write("以前存的收藏没补记完视频，下次开后台再试：\(error)")
        }
    }

    /// 这一条有视频（X 给了各档的、公众号原版里有的）、核心库里还没有它：照原始数据重写一遍（没有视频的不动）。没补成只记日志、回 false
    private func recordVideos(item id: Int64) -> Bool {
        do {
            guard let item = try database.detailItem(id), !item.needsCompletion, let source = self.source(item.source) else { return true }
            let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
            guard let raw = try existingRawData(in: folder),
                  try source.adapter.contents(raw, saved: item.savedAt, timeZone: timeZone).files.contains(where: { $0.kind == .video }) else { return true }
            let rule = DownloadRecords.Rule(download: try downloadsMedia(source), recordOnly: [.video])
            try rebuild(item: id, source: source, raw: raw, saved: item.savedAt, in: folder, rule: rule)
            return true
        } catch {
            AgentLog.write("第 \(id) 条收藏的视频没补记成，下次开后台再试：\(error)")
            return false
        }
    }

    /// 这个视频下这一档：不看「下载媒体」开关；已经是这一档、也存好了的不重下；下好以前存着的那份照旧。回这个视频现在的样子
    func downloadVideo(item id: Int64, file name: String, lines: Int) throws -> ItemDetail.Medium.Video {
        let (_, identity, media, chosen) = try videoVariant(item: id, file: name, lines: lines)
        try database.downloads.choose(item: id, url: identity, download: chosen.url, estimate: chosen.bytes(duration: media.duration))
        relinkContents(item: id)
        changes.record([id])
        guard let video = try detail(id).flatMap({ Self.video(named: name, in: $0) }) else { throw Rejection(status: 404, message: "此收藏中没有此视频：\(name)") }
        return video
    }

    /// 导出一个视频的一档从哪拿（下载与导出第 04 张）：资料库里存好的正好是这一档的，local 是那份（原样拷）；remote 是 X 上这一档的地址
    /// （公众号原版里的是记着的 wxvideo 地址，下载工人照 item 去文章页现取，公众号这条线第 23 张）
    struct VideoExport: Sendable {
        let local: URL?
        let remote: String
        let item: Int64
    }

    /// 导出这个视频的这一档：认视频、认档和另下一档一样；记着原网站拿不到了的 410；资料库里什么都不改
    func videoExport(item id: Int64, file name: String, lines: Int) throws -> VideoExport {
        if let wechat = try wechatVideoExport(item: id, file: name) { return wechat }
        if let xhs = try xhsVideoExport(item: id, file: name) { return xhs }
        if let recorded = try recordedVideoExport(item: id, file: name) { return recorded }
        let (folder, _, _, chosen) = try videoVariant(item: id, file: name, lines: lines)
        let record = try database.downloads.files(of: id).first { $0.name == name && $0.kind == .video }
        if record?.state == .gone { throw Rejection(status: 410, message: Self.videoGone) }
        let stored = Self.mediaFile(name, kind: .video, in: folder)
        let isStored = record?.state == .done && record?.download == chosen.url && FileManager.default.fileExists(atPath: stored.path)
        return VideoExport(local: isStored ? stored : nil, remote: chosen.url, item: id)
    }

    /// 只记一档的视频（公众号原版里的、小红书视频笔记的、抖音的、哔哩哔哩的）照核心库那一行导出：存好的拷本机那份，没存的照记着的地址由下载工人现取；
    /// 原网站已经没有了的 410
    func recordedVideoExport(item: Int64, folder: String, record: DownloadRecords.ItemFile) throws -> VideoExport {
        if record.state == .gone { throw Rejection(status: 410, message: Self.videoGone) }
        let stored = Self.mediaFile(record.name, kind: .video, in: root.appending(path: folder, directoryHint: .isDirectory))
        let local = record.state == .done && FileManager.default.fileExists(atPath: stored.path) ? stored : nil
        return VideoExport(local: local, remote: record.download, item: item)
    }

    /// 这条收藏里的这个视频、这一档：照这条的 .原始数据.json 现算（和详情一样）。没有这条、读不了、没有这个视频 404，没有这一档 400
    private func videoVariant(item id: Int64, file name: String, lines: Int) throws
        -> (folder: URL, identity: String, media: XMedia, chosen: XMedia.Variant) {
        guard let item = try database.detailItem(id), !item.needsCompletion, item.source == Source.x.id else { throw Rejection(status: 404, message: "此收藏不存在") }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder),
              let conversation = XThread(raw: raw)
        else { throw Rejection(status: 404, message: "无法读取此收藏的原始数据") }
        let files = XMarkdown.render(conversation, saved: item.savedAt, timeZone: .current).files
        guard let identity = files.first(where: { $0.name == name && $0.kind == .video })?.url,
              let media = XDetail.videos(in: conversation).first(where: { $0.preferred?.url == identity })
        else { throw Rejection(status: 404, message: "此收藏中没有此视频：\(name)") }
        guard let chosen = XDetail.qualities(media).first(where: { $0.lines == lines }) else {
            throw Rejection.badRequest("此视频没有 \(lines)p 清晰度")
        }
        return (folder, identity, media, chosen)
    }

    private static func video(named name: String, in detail: ItemDetail.Detail) -> ItemDetail.Medium.Video? {
        func posts(_ post: ItemDetail.Post) -> [ItemDetail.Post] { [post] + post.quote.flatMap(posts) }
        func comments(_ comment: ItemDetail.Comment) -> [ItemDetail.Post] { posts(comment.post) + comment.replies.flatMap(comments) }
        let all = ([detail.root] + detail.thread).flatMap(posts) + detail.comments.flatMap(comments)
        let media = all.flatMap { $0.media + ($0.article?.blocks.compactMap(\.medium) ?? []) }
        return media.compactMap(\.video).first { $0.file == name }
    }
}
