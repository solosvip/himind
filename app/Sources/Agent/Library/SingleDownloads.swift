import Foundation
import Shared

// 单独下载、单独删除（下载与导出第 02 张）在核心库里的那几样，记在 files 表上：single 是用户单独下载的记号，poster 是视频封面（不算进张数）。
// 下：还没下的、没下成的排进马上下或慢慢下，存好的只记上记号。删：存好的、排着的改回只记地址，文件由资料库挪走（撤销时挪回来）。
// 一张图在对话里出现两次（两个文件名）只算一件、一起动。状态的名字照 DownloadRecords。
struct SingleDownloads {
    private let database: SQLite

    init(_ database: SQLite) { self.database = database }

    /// 删掉以前这个文件怎样（撤销照它改回去）
    struct Former: Sendable, Equatable {
        let file: DownloadRecords.StoredFile
        let state: DownloadRecords.State
        let quality: Int64?
        let single: Bool
        let pick: String?
        let poster: Bool
    }

    /// 这几条收藏都在不在；写了文件名的，这条里有没有它
    func exists(_ target: MediaAPI.Target) throws -> Bool {
        let (filter, values) = Self.items(target.ids)
        if let file = target.file {
            return try !database.rows("SELECT 1 FROM files WHERE item_id \(filter) AND name = ?", values + [.text(file)]).isEmpty
        }
        return try database.rows("SELECT COUNT(*) FROM items WHERE id \(filter)", values)[0][0].integer == Int64(Set(target.ids).count)
    }

    func state(_ target: MediaAPI.Target) throws -> MediaAPI.State {
        let (filter, values) = Self.chosen(target)
        var state = MediaAPI.State()
        // 视频另挑了一档、还没下好的：存着的那份照旧算存好；没存着的算在下（没下成算没下成）
        let rows = try database.rows(
            """
            SELECT video, now, COUNT(*) FROM (
              SELECT kind = 'video' AS video, MIN(CASE WHEN state = 'done' THEN 'done' WHEN pick IS NULL THEN state WHEN pick_error IS NULL THEN 'pending' ELSE 'failed' END) AS now
              FROM files WHERE poster = 0 AND \(filter) GROUP BY item_id, url, kind
            ) GROUP BY 1, 2
            """,
            values
        )
        for row in rows {
            guard let now = row[1].text.flatMap(DownloadRecords.State.init), let count = row[2].integer.map(Int.init) else { continue }
            let kind: WritableKeyPath<MediaAPI.State, MediaAPI.Counts> = row[0].integer == 1 ? \.videos : \.images
            let place: WritableKeyPath<MediaAPI.Counts, Int> = switch now {
            case .done: \.done
            case .pending, .slow: \.waiting
            case .failed: \.failed
            case .remote: \.remote
            case .gone: \.gone
            }
            state[keyPath: kind.appending(path: place)] += count
        }
        if state.images.failed + state.videos.failed > 0 {
            state.reason = try database.rows(
                """
                SELECT COALESCE(pick_error, error) AS why FROM files
                WHERE poster = 0 AND (state = 'failed' OR pick_error IS NOT NULL) AND why IS NOT NULL AND \(filter)
                GROUP BY why ORDER BY COUNT(*) DESC, why LIMIT 1
                """,
                values
            ).first?[0].text
        }
        return state
    }

    /// 单独下载：记上记号，没下的、没下成的排上；slowly 是排进慢慢下，不然马上下（慢慢下里排着的也提上来）。
    /// 视频另挑的那档还在下的不另排；那档没下成的再试那档。回哪几条收藏有新排上的
    func queue(_ target: MediaAPI.Target, slowly: Bool, at time: Date) throws -> [Int64] {
        let (filter, values) = Self.chosen(target)
        return try database.transaction {
            try database.execute("UPDATE files SET single = 1 WHERE state != 'gone' AND \(filter)", values)
            let again = try database.rows("SELECT DISTINCT item_id FROM files WHERE pick IS NOT NULL AND pick_error IS NOT NULL AND \(filter)", values)
            try database.execute("UPDATE files SET pick_error = NULL WHERE pick IS NOT NULL AND \(filter)", values)
            let waiting = "pick IS NULL AND state IN (\(slowly ? "'remote', 'failed'" : "'remote', 'failed', 'slow'")) AND \(filter)"
            let items = try database.rows("SELECT DISTINCT item_id FROM files WHERE \(waiting)", values)
            try database.execute("UPDATE files SET state = ?, error = NULL, updated_at = ? WHERE \(waiting)",
                                 [.text(slowly ? "slow" : "pending"), .text(CoreDatabase.timestamp(time))] + values)
            return Array(Set((again + items).compactMap { $0[0].integer })).sorted()
        }
    }

