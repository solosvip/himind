import Foundation

// 网页列表那一张用原版截图的（网页这条线第 10 张）：地址是 CoverShot.scheme 开头的那一行。
// 没拍成、先拿别的图顶着（或者空着）的，error 里记着 coverMissed：这一行照样是存好了、拿不到，下次开后台照这一句再拍。
extension DownloadRecords {
    static let coverMissed = "网页的封面没拍成"
    private static let isCover = "url LIKE '\(CoverShot.scheme)%'"
    /// 领活时截图那一件等同一条别的图都下完再领：拍不成要拿正文第一张图顶，那时用存好的那一份（Library.storedImage），不去原网站再要一次
    static let coverLast = " AND NOT (\(isCover) AND EXISTS (SELECT 1 FROM files AS body WHERE body.item_id = files.item_id"
        + " AND body.kind = files.kind AND body.state = 'pending' AND body.url NOT LIKE '\(CoverShot.scheme)%'))"

    /// 这一条要重拍的那一件；网页自己有封面的、用户删掉了下载的（只记着地址）是 nil
    func cover(of item: Int64) throws -> Job? {
        try database.rows("SELECT url FROM files WHERE item_id = ? AND \(Self.isCover) AND state NOT IN ('remote', 'slow')", [.integer(item)])
            .first?[0].text.map { Job(target: .file(item: item, url: $0), url: $0, kind: .image, listed: true) }
    }

    /// 改回等着下：原来那张先留着，存新的那一下整个换掉
    func reopenCover(of item: Int64, at time: Date) throws {
        try database.execute("UPDATE files SET state = 'pending', error = NULL, updated_at = ? WHERE item_id = ? AND \(Self.isCover)",
                             [.text(CoreDatabase.timestamp(time)), .integer(item)])
    }

    func noteCover(of item: Int64, missed: Bool) throws {
        try database.execute("UPDATE files SET error = ? WHERE item_id = ? AND \(Self.isCover) AND state IN ('done', 'gone')",
                             [missed ? .text(Self.coverMissed) : .null, .integer(item)])
    }

    /// 上回没拍成的，新收的在前
    func missedCovers() throws -> [Int64] {
        try database.rows("SELECT DISTINCT item_id FROM files WHERE \(Self.isCover) AND error = ? ORDER BY item_id DESC", [.text(Self.coverMissed)])
            .compactMap { $0[0].integer }
    }
}
