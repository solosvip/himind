import Foundation
import Shared

/// 列表的派生信息和可用图片版本；和 items 一起写入。列表整段只查核心库，不打开收藏文件夹。
final class ItemPreviews {
    private struct Details {
        let name: String
        let stats: WindowAPI.Stats
        let author: String
        let version: String?
        let summary: String?
        let noteCount: Int?
        let duration: Int?
        let place: String?
    }
    private let database: SQLite
    init(_ database: SQLite) { self.database = database }

    /// 启动补旧收藏时没有收件事务；整条一起落库，失败仍算缺失，下次启动可重试。
    func backfill(item: Int64, preview: ListPreview) throws {
        try database.transaction { try record(item: item, preview: preview) }
    }

    func record(item: Int64, preview: ListPreview) throws {
        let stats = preview.stats
        try database.execute("""
            INSERT INTO item_previews (item_id, author_name, replies, reposts, likes, views, summary, note_count, duration, place)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT (item_id) DO UPDATE SET author_name = excluded.author_name, replies = excluded.replies,
              reposts = excluded.reposts, likes = excluded.likes, views = excluded.views, summary = excluded.summary, note_count = excluded.note_count,
              duration = excluded.duration, place = excluded.place,
              likes_now = CASE WHEN likes IS excluded.likes THEN likes_now END
            """, [.integer(item), .text(preview.authorName)] + [stats?.replies, stats?.reposts, stats?.likes, stats?.views].map(Self.number)
                + [preview.summary.map(SQLite.Value.text) ?? .null, Self.number(preview.noteCount.map(Int64.init)),
                   Self.number(preview.duration.map(Int64.init)), preview.place.map(SQLite.Value.text) ?? .null])
        try database.execute("DELETE FROM preview_media WHERE item_id = ?", [.integer(item)])
        for (position, media) in preview.media.prefix(ListPreview.mostMedia).enumerated() {
            try database.execute("INSERT INTO preview_media (item_id, position, name, kind, width, height) VALUES (?, ?, ?, ?, ?, ?)",
                                 [.integer(item), .integer(Int64(position)), .text(media.name), .text(media.kind.rawValue),
                                  .integer(Int64(media.width)), .integer(Int64(media.height))])
        }
    }

    func enrich(_ items: [WindowAPI.Item]) throws -> [WindowAPI.Item] {
        guard !items.isEmpty else { return [] }
        let marks = Array(repeating: "?", count: items.count).joined(separator: ",")
        let ids = items.map { SQLite.Value.integer($0.id) }
        let rows = try database.rows("""
            SELECT p.item_id, p.author_name, p.replies, p.reposts, COALESCE(p.likes_now, p.likes), p.views, a.version, i.author_id, p.summary, p.note_count,
                   p.duration,
              p.place
            FROM item_previews p JOIN items i ON i.id = p.item_id
            LEFT JOIN avatars a ON a.source = i.source AND a.author_id = i.author_id AND a.state = 'done'
            WHERE p.item_id IN (\(marks))
            """, ids)
        var details: [Int64: Details] = [:]
        for row in rows {
            if let id = row[0].integer, let name = row[1].text, let author = row[7].text {
                details[id] = Details(name: name, stats: WindowAPI.Stats(replies: row[2].integer, reposts: row[3].integer,
                                                                      likes: row[4].integer, views: row[5].integer),
                                      author: author, version: row[6].text, summary: row[8].text, noteCount: row[9].integer.map(Int.init),
                                      duration: row[10].integer.map(Int.init), place: row[11].text)
            }
        }
        let mediaRows = try database.rows("""
            SELECT p.item_id, p.kind, p.width, p.height, p.name, f.thumbnail_version, f.thumbnail, f.state, f.preview, f.url, l.bytes, l.name
            FROM preview_media p LEFT JOIN files f ON f.item_id = p.item_id AND f.name = p.name LEFT JOIN local_files l ON l.item_id = p.item_id
            WHERE p.item_id IN (\(marks)) ORDER BY p.item_id, p.position
            """, ids)
        var media: [Int64: [WindowAPI.Media]] = [:]
        let storedOnly = Set(items.filter { Self.storedOnly.contains($0.source) }.map(\.id))
        for row in mediaRows {
            if let id = row[0].integer, let kind = row[1].text.flatMap(WindowAPI.Media.Kind.init(rawValue:)),
               let width = row[2].integer, let height = row[3].integer {
                let state = row[7].text.flatMap(DownloadRecords.State.init(rawValue:))
                if storedOnly.contains(id), let state, state != .done, state != .pending { continue }
                let thumb = Self.thumb(id, state, name: row[4].text, version: row[6].integer == 1 ? row[5].text : nil, preview: row[8].text,
                                       url: kind != .clip ? row[9].text : nil, bytes: row[10].integer)
                let moving = kind == .image && row[11].text?.lowercased().hasSuffix(".gif") == true
                media[id, default: []].append(.init(kind: kind, width: Int(width), height: Int(height), thumb: thumb, gone: state == .gone, moving: moving))
            }
        }
        return items.map { original in
            var item = original
            if let detail = details[item.id] {
                item.authorName = detail.name.isEmpty ? item.authorHandle : detail.name
                item.stats = detail.stats.hasValues ? detail.stats : nil
                item.summary = detail.summary
                item.noteCount = detail.noteCount
                item.duration = detail.duration.map(Self.durationText)
                item.place = detail.place
                item.avatar = detail.version.flatMap { version in
                    ListImage(path: "/avatar/\(item.source)/\(detail.author)", version: version)?.string
                }
            }
            item.media = media[item.id] ?? []
            return item
        }
    }