    /// 单独删除：存好的、排着的、没下成的改回只记地址，记号去掉。回它们原来怎样
    func unload(_ target: MediaAPI.Target, at time: Date) throws -> [Former] {
        let (filter, values) = Self.chosen(target)
        let doomed = "(state IN ('done', 'pending', 'slow', 'failed') OR pick IS NOT NULL) AND \(filter)"
        return try database.transaction {
            let former = try database.rows("SELECT item_id, name, url, kind, state, quality, single, pick, poster FROM files WHERE \(doomed) ORDER BY item_id, rowid", values)
                .compactMap { row -> Former? in
                    guard let item = row[0].integer, let name = row[1].text, let url = row[2].text, let kind = row[3].text.flatMap(Contents.File.Kind.init),
                          let state = row[4].text.flatMap(DownloadRecords.State.init) else { return nil }
                    return Former(file: .init(item: item, name: name, url: url, kind: kind), state: state, quality: row[5].integer,
                                  single: row[6].integer == 1, pick: row[7].text, poster: row[8].integer == 1)
                }
            try database.execute(
                """
                UPDATE files SET state = CASE state WHEN 'gone' THEN 'gone' ELSE 'remote' END, error = NULL, quality = NULL, thumbnail = 0, thumbnail_version = NULL,
                  single = 0, pick = NULL, pick_error = NULL, updated_at = ?
                WHERE \(doomed)
                """,
                [.text(CoreDatabase.timestamp(time))] + values
            )
            return former
        }
    }

    /// 撤销时这个文件还是删掉后的样子（没有又下回来、没有改名换地址）
    func isUnloaded(_ former: Former) throws -> Bool {
        try !database.rows("SELECT 1 FROM files WHERE item_id = ? AND name = ? AND url = ? AND kind = ? AND state = 'remote' AND pick IS NULL",
                           Self.key(former.file)).isEmpty
    }

    /// 撤销单独删除：照原来的改回去（缩略图另做）
    func restore(_ former: Former, at time: Date) throws {
        try database.execute(
            """
            UPDATE files SET state = ?, quality = ?, single = ?, pick = ?, updated_at = ?
            WHERE item_id = ? AND name = ? AND url = ? AND kind = ? AND state = 'remote'
            """,
            [.text(former.state.rawValue), former.quality.map(SQLite.Value.integer) ?? .null, .integer(former.single ? 1 : 0),
             former.pick.map(SQLite.Value.text) ?? .null, .text(CoreDatabase.timestamp(time))] + Self.key(former.file)
        )
    }

    /// 合并收藏：别的那几条里单独下载的（原地址），合过来以后照样是
    func urls(of items: [Int64]) throws -> Set<String> {
        guard !items.isEmpty else { return [] }
        let (filter, values) = Self.items(items)
        return Set(try database.rows("SELECT url FROM files WHERE single = 1 AND item_id \(filter)", values).compactMap { $0[0].text })
    }

    private static func key(_ file: DownloadRecords.StoredFile) -> [SQLite.Value] {
        [.integer(file.item), .text(file.name), .text(file.url), .text(file.kind.rawValue)]
    }

    /// 这几条里来源是 sources 的、内容已经有了的几条（YouTube 的视频不下进资料库、导出时才现下：MediaAPI.Counts.exportOnly，YouTube这条线第 09 张）
    func count(_ ids: [Int64], from sources: [String]) throws -> Int {
        guard !ids.isEmpty, !sources.isEmpty else { return 0 }
        let (filter, values) = Self.items(ids)
        let from = "IN (\(Array(repeating: "?", count: sources.count).joined(separator: ",")))"
        let rows = try database.rows("SELECT COUNT(*) FROM items WHERE id \(filter) AND source \(from) AND needs_completion = 0",
                                     values + sources.map { .text($0) })
        return Int(rows.first?.first?.integer ?? 0)
    }

    private static func items(_ ids: [Int64]) -> (String, [SQLite.Value]) {
        ("IN (\(Array(repeating: "?", count: ids.count).joined(separator: ",")))", ids.map { .integer($0) })
    }

    /// files 表里「要动的那几个」的条件：这几条收藏的全部；写了文件名的，那个文件和同一张图的另几个名字
    private static func chosen(_ target: MediaAPI.Target) -> (String, [SQLite.Value]) {
        let (filter, values) = items(target.ids), downloaded = "NOT \(ProjectCover.isOwnRow)"
        guard let file = target.file else { return ("item_id \(filter) AND \(downloaded)", values) }
        let same = "(url, kind) IN (SELECT url, kind FROM files WHERE item_id \(filter) AND name = ?)"
        return ("item_id \(filter) AND \(downloaded) AND \(same)", values + values + [.text(file)])
    }
}
