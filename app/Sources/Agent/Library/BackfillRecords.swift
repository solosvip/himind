import Foundation
import Shared

// 补下载、删掉已下载的（媒体下载第 02 张，规格 .scratch/媒体下载/spec.md）在核心库里的那几样，记在 files、avatars 两张表上：
// 补：只记地址的（remote）改成 slow（排着慢慢下）；慢慢下的队伍一个网站一个地领（nextSlow），存好、拿不到照 DownloadRecords 的规矩记。
// 删：存好的（done）改回只记地址，文件由资料库删。头像是固定资源，只补不删。
// 一张图在对话里出现两次（两个文件名）只算一件、只下一次。状态的名字、存好拿不到怎么记照 DownloadRecords。
struct BackfillRecords {
    private let database: SQLite

    init(_ database: SQLite) { self.database = database }

    /// 要补的有多少：图片（含动图、视频封面、文章插图）、视频、没下的头像，和每个网站各几件（估要多久用）
    struct Missing: Equatable {
        var images = 0
        var videos = 0
        var avatars = 0
        /// 视频按时长和码率估的大小加起来（媒体下载第 03 张）；videosUnknown 是估不出的那几个（原始数据里没写时长或码率）
        var videoBytes: Int64 = 0
        var videosUnknown = 0
        var hosts: [String: Int] = [:]
    }

    /// 网址里的网站（主机名，带端口）：慢慢下按它分开排。SQLite 里没有现成的，照「//」后面截到下一个「/」（导出照 HostTurns.site 算，一个写法）
    static func host(_ column: String) -> String {
        let rest = "substr(\(column), instr(\(column), '//') + 2)"
        return "(CASE WHEN instr(\(rest), '/') > 0 THEN substr(\(rest), 1, instr(\(rest), '/') - 1) ELSE \(rest) END)"
    }

    /// 挑中的那几样（哪些来源的图片、视频）里只记地址的，加上这几个来源没下的头像（头像不归开关管，补图片时一起补，只补视频时不带上）；已拿不到的、原地址过期了的不算。一样都没挑就是没有要补的
    func missing(_ choice: SettingsAPI.MediaChoice, at time: Date) throws -> Missing {
        var missing = Missing()
        guard !choice.isEmpty else { return missing }
        let (filter, values) = Self.reachable(choice, at: time)
        let files = try database.rows(
            """
            SELECT kind, \(Self.host("url")), COUNT(*), SUM(estimate), SUM(estimate IS NULL) FROM (
              SELECT kind, url, MAX(estimate) AS estimate FROM files WHERE state = 'remote' AND \(filter) GROUP BY item_id, url, kind
            ) GROUP BY 1, 2
            """,
            values
        )
        for row in files {
            guard let kind = row[0].text, let host = row[1].text, let count = row[2].integer.map(Int.init) else { continue }
            if kind == Contents.File.Kind.video.rawValue {
                missing.videos += count
                missing.videoBytes += row[3].integer ?? 0
                missing.videosUnknown += Int(row[4].integer ?? 0)
            } else {
                missing.images += count
            }
            missing.hosts[host, default: 0] += count
        }
        guard !choice.images.isEmpty else { return missing }
        let (from, sources) = Self.from(choice.images)
        for row in try database.rows("SELECT \(Self.host("url")), COUNT(*) FROM avatars WHERE state = 'remote' AND \(from) GROUP BY 1", sources) {
            guard let host = row[0].text, let count = row[1].integer.map(Int.init) else { continue }
            missing.avatars += count
            missing.hosts[host, default: 0] += count
        }
        return missing
    }

    /// 补：挑中的那几样里只记地址的、这几个来源没下的头像（挑了图片才带上），都排进慢慢下
    func enqueue(_ choice: SettingsAPI.MediaChoice, at time: Date) throws {
        guard !choice.isEmpty else { return }
        let (filter, values) = Self.reachable(choice, at: time)
        try database.transaction {
            try database.execute("UPDATE files SET state = 'slow', error = NULL, updated_at = ? WHERE state = 'remote' AND \(filter)",
                                 [.text(CoreDatabase.timestamp(time))] + values)
            if !choice.images.isEmpty { try queueAvatars(of: choice.images, at: time) }
        }
    }

    /// 这几个来源没下的头像排进慢慢下（不写是全部：导入旧推文导完时，导的时候头像只记地址）
    func queueAvatars(of sources: [String]? = nil, at time: Date) throws {
        let (from, values) = sources.map(Self.from) ?? ("1", [])
        try database.execute("UPDATE avatars SET state = 'slow', error = NULL, updated_at = ? WHERE state = 'remote' AND \(from)",
                             [.text(CoreDatabase.timestamp(time))] + values)
    }