    /// 封面来自各式各样的网站的来源（网页；GitHub 的封面常是说明书里别处的图）：列表那一张只画本机存着的（还在下的先占着位），
    /// 取不到、用户删掉了的照没图的排。有的网站不许别处直接引用它的图，照原地址画是一大块空白（网页这条线第 07 张）
    private static let storedOnly: Set<String> = [Source.web.id, Source.github.id]

    /// 一张小图的地址；没有是 nil。version 是缩略图的版本，没做好的没有
    private static func thumb(_ item: Int64, _ state: DownloadRecords.State?, name: String?, version: String?, preview: String?, url: String?,
                              bytes: Int64?) -> String? {
        switch state {
        case .done: version.flatMap { version in name.flatMap { ListImage(path: "/thumb/\(item)/\(thumbnailName($0))", version: version)?.string } }
        // 不下载的（媒体下载第 01 张）、排着慢慢下还没下到的（第 02 张）：列表从原网站拿小一档的；动图只能拿它的静态图，没有就空着
        case .remote, .slow: preview ?? url
        // 电脑上的文件没有下载记录：小图取的时候现做
        case nil: bytes.flatMap { LocalThumbnails.address(item: item, bytes: $0) }
        default: nil
        }
    }

    /// 这几条收藏各自的封面和它的宽、高：列表那一行里的头一张小图；没有的不写（知识库的条目，v0.4.719）
    func covers(_ items: [Int64]) throws -> [Int64: (url: String, size: [Int])] {
        guard !items.isEmpty else { return [:] }
        let marks = Array(repeating: "?", count: items.count).joined(separator: ",")
        var covers: [Int64: (url: String, size: [Int])] = [:]
        for row in try database.rows("""
            SELECT p.item_id, i.source, p.kind, p.name, f.state, f.thumbnail, f.thumbnail_version, f.preview, f.url, l.bytes, p.width, p.height
            FROM preview_media p JOIN items i ON i.id = p.item_id LEFT JOIN files f ON f.item_id = p.item_id AND f.name = p.name
              LEFT JOIN local_files l ON l.item_id = p.item_id
            WHERE p.item_id IN (\(marks)) ORDER BY p.item_id, p.position
            """, items.map(SQLite.Value.integer)) {
            let state = row[4].text.flatMap(DownloadRecords.State.init(rawValue:))
            guard let id = row[0].integer, covers[id] == nil, state == .done || row[1].text.map(Self.storedOnly.contains) != true else { continue }
            covers[id] = Self.thumb(id, state, name: row[3].text, version: row[5].integer == 1 ? row[6].text : nil, preview: row[7].text,
                                    url: row[2].text != WindowAPI.Media.Kind.clip.rawValue ? row[8].text : nil, bytes: row[9].integer)
                .map { ($0, [Int(row[10].integer ?? 0), Int(row[11].integer ?? 0)]) }
        }
        return covers
    }

