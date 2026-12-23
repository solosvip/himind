import Foundation
import Shared

// 设置「统计」的「媒体」（统计页第 02 张）：图片、动图、视频、头像各下好了几个、还没下几个、没下成几个，照下载记录数（files、avatars）。
// 收藏的媒体不算废纸篓里那几条的；头像跟着作者走（账号图），一人一份，都算。图片含文章插图、视频封面（和设置「下载媒体」的「图片」一样）。
// 还没下（remote）：只记了原地址的（设置里没勾下载、公众号的图），和排着下的（pending、slow）；没下成（failed）：原网站拿不到或下载出错。
struct MediaTallies {
    private let database: SQLite

    init(_ database: SQLite) { self.database = database }

    /// 每种一个，照 SettingsAPI.storageMedia 的顺序；monthStart 起存好的视频另数一个（本月下载的视频）
    func counts(monthStart: Date) throws -> StatsAPI.Media {
        let states = """
            SUM(state = 'done'), SUM(state IN ('remote', 'pending', 'slow')), SUM(state = 'failed')
            """
        var kinds: [String: StatsAPI.MediaCounts] = [:]
        let files = try database.rows("""
            SELECT kind, \(states) FROM files JOIN items ON items.id = files.item_id
            WHERE items.trashed_at IS NULL GROUP BY kind
            """)
        for row in files {
            guard let kind = row[0].text else { continue }
            kinds[kind] = Self.counts(kind, row)
        }
        if let row = try database.rows("SELECT 'avatar', \(states) FROM avatars").first { kinds["avatar"] = Self.counts("avatar", row) }
        let month = try database.rows("""
            SELECT COUNT(*) FROM files JOIN items ON items.id = files.item_id
            WHERE items.trashed_at IS NULL AND kind = 'video' AND state = 'done' AND files.updated_at >= ?
            """, [.text(CoreDatabase.timestamp(monthStart))]).first?[0].integer ?? 0
        let all = SettingsAPI.storageMedia.map { kinds[$0] ?? StatsAPI.MediaCounts(name: $0, stored: 0, remote: 0, failed: 0) }
        return StatsAPI.Media(kinds: all, videosThisMonth: Int(month))
    }

    private static func counts(_ name: String, _ row: [SQLite.Value]) -> StatsAPI.MediaCounts {
        StatsAPI.MediaCounts(name: name, stored: Int(row[1].integer ?? 0), remote: Int(row[2].integer ?? 0), failed: Int(row[3].integer ?? 0))
    }
}