    /// 「这几个来源的」（items、avatars 两张表都有 source 这一栏）
    private static func from(_ sources: [String]) -> (String, [SQLite.Value]) {
        ("source IN (\(Array(repeating: "?", count: sources.count).joined(separator: ",")))", sources.map { .text($0) })
    }

    /// 这个来源列表里显示、只记了原地址的图马上下（网页列表那一张以前没存，Library.queueWebCovers）
    func queueListed(source: String, at time: Date) throws {
        try database.execute(
            """
            UPDATE files SET state = 'pending', error = NULL, updated_at = ?
            WHERE state IN ('remote', 'slow') AND listed = 1 AND kind = 'image' AND item_id IN (SELECT id FROM items WHERE source = ?)
            """,
            [.text(CoreDatabase.timestamp(time)), .text(source)]
        )
    }

    /// 另外换上的封面（ProjectCover）只记了地址的马上排上，照 .封面/ 里那张存，不上网：以前「删除已下载的」连它一起删了，墙上只剩星图（2026-12-25 真出过）；
    /// 从备份恢复时 图片/ 里缺了的也靠它补回来
    func queueOwnCovers(at time: Date) throws {
        try database.execute("UPDATE files SET state = 'pending', error = NULL, updated_at = ? WHERE state IN ('remote', 'slow') AND \(ProjectCover.isOwnRow)",
                             [.text(CoreDatabase.timestamp(time))])
    }

    /// 这个来源里哪几条的 SVG 还叫 .webp（以前一律这么叫，Library+ReadmeImages）
    func misnamedVectors(source: String) throws -> [Int64] {
        try database.rows("""
            SELECT DISTINCT item_id FROM files JOIN items ON items.id = item_id
            WHERE source = ? AND (files.url LIKE '%.svg' OR files.url LIKE '%.svg?%') AND name NOT LIKE '%.svg' ORDER BY item_id
            """, [.text(source)]).compactMap { $0[0].integer }
    }

    /// 排着慢慢下的，每个网站还有几件
    func slowLeft() throws -> [String: Int] {
        var left: [String: Int] = [:]
        let rows = try database.rows(
            """
            SELECT \(Self.host("url")), COUNT(*) FROM (
              SELECT url FROM files WHERE state = 'slow' GROUP BY item_id, url, kind
              UNION ALL SELECT url FROM avatars WHERE state = 'slow'
            ) GROUP BY 1
            """
        )
        for row in rows {
            if let host = row[0].text, let count = row[1].integer { left[host] = Int(count) }
        }
        return left
    }

    /// 这个网站下一件慢慢下的：单独下载的先下（用户点了等着），再是头像（小，列表等着它），再按新存的收藏先下；onlySingles 只要单独下载的。skipping 是这一轮存不进去、连失败都记不上的
    /// 只取前 stuck.count + 1 件：其中最多 stuck.count 件跳过，总有一件能领（不把整条队伍读出来）
    func nextSlow(host: String, skipping stuck: Set<DownloadRecords.Job.Target>, onlySingles: Bool = false) throws -> DownloadRecords.Job? {
        if let job = try nextSlowFile(host: host, skipping: stuck, singles: true) { return job }
        guard !onlySingles else { return nil }
        let limit = SQLite.Value.integer(Int64(stuck.count + 1))
        let avatars = try database.rows(
            "SELECT source, author_id, url FROM avatars WHERE state = 'slow' AND \(Self.host("url")) = ? ORDER BY updated_at, source, author_id LIMIT ?",
            [.text(host), limit]
        )
        for row in avatars {
            guard let source = row[0].text, let author = row[1].text, let url = row[2].text else { continue }
            let job = DownloadRecords.Job(target: .avatar(source: source, authorId: author), url: url, kind: .image, listed: false)
            if !stuck.contains(job.target) { return job }
        }
        return try nextSlowFile(host: host, skipping: stuck, singles: false)
    }

    private func nextSlowFile(host: String, skipping stuck: Set<DownloadRecords.Job.Target>, singles: Bool) throws -> DownloadRecords.Job? {
        let files = try database.rows(
            """
            SELECT item_id, url, kind, MAX(listed), \(DownloadRecords.download) FROM files WHERE state = 'slow' AND single = ? AND \(Self.host("url")) = ?
            GROUP BY item_id, url, kind ORDER BY item_id DESC, MIN(rowid) LIMIT ?
            """,
            [.integer(singles ? 1 : 0), .text(host), .integer(Int64(stuck.count + 1))]
        )
        for job in files.compactMap(DownloadRecords.fileJob) where !stuck.contains(job.target) { return job }
        return nil
    }

    /// 这件是慢慢下的（补下载）：下好以后画面向量也慢慢算（语义搜索不急的那一遍，搜索第 07 张）
    func isSlow(_ job: DownloadRecords.Job) throws -> Bool {
        guard case .file(let item, let url) = job.target else { return false }
        return try database.rows("SELECT 1 FROM files WHERE item_id = ? AND url = ? AND kind = ? AND state = 'slow' LIMIT 1",
                                 [.integer(item), .text(url), .text(job.kind.rawValue)]).first != nil
    }

