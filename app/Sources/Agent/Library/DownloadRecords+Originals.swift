import Foundation

// 看大图里存只记了原地址的图（Shared 的 OriginalAPI，待定第 42 张）：照原网站的地址认出是哪条收藏里的哪一张。
// 详情里画的 src 就是这里的 COALESCE(variant, url)（Library+Detail 的 detailLookup）；
// Instagram 的图画的是带签名的那个，记在 preview 里（InsMedia）。
extension DownloadRecords {
    struct Original: Equatable {
        let item: Int64
        let kind: Contents.File.Kind
        let state: State
    }

    /// 记着这个原网站地址的那张图或那段动图；不是哪条收藏里的（视频、头像也不算）是 nil
    func original(at download: String) throws -> Original? {
        guard let row = try database.rows("""
            SELECT item_id, kind, state FROM files WHERE kind IN (?, ?)
              AND (COALESCE(variant, url) = ? OR (preview = ? AND url LIKE 'https://www.instagram.com/p/%')) ORDER BY item_id LIMIT 1
            """, [.text(Contents.File.Kind.image.rawValue), .text(Contents.File.Kind.clip.rawValue), .text(download), .text(download)]).first,
              let item = row[0].integer, let kind = row[1].text.flatMap(Contents.File.Kind.init), let state = row[2].text.flatMap(State.init) else {
            return nil
        }
        return Original(item: item, kind: kind, state: state)
    }
}