    /// 一条收藏里下好的头一段片子
    func film(_ item: Int64) throws -> String? {
        let first = "SELECT name, updated_at FROM files WHERE item_id = ? AND kind = 'video' AND state = 'done' AND name LIKE '%.mp4' ORDER BY name LIMIT 1"
        return try database.rows(first, [.integer(item)]).first.flatMap { row in
            row[0].text.flatMap { name in row[1].text.flatMap { ListImage(path: "/item/\(item)/\(name)", version: Self.originalVersion($0))?.string } }
        }
    }

    /// 一条收藏里这几张图（照下载地址认）的小图，条目写着讲的是第几张图时画（v0.4.719）
    func thumbs(item: Int64, urls: [String]) throws -> [String: String] {
        guard !urls.isEmpty else { return [:] }
        return try database.rows("""
            SELECT url, name, state, thumbnail, thumbnail_version, preview, kind FROM files
            WHERE item_id = ? AND url IN (\(urls.map { _ in "?" }.joined(separator: ",")))
            """, [.integer(item)] + urls.map(SQLite.Value.text)).reduce(into: [:]) { found, row in
            guard let url = row[0].text, let state = row[2].text.flatMap(DownloadRecords.State.init(rawValue:)) else { return }
            let image = row[6].text == Contents.File.Kind.image.rawValue
            found[url] = Self.thumb(item, state, name: row[1].text, version: row[3].integer == 1 ? row[4].text : nil, preview: row[5].text,
                url: image ? url : nil, bytes: nil)
        }
    }

