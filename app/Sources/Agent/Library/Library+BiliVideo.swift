import Foundation
import Shared

// 哔哩哔哩的视频下到本机要问资料库的几句（哔哩哔哩这条线第 06 张，BiliVideoFile）。
// 多集的只把存的时候在看的那一集登记成文件；在选集里点了别的集（第 07 张），要下、要转写时才登记它，光看看不登记。
extension Library {
    /// 这一集还没登记成文件（file 是 视频/ 里的名字）：回是哪一集；登记过的、没有这一集的、别的收藏都是 nil
    func unfiledBiliPart(item: Int64, file: String?) throws -> BiliPart? {
        guard let file, let video = try biliVideo(item), let part = video.parts.first(where: { BiliContents.videoName($0.page) == file }),
              !video.filed.contains(part.page) else { return nil }
        return BiliPart(id: video.id, page: part.page)
    }

    /// 登记这一集：照原始数据重写 内容.md、重记文件，只记地址、不排队，下不下由叫的地方定
    func file(_ part: BiliPart, item id: Int64) throws {
        guard let item = try database.detailItem(id) else { return }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard case .object(var raw)? = try existingRawData(in: folder) else { return }
        let filed = try BiliVideo(raw["raw"] ?? .null, filed: raw[BiliAdapter.filedKey] ?? .null).filed
        raw[BiliAdapter.filedKey] = .array(Set(filed + [part.page]).sorted().map { .int(Int64($0)) })
        let rule = DownloadRecords.Rule(download: try downloadsMedia(.bili), recordOnly: [.video])
        try rebuild(item: id, source: .bili, raw: .object(raw), saved: item.savedAt, in: folder, rule: rule)
    }

    /// 下到几成了：记下，隔一会儿告诉窗口一回。只当成标记变了：内容没变，不耽误同时来的重新抓取
    nonisolated func heardBili(_ share: Double, part: BiliPart, item: Int64?) {
        if biliProgress.hear(share, of: part), let item { changes.record([item], content: false) }
    }

    private func biliVideo(_ item: Int64) throws -> BiliVideo? {
        guard let found = try database.detailItem(item), found.source == Source.bili.id, !found.needsCompletion,
              let raw = try existingRawData(in: root.appending(path: found.folder, directoryHint: .isDirectory)) else { return nil }
        return try? BiliVideo(raw["raw"], filed: raw[BiliAdapter.filedKey])
    }

    /// 这一集页面上写的是几秒：下完照它核对是不是只给了一段试看；不知道是 nil
    func biliSeconds(item: Int64, part: BiliPart) -> Int? {
        guard let video = try? biliVideo(item) else { return nil }
        return video.parts.first { $0.page == part.page }?.seconds ?? (video.parts.count > 1 ? nil : video.seconds)
    }

    /// 用户答应下工具了：以前因为没有工具没下成的（开着「下载媒体」时自动下的），接着排上
    func retryWaitingForTool() throws {
        let items = try database.downloads.requeue(reason: BiliVideoFile.noTool, at: now())
        if !items.isEmpty { changes.record(items) }
    }

    /// 单独下载、导出这几条时要现下的哔哩哔哩视频；还没登记的那一集也算
    func biliVideosLeft(_ target: MediaAPI.Target) throws -> [String] {
        let unfiled = try target.ids.first.flatMap { try unfiledBiliPart(item: $0, file: target.file) }
        return try database.downloads.biliVideosLeft(target) + (unfiled.map { [$0.address] } ?? [])
    }

    /// 补下载时要下的哔哩哔哩视频
    func biliVideosLeft(_ choice: SettingsAPI.MediaChoice) throws -> [String] {
        choice.videos.contains(Source.bili.id) ? try database.downloads.biliVideosLeft(nil) : []
    }
}

extension DownloadRecords {
    /// 因为这个原因没下成的重新排队；回哪几条收藏
    func requeue(reason: String, at time: Date) throws -> [Int64] {
        let filter = "state = 'failed' AND error = ?"
        let items = try database.rows("SELECT DISTINCT item_id FROM files WHERE \(filter)", [.text(reason)]).compactMap { $0[0].integer }
        try database.execute("UPDATE files SET state = 'pending', error = NULL, updated_at = ? WHERE \(filter)",
                             [.text(CoreDatabase.timestamp(time)), .text(reason)])
        return items
    }

    /// 还没下到本机的那几集的地址（原网站没有了的不算）；target 是 nil 就是整个资料库里的
    func biliVideosLeft(_ target: MediaAPI.Target?) throws -> [String] {
        var filter = "", values: [SQLite.Value] = [.text(Source.bili.id), .text(Contents.File.Kind.video.rawValue)]
        if let target {
            filter = " AND files.item_id IN (\(target.ids.map { _ in "?" }.joined(separator: ",")))"
            values += target.ids.map(SQLite.Value.integer)
            if let file = target.file {
                filter += " AND files.name = ?"
                values.append(.text(file))
            }
        }
        return try database.rows(
            """
            SELECT files.url FROM files JOIN items ON items.id = files.item_id
            WHERE items.source = ? AND files.kind = ? AND files.state NOT IN ('done', 'gone')\(filter)
            """,
            values
        ).compactMap { $0[0].text }
    }
}
