import Foundation
import Shared

// 哔哩哔哩的视频下到本机要问资料库的几句（哔哩哔哩这条线第 06 张，BiliVideoFile）
extension Library {
    /// 这一集页面上写的是几秒：下完照它核对是不是只给了一段试看；不知道是 nil
    func biliSeconds(item: Int64, part: BiliPart) -> Int? {
        guard let found = try? database.detailItem(item), found.source == Source.bili.id,
              let raw = try? existingRawData(in: root.appending(path: found.folder, directoryHint: .isDirectory)),
              let video = try? BiliVideo(raw["raw"]) else { return nil }
        return video.parts.first { $0.page == part.page }?.seconds ?? (video.parts.count > 1 ? nil : video.seconds)
    }

    /// 用户答应下工具了：以前因为没有工具没下成的（开着「下载媒体」时自动下的），接着排上
    func retryWaitingForTool() throws {
        let items = try database.downloads.requeue(reason: BiliVideoFile.noTool, at: now())
        if !items.isEmpty { changes.record(items) }
    }

    /// 单独下载、导出这几条时要现下的哔哩哔哩视频
    func biliVideosLeft(_ target: MediaAPI.Target) throws -> [String] {
        try database.downloads.biliVideosLeft(target)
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