    /// 卡片上写的时长：「0:15」「1:56」「1:02:03」
    static func durationText(_ seconds: Int) -> String {
        let h = seconds / 3600, m = seconds / 60 % 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// 一个来源里还列着的：编号、原文链接、现在写着的赞（GitHub 是星数）
    func likes(of source: Source) throws -> [(id: Int64, sourceId: String, url: String, likes: Int64?)] {
        try database.rows("""
            SELECT id, source_id, url, COALESCE(likes_now, likes) FROM items JOIN item_previews ON item_id = id WHERE source = ? AND trashed_at IS NULL
            """, [.text(source.id)]).compactMap { row in
            guard let id = row[0].integer, let own = row[1].text, let url = row[2].text else { return nil }
            return (id, own, url, row[3].integer)
        }
    }

    /// 后来问到的数；likes 是 nil 是问过了、没问到，照旧写原来的
    func setLikes(_ likes: Int64?, of item: Int64, at time: Date) throws {
        try database.execute("UPDATE item_previews SET likes_now = COALESCE(?, likes_now), likes_at = ? WHERE item_id = ?",
                             [Self.number(likes), .text(CoreDatabase.timestamp(time)), .integer(item)])
    }

    /// 这个来源里最久没问过现在是多少的那一条，要早过 time
    func stalest(of source: Source, before time: Date) throws -> (id: Int64, sourceId: String)? {
        try database.rows("""
            SELECT id, source_id FROM items JOIN item_previews ON item_id = id WHERE source = ? AND trashed_at IS NULL AND COALESCE(likes_at, updated_at) < ?
            ORDER BY COALESCE(likes_at, updated_at) LIMIT 1
            """, [.text(source.id), .text(CoreDatabase.timestamp(time))]).first.flatMap { row in
            guard let id = row[0].integer, let own = row[1].text else { return nil }
            return (id, own)
        }
    }

    /// 这个来源里列表上没有图的，新存的在前；说明书还没取来的（ReadmeRecords）不算
    func coverless(of source: Source) throws -> [(id: Int64, sourceId: String, url: String, folder: String)] {
        try database.rows("""
            SELECT id, source_id, url, folder FROM items WHERE source = ? AND trashed_at IS NULL AND needs_completion = 0
              AND NOT EXISTS (SELECT 1 FROM files WHERE item_id = id AND listed = 1) AND NOT EXISTS (SELECT 1 FROM github_readmes WHERE item_id = id)
            ORDER BY saved_at DESC, id DESC
            """, [.text(source.id)]).compactMap { row in
            guard let id = row[0].integer, let own = row[1].text, let url = row[2].text, let folder = row[3].text else { return nil }
            return (id, own, url, folder)
        }
    }

    /// 每条只补一次；原文件缺失或坏了的留下，下一次启动仍可重试。
    func missing() throws -> [(id: Int64, source: String, folder: String, saved: Date)] {
        try database.rows("""
            SELECT id, source, folder, saved_at FROM items LEFT JOIN item_previews ON item_id = id WHERE item_id IS NULL
            """).compactMap { row in
            guard let id = row[0].integer, let source = row[1].text, let folder = row[2].text,
                  let saved = row[3].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            return (id, source, folder, saved)
        }
    }

    /// 这几个来源里翻过的（列表那一行换成了译文的）；只存了链接、还没补全的没有译文，不在里面
    func translated(sources: [String]) throws -> [(id: Int64, source: String, folder: String, saved: Date)] {
        let marks = Array(repeating: "?", count: sources.count).joined(separator: ", ")
        return try database.rows("""
            SELECT id, source, folder, saved_at FROM items WHERE lead_translated IS NOT NULL AND source IN (\(marks)) ORDER BY id
            """, sources.map(SQLite.Value.text)).compactMap { row in
            guard let id = row[0].integer, let source = row[1].text, let folder = row[2].text,
                  let saved = row[3].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            return (id, source, folder, saved)
        }
    }

    /// 这个来源收着的全部
    func of(source: String) throws -> [(id: Int64, source: String, folder: String, saved: Date)] {
        try database.rows("SELECT id, folder, saved_at FROM items WHERE source = ? ORDER BY id", [.text(source)]).compactMap { row in
            guard let id = row[0].integer, let folder = row[1].text, let saved = row[2].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            return (id, source, folder, saved)
        }
    }

    /// 这个来源里列表上露着视频的
    func filmed(source: String) throws -> [Int64] {
        try database.rows("SELECT id FROM items WHERE source = ? AND EXISTS (SELECT 1 FROM preview_media WHERE item_id = id AND kind = 'video') ORDER BY id",
                          [.text(source)]).compactMap { $0[0].integer }
    }

    /// 列表里正好 4 张图的推文：以前一条最多记 4 张，后面的可能没记上（Library.redoFourPictures）
    func withFourPictures() throws -> [(id: Int64, source: String, folder: String, saved: Date)] {
        try database.rows("""
            SELECT id, source, folder, saved_at FROM items
            WHERE source = ? AND (SELECT COUNT(*) FROM preview_media WHERE item_id = id) = 4 ORDER BY id
            """, [.text(Source.x.id)]).compactMap { row in
            guard let id = row[0].integer, let source = row[1].text, let folder = row[2].text,
                  let saved = row[3].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            return (id, source, folder, saved)
        }
    }

    private static func number(_ value: Int64?) -> SQLite.Value { value.map(SQLite.Value.integer) ?? .null }
    static func thumbnailName(_ name: String) -> String { (name as NSString).deletingPathExtension + ".webp" }

    /// 已有的图片只补版本，不重下；生成后一直保留，到下一次真正换图或重做才变。
    func backfillVersions() throws {
        try database.execute("UPDATE files SET thumbnail_version = lower(hex(randomblob(16))) WHERE thumbnail = 1 AND thumbnail_version IS NULL")
        try database.execute("UPDATE avatars SET version = lower(hex(randomblob(16))) WHERE state = 'done' AND version IS NULL")
    }

    private func localBytes(_ item: Int64) throws -> Int64? {
        try database.rows("SELECT bytes FROM local_files WHERE item_id = ?", [.integer(item)]).first?[0].integer
    }

    private func localThumbnail(_ item: Int64) throws -> String? {
        try localBytes(item).flatMap { LocalThumbnails.address(item: item, bytes: $0) }
    }

    /// 列表那一行里画 shown 这个文件的是第几张（video：是视频的封面，那一张要照视频画），和一张小图：
    /// 有缩略图用缩略图，没有就用原图（只有图片能用原图，动图的原文件是 MP4）；没存好的没有（搜索第 07 张）
    func hitPlace(item: Int64, shown: String, video: Bool) throws -> (tile: Int?, thumb: String?) {
        let tiles = try database.rows("SELECT name, kind FROM preview_media WHERE item_id = ? ORDER BY position", [.integer(item)])
        let tile = tiles.firstIndex { $0[0].text == shown && (!video || $0[1].text == WindowAPI.Media.Kind.video.rawValue) }
        guard let file = try database.rows(
            "SELECT thumbnail, thumbnail_version, updated_at, kind FROM files WHERE item_id = ? AND name = ? AND state = 'done'",
            [.integer(item), .text(shown)]).first else { return (tile, try localThumbnail(item)) }
        if file[0].integer == 1, let version = file[1].text {
            return (tile, ListImage(path: "/thumb/\(item)/\(Self.thumbnailName(shown))", version: version)?.string)
        }
        guard file[3].text == Contents.File.Kind.image.rawValue, let updated = file[2].text else { return (tile, nil) }
        return (tile, ListImage(path: "/item/\(item)/\(shown)", version: Self.originalVersion(updated))?.string)
    }

    /// 这几条里本机有下好的图片、视频（动图算视频）的各是哪几条（搜索面板说「还在算」还是「没下载」，搜索第 07 张）。
    /// 视频的封面也是下好的图片：只有视频、还排着的那几条也数进图片（排完就不数了）
    func storedMedia(items: Set<Int64>) throws -> [Contents.Media.Kind: Set<Int64>] {
        var found: [Contents.Media.Kind: Set<Int64>] = [:]
        let ids = Array(items)
        for start in stride(from: 0, to: ids.count, by: 500) {
            let chunk = ids[start ..< min(start + 500, ids.count)]
            let marks = Array(repeating: "?", count: chunk.count).joined(separator: ",")
            for row in try database.rows("SELECT DISTINCT item_id, kind FROM files WHERE state = 'done' AND item_id IN (\(marks))",
                chunk.map { .integer($0) }) {
                guard let item = row[0].integer, let kind = row[1].text.flatMap(Contents.File.Kind.init(rawValue:)) else { continue }
                found[Contents.Media.Kind(kind), default: []].insert(item)
            }
        }
        return found
    }

    /// 详情里的原文件是哪种（在 图片/ 还是 视频/）；核心库里没有这个名字是 nil
    func originalKind(item: Int64, name: String) throws -> Contents.File.Kind? {
        try database.rows("SELECT kind FROM files WHERE item_id = ? AND name = ?", [.integer(item), .text(name)])
            .first?[0].text.flatMap(Contents.File.Kind.init(rawValue:))
    }

    func version(of target: ListImage.Target) throws -> String? {
        switch target {
        case .thumb(let item, let name):
            let clipName = (name as NSString).deletingPathExtension + ".mp4"
            return try database.rows("""
                SELECT thumbnail_version FROM files WHERE item_id = ? AND (name = ? OR name = ?) AND thumbnail = 1 AND state = 'done'
                """, [.integer(item), .text(name), .text(clipName)]).first?[0].text ?? localBytes(item).map(LocalThumbnails.version)
        case .avatar(let source, let author):
            return try database.rows("SELECT version FROM avatars WHERE source = ? AND author_id = ? AND state = 'done'",
                                     [.text(source), .text(author)]).first?[0].text
        case .original(let item, let name):
            return try database.rows("SELECT updated_at FROM files WHERE item_id = ? AND name = ? AND state = 'done'",
                                     [.integer(item), .text(name)]).first?[0].text.map(Self.originalVersion)
        case .wechatVideo, .local, .cover, .prompt, .frame:
            return nil
        }
    }

    /// 原尺寸图片的版本：存好的那一刻（files.updated_at），去掉地址里不收的冒号、点
    static func originalVersion(_ updatedAt: String) -> String {
        String(updatedAt.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" }.map(Character.init))
    }

    func itemsWithAvatar(source: String, author: String) throws -> [Int64] {
        try database.rows("SELECT id FROM items WHERE source = ? AND author_id = ? ORDER BY id", [.text(source), .text(author)]).compactMap { $0[0].integer }
    }
}
