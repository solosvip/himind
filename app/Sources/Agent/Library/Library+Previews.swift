import Foundation

extension Library {
    /// 开库时、整条恢复回来以后（Library.takeBack）补缺的派生信息，列表查询不碰原文件；失败保留原文，下次启动再试。
    /// 读不出来的只逐条记前几条（AgentLogBatch，待定第 84 张）；log 是写到哪（检查里换成收起来）
    static func backfillPreviews(_ database: CoreDatabase, root: URL, timeZone: TimeZone, sources: [Source],
                                 log: @escaping (String) -> Void = AgentLog.write) throws {
        var failed = AgentLogBatch(summary: { "还有 \($0) 条收藏的列表信息也没补成，没逐条记，下次开后台再试" }, log: log)
        for item in try database.previews.missing() {
            guard let source = sources.first(where: { $0.id == item.source }) else { continue }
            do {
                if let preview = try preview(item.folder, saved: item.saved, source, root: root, timeZone: timeZone) {
                    try database.previews.backfill(item: item.id, preview: preview)
                }
            } catch {
                failed.write("第 \(item.id) 条收藏的列表信息没补成，下次开后台再试：\(error)")
            }
        }
        failed.finish()
    }

    static let translatedSummariesKey = "translated_summaries"

    /// 以前翻过的 Reddit 帖子、YouTube 视频，列表那一行的简介换成译文（待定第 184 张）：这张改好以前翻译只换了标题、简介还是原文。
    /// 开库时照原始数据和译文把这几条的列表信息重算一回（不写 内容.md、不动图片）；都换成了记一笔，以后不再过；没换成的下次开库再试
    static func redoTranslatedSummaries(_ database: CoreDatabase, root: URL, timeZone: TimeZone, sources: [Source],
                                        log: @escaping (String) -> Void = AgentLog.write) throws {
        try redo(translatedSummariesKey, try database.previews.translated(sources: [Source.reddit.id, Source.youtube.id]), database, root: root,
                 timeZone: timeZone, sources: sources, log: log) {
            "第 \($0) 条收藏列表那一行的简介没换成译文，下次开后台再试：\($1)"
        } rest: {
            "还有 \($0) 条收藏列表那一行的简介也没换成译文，没逐条记，下次开后台再试"
        }
    }

    /// 核心库 settings 里记「一条里 4 张以后的图也进列表了」的那一格
    static let fourPicturesKey = "list_media_past_four"

    /// 以前一条推文在列表里最多记 4 张图，现在多图左右滑着看全（界面整理第 02 张）：正好记了 4 张的重算一回，补上后面的。
    /// 缩略图当时就都做了，只是没记进列表；不写 内容.md、不动图片
    static func redoFourPictures(_ database: CoreDatabase, root: URL, timeZone: TimeZone, sources: [Source],
                                 log: @escaping (String) -> Void = AgentLog.write) throws {
        try redo(fourPicturesKey, try database.previews.withFourPictures(), database, root: root, timeZone: timeZone, sources: sources, log: log) {
            "第 \($0) 条收藏列表里第 4 张以后的图没补上，下次开后台再试：\($1)"
        } rest: {
            "还有 \($0) 条收藏列表里第 4 张以后的图也没补上，没逐条记，下次开后台再试"
        }
    }

    /// 核心库 settings 里记「网页列表那一张排过队了」的那一格
    static let webCoversKey = "web_covers_stored"

    /// 以前网页列表那一张照「下载媒体」只记原地址，有的网站不许别处直接引用，列表上是一块空白（网页这条线第 07 张）：
    /// 排上队下一回，后台开起来下载工人就领走
    static func queueWebCovers(_ database: CoreDatabase) throws {
        guard try database.setting(webCoversKey) == nil else { return }
        try database.backfill.queueListed(source: Source.web.id, at: Date())
        try database.setSetting(webCoversKey, "1")
    }

    /// 核心库 settings 里记「拖进来的视频补过封面了」的那一格
    static let localVideoCoversKey = "local_video_covers"

    /// 做封面以前拖进来的视频，列表那一行没记配图（卡片一直是空底）：重算一回补上
    static func redoLocalVideoCovers(_ database: CoreDatabase, root: URL, timeZone: TimeZone, sources: [Source],
                                     log: @escaping (String) -> Void = AgentLog.write) throws {
        try redo(localVideoCoversKey, try database.previews.of(source: Source.video.id), database, root: root, timeZone: timeZone,
                 sources: sources, log: log) {
            "第 \($0) 条视频的封面没补上，下次开后台再试：\($1)"
        } rest: {
            "还有 \($0) 条视频的封面也没补上，没逐条记，下次开后台再试"
        }
    }

    /// 开库时把这几条的列表信息照原始数据重算一回：都成了在 settings 里记一笔，以后不再过；有没成的下次开库再试。
    /// 没成的只逐条记前几条（failed 是一条怎么写），其余合成一句（rest），和 backfillPreviews 一样
    private static func redo(_ key: String, _ items: @autoclosure () throws -> [(id: Int64, source: String, folder: String, saved: Date)],
                             _ database: CoreDatabase, root: URL, timeZone: TimeZone, sources: [Source],
                             log: @escaping (String) -> Void, failed: (Int64, any Error) -> String, rest: @escaping (Int) -> String) throws {
        guard try database.setting(key) == nil else { return }
        var all = true
        var missed = AgentLogBatch(summary: rest, log: log)
        for item in try items() {
            guard let source = sources.first(where: { $0.id == item.source }) else { continue }
            do {
                if let preview = try preview(item.folder, saved: item.saved, source, root: root, timeZone: timeZone) {
                    try database.previews.backfill(item: item.id, preview: preview)
                }
            } catch {
                all = false
                missed.write(failed(item.id, error))
            }
        }
        missed.finish()
        if all { try database.setSetting(key, "1") }
    }

    /// 照原始数据和译文、视频文字（Annotations）算这条的列表信息
    private static func preview(_ folder: String, saved: Date, _ source: Source, root: URL, timeZone: TimeZone) throws -> ListPreview? {
        let folder = root.appending(path: folder)
        let raw = try JSONValue.parse(Data(contentsOf: folder.appending(path: rawDataFile)))
        return try source.adapter.contents(raw, saved: saved, timeZone: timeZone, annotations: Annotations.read(in: folder)).preview
    }
}
