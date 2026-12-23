import Foundation
import Shared

// 下载记录里缩略图的那几样：哪些要做、做好了记上、没了重做（缩略图在 缓存/缩略图/，丢了能重建）。
extension DownloadRecords {
    /// 整个缩略图缓存被清掉了：全都要重做
    func forgetAllThumbnails() throws {
        try database.execute("UPDATE files SET thumbnail = 0, thumbnail_version = NULL")
    }

    /// 这几个名字的缩略图没改成名：重做
    func forgetThumbnails(item: Int64, names: [String]) throws {
        for name in names {
            try database.execute("UPDATE files SET thumbnail = 0, thumbnail_version = NULL WHERE item_id = ? AND name = ?", [.integer(item), .text(name)])
        }
    }

    /// 存好了、列表里显示、还没有缩略图的。一张图有两个名字时只列一次（name 是其中一个，从它做）
    func missingThumbnails() throws -> [StoredFile] {
        try database.rows(
            """
            SELECT item_id, MIN(name), url, kind FROM files WHERE state = 'done' AND listed = 1 AND thumbnail = 0
            GROUP BY item_id, url, kind
            """
        ).compactMap(Self.storedFile)
    }

    /// 这张图存好了、列表里显示的那几个名字（写缩略图用）；写完记上
    func listedNames(item: Int64, url: String, kind: Contents.File.Kind) throws -> [String] {
        try database.rows("SELECT name FROM files WHERE item_id = ? AND url = ? AND kind = ? AND state = 'done' AND listed = 1",
                          [.integer(item), .text(url), .text(kind.rawValue)]).compactMap { $0[0].text }
    }

    func thumbnailDone(item: Int64, names: [String]) throws {
        for name in names {
            try database.execute("UPDATE files SET thumbnail = 1, thumbnail_version = ? WHERE item_id = ? AND name = ?",
                                 [.text(UUID().uuidString), .integer(item), .text(name)])
        }
    }
}