    /// 挑中的那几样里存好的（每个文件名一件：图片/ 里的文件是按名字存的）；singles 写了就只要单独下载的、或者只要不是单独下载的
    func downloaded(_ choice: SettingsAPI.MediaChoice, singles: Bool? = nil) throws -> [DownloadRecords.StoredFile] {
        let (filter, values) = Self.chosen(choice, singles: singles)
        return try database.rows("SELECT item_id, name, url, kind FROM files WHERE state = 'done' AND \(filter) ORDER BY item_id, name", values)
            .compactMap { row in
                guard let item = row[0].integer, let name = row[1].text, let url = row[2].text,
                      let kind = row[3].text.flatMap(Contents.File.Kind.init) else { return nil }
                return DownloadRecords.StoredFile(item: item, name: name, url: url, kind: kind)
            }
    }

    /// 挑中的那几样里单独下载的、存好的图片和视频有几个（不算视频封面，一张图在对话里出现两次只算一个）
    func singles(_ choice: SettingsAPI.MediaChoice) throws -> Int {
        let (filter, values) = Self.chosen(choice, singles: true)
        let rows = try database.rows("SELECT COUNT(*) FROM (SELECT 1 FROM files WHERE state = 'done' AND poster = 0 AND \(filter) GROUP BY item_id, url, kind)", values)
        return Int(rows[0][0].integer ?? 0)
    }

    /// 删掉已下载的：挑中的那几样里存好的改回只记地址（文件由资料库删），视频另挑了、还没下好的那档也不下了；单独下载的要 singles 才动。回改了哪几条收藏
    func unload(_ choice: SettingsAPI.MediaChoice, singles: Bool, at time: Date) throws -> [Int64] {
        let (filter, values) = Self.chosen(choice, singles: singles ? nil : false)
        let items = try database.rows("SELECT DISTINCT item_id FROM files WHERE (state = 'done' OR pick IS NOT NULL) AND \(filter)", values).compactMap { $0[0].integer }
        try database.execute("UPDATE files SET pick = NULL, pick_error = NULL WHERE pick IS NOT NULL AND \(filter)", values)
        try database.execute(
            """
            UPDATE files SET state = 'remote', error = NULL, quality = NULL, thumbnail = 0, thumbnail_version = NULL, single = 0, updated_at = ?
            WHERE state = 'done' AND \(filter)
            """,
            [.text(CoreDatabase.timestamp(time))] + values
        )
        return items
    }

    /// 最近存好的几张图片（估平均一张多大用）
    func recentImages(limit: Int) throws -> [(item: Int64, name: String)] {
        try database.rows("SELECT item_id, name FROM files WHERE state = 'done' AND kind = 'image' ORDER BY updated_at DESC LIMIT ?", [.integer(Int64(limit))])
            .compactMap { row in row[0].integer.flatMap { item in row[1].text.map { (item, $0) } } }
    }

    /// 挑中的那几样里还要得到的：Instagram 的地址过期了的去掉（去要也是没下成，要重新抓取才有新地址），免得问「下载以前的 30 张」、点了一张都没有
    private static func reachable(_ choice: SettingsAPI.MediaChoice, at time: Date) -> (String, [SQLite.Value]) {
        let (filter, values) = chosen(choice)
        guard (choice.images + choice.videos).contains(Source.ins.id) else { return (filter, values) }
        let lapsed = InsMedia.lapsed(at: time)
        return ("\(filter) AND NOT \(lapsed.sql)", values + lapsed.values)
    }

    /// files 表里「挑中的那几样」的条件：这几个来源的图片（动图、视频封面跟着图片）、这几个来源的视频；singles 写了就只要单独下载的、或者只要不是的
    static func chosen(_ choice: SettingsAPI.MediaChoice, singles: Bool? = nil) -> (String, [SQLite.Value]) {
        func part(_ sources: [String], _ compare: String) -> (String, [SQLite.Value])? {
            guard !sources.isEmpty else { return nil }
            let (from, values) = Self.from(sources)
            return ("(kind \(compare) '\(Contents.File.Kind.video.rawValue)' AND item_id IN (SELECT id FROM items WHERE \(from)))", values)
        }
        let parts = [part(choice.images, "!="), part(choice.videos, "=")].compactMap { $0 }
        guard !parts.isEmpty else { return ("0", []) }
        let only = singles.map { " AND single = \($0 ? 1 : 0)" } ?? ""
        return ("((\(parts.map(\.0).joined(separator: " OR ")))\(only) AND NOT \(ProjectCover.isOwnRow))", parts.flatMap(\.1))
    }
}
