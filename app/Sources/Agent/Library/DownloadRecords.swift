import Foundation
import Shared

// 核心库里记着的下载：每条收藏 图片/ 里的文件（files 表）和每人的头像（avatars 表）。
// 收下、重新抓取时照 内容.md 列出的图片对一遍（record，在收下的那次写里一起做）；
// 后台的下载工人从这里领活（pending）、交差（finish、fail）。
// 媒体下载第 01 张：这条收藏的来源不下载时，新的文件记成 remote（只记原地址，不领活）；原网站回「没有了」的记成 gone，不再试。
// 媒体下载第 02 张：补下载时只记地址的改成 slow（排着慢慢下），由慢慢下的队伍（Images/SlowDownloads）一个网站一个地领（BackfillRecords）。
// 媒体下载第 03 张：用户在详情里给视频另挑一档记在 pick，另领一件活（同一个文件、地址是挑的那档）；下好以前这一行的状态、存着的那份都不动，
// 下好了换成它，没下成只记原因（pick_error）。自动下的那件只认这一行现在要下的那档（COALESCE(variant, url)），两件活各记各的。
// 每个文件下一步是什么状态只在 next 里定：写 内容.md 前先照它算（planned），记的时候也照它记（sync），两边对旧记录也用同一个 match，不会对不上。
final class DownloadRecords {
    /// 一件下载的活。同一张图在对话里出现两次（两个文件名）也只下一次
    struct Job: Sendable, Hashable {
        enum Target: Sendable, Hashable {
            /// 认地址不认文件名：下载途中重新抓取改了编号，存的时候照样存到对的名字
            case file(item: Int64, url: String)
            case avatar(source: String, authorId: String)
        }

        let target: Target
        let url: String
        let kind: Contents.File.Kind
        /// 有一个名字在列表里显示，要缩略图
        let listed: Bool
    }

    /// 重新抓取后编号往后挪了：已经存好的哪些改名、哪些不要了（在 图片/ 或 视频/ 里，看 kinds）
    struct Plan: Equatable {
        struct Rename: Equatable {
            let from: String
            let to: String
        }

        var renames: [Rename] = []
        var removed: [String] = []
        /// 上面每个名字是哪种文件（改名不会换种类）：照它找在哪个文件夹
        var kinds: [String: Contents.File.Kind] = [:]
    }

    /// 图片/ 里的一个文件
    struct StoredFile: Sendable, Hashable {
        let item: Int64
        let name: String
        let url: String
        let kind: Contents.File.Kind
    }

    /// 一条收藏里的一个文件现在怎样（详情用）
    struct ItemFile {
        let name: String
        let kind: Contents.File.Kind
        let state: State
        let error: String?
        let updatedAt: String?
        /// 现在存着（没下的是要下、在线放）的那一档的下载地址：视频另挑过的是那档，别的就是下载地址
        let download: String
        /// 视频：用户刚挑、还没下好的那一档的下载地址，和它没下成的原因
        let pick: String?
        let pickError: String?
    }

    /// pending 待下载（马上下）、done 存好了、failed 没下成（会再试）、remote 不下载只记原地址、gone 原网站已经拿不到了、
    /// slow 补下载排着慢慢下（媒体下载第 02 张）
    enum State: String {
        case pending, done, failed, remote, gone, slow

        /// 内容.md 写原地址的这几种，别的写 图片/ 里的本地路径（在下的、没下成的下好了就在那里）；排着慢慢下的下好以后再改写成本地路径
        static let linkedRemotely: [State] = [.remote, .gone, .slow]
        var linkedLocally: Bool { !Self.linkedRemotely.contains(self) }
        /// untilStored（Source.remoteUntilStored，公众号）：只有存好了的写本地路径，在下的、没下成的也写原地址
        func linkedLocally(untilStored: Bool) -> Bool { untilStored ? self == .done : linkedLocally }
    }

    /// 记一条收藏的媒体时照什么办（媒体下载第 01 张）
    struct Rule: Equatable {
        /// 新列到的内容媒体，哪几种下（别的只记地址）：这条收藏的来源在设置「下载媒体」里图片、视频各勾着没有
        var download: Set<Contents.File.Kind>
        /// 头像排不排队：平时都排，导入时先不下（只记地址）
        var avatars = true
        /// 合并收藏时别的那条里已经存好、马上拷过来的（原地址）：不管下不下都先排上，拷过来就是存好的（Library+Merging）
        var copies: Set<String> = []
        /// 这几种新列到的只记地址、不排队（媒体下载第 03 张：以前存的收藏补记视频，等用户自己点补；别的照上面的规矩）
        var recordOnly: Set<Contents.File.Kind> = []
        /// 合并收藏时别的那条里单独下载的（原地址）：合过来照样是单独下载的，不管下不下都下
        var singles: Set<String> = []
    }

    /// 这次又列到一个文件时它该是什么状态：存好的、拿不到的不变；只记地址的、排着慢慢下的也不变，只记地址的等用户点「立刻下载」补（媒体下载第 02 张），
    /// 重新抓取、删评论、翻译都不让它马上去下（规格故事 34）；别的（新的、在下的、没下成的）看规矩下不下
    /// 单独下载的（下载与导出第 02 张）不看开关，关着也照下
    /// always：原地址会失效的（Contents.File.always），不管勾没勾都下
    static func next(after previous: State?, single: Bool = false, always: Bool = false, url: String, kind: Contents.File.Kind, rule: Rule) -> State {
        if previous != .done && rule.copies.contains(url) { return .pending }
        if previous != .done && previous != .gone && rule.singles.contains(url) { return .pending }
        if previous == nil && rule.recordOnly.contains(kind) { return .remote }
        switch previous {
        case .done: return .done
        case .gone: return .gone
        case .remote: return .remote
        case .slow: return .slow
        default: return single || always || rule.download.contains(kind) ? .pending : .remote
        }
    }

    private struct Row {
        var name: String
        var url: String
        var kind: String
        var listed: Bool
        var thumbnail = false
        var state = State.pending.rawValue
        var quality: Int64?
        var thumbnailVersion: String? = nil
        var preview: String? = nil
        /// 视频：用户另挑的那档的下载地址（媒体下载第 03 张），重新抓取时带过去
        var variant: String? = nil
        var estimate: Int64? = nil
        /// 视频：用户刚挑、还没下好的那一档和它没下成的原因，重新抓取时也带过去（关着下载也照下）
        var pick: String? = nil
        var pickError: String? = nil
        /// 用户单独下载的（下载与导出第 02 张），重新抓取时带过去
        var single = false
        /// 视频封面：不算进「几张图片」
        var poster = false
    }

    let database: SQLite

    init(_ database: SQLite) { self.database = database }

    /// 照这次 内容.md 列出的图片和头像更新记录。不自己开事务：在收下、重新抓取记收藏的那次写里调用，两样一起成、一起不成
    func record(item: Int64, source: String, _ contents: Contents, rule: Rule, at time: Date) throws -> Plan {
        let plan = try sync(item: item, files: contents.files, rule: rule, at: time)
        try sync(source: source, avatars: contents.avatars, queue: rule.avatars, at: time)
        return plan
    }

    /// 照 record 的规矩先算一遍：这次列的文件各会是什么状态（写 内容.md 用：不在本地的写原地址）。item 是 nil：新的一条
    func planned(item: Int64?, files: [Contents.File], rule: Rule) throws -> [String: State] {
        var states: [String: State] = [:]
        for (file, previous) in Self.match(files, with: try item.map { try rows(of: $0) } ?? []).pairs {
            states[file.name] = Self.next(after: previous.flatMap { State(rawValue: $0.state) }, single: previous?.single == true, always: file.always,
                                            url: file.url, kind: file.kind, rule: rule)
        }
        return states
    }

    /// 这次列的每个文件对上哪条旧记录（认地址和种类；同一个地址出现两回的，一回对上一条），和没对上、不要了的旧记录
    private static func match(_ files: [Contents.File], with rows: [Row]) -> (pairs: [(Contents.File, Row?)], unused: [Row]) {
        var unused = rows
        let pairs = files.map { file in
            (file, unused.firstIndex { $0.url == file.url && $0.kind == file.kind.rawValue }.map { unused.remove(at: $0) })
        }
        return (pairs, unused)
    }

    /// 同一个地址的图编号变了：存好的改名，不重新下载、不重新压缩；失败过的趁这次再试；
    /// 新出现的排队下载（不下载的只记地址）；不再出现的连文件一起不要
    private func sync(item: Int64, files: [Contents.File], rule: Rule, at time: Date) throws -> Plan {
        let matched = Self.match(files, with: try rows(of: item))
        var plan = Plan()
        var rows: [Row] = []
        for (file, previous) in matched.pairs {
            var row = Row(name: file.name, url: file.url, kind: file.kind.rawValue, listed: file.listed, preview: file.preview,
                          variant: previous?.variant, estimate: previous?.variant == nil && previous?.pick == nil ? file.estimate : previous?.estimate,
                          pick: previous?.pick, pickError: previous?.pickError,
                          single: previous?.single == true || rule.singles.contains(file.url), poster: file.poster)
            if let previous, previous.state == State.done.rawValue {
                row.quality = previous.quality
                row.thumbnail = previous.thumbnail && file.listed
                row.thumbnailVersion = row.thumbnail ? previous.thumbnailVersion : nil
                if previous.name != file.name {
                    plan.renames.append(.init(from: previous.name, to: file.name))
                    plan.kinds[previous.name] = file.kind
                    plan.kinds[file.name] = file.kind
                }
            }
            row.state = Self.next(after: previous.flatMap { State(rawValue: $0.state) }, single: row.single, always: file.always,
                                 url: file.url, kind: file.kind, rule: rule).rawValue
            rows.append(row)
        }
        let removed = matched.unused.filter { $0.state == State.done.rawValue }
        plan.removed = removed.map(\.name)
        for row in removed { plan.kinds[row.name] = Contents.File.Kind(rawValue: row.kind) }
        try database.execute("DELETE FROM files WHERE item_id = ?", [.integer(item)])
        for row in rows {
            try database.execute(
                """
                INSERT INTO files (item_id, name, url, kind, listed, thumbnail, state, quality, updated_at, thumbnail_version, preview, variant, estimate,
                  pick, pick_error, single, poster)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [.integer(item), .text(row.name), .text(row.url), .text(row.kind), .integer(row.listed ? 1 : 0),
                 .integer(row.thumbnail ? 1 : 0), .text(row.state), row.quality.map(SQLite.Value.integer) ?? .null,
                 .text(CoreDatabase.timestamp(time)), row.thumbnailVersion.map(SQLite.Value.text) ?? .null, row.preview.map(SQLite.Value.text) ?? .null,
                 row.variant.map(SQLite.Value.text) ?? .null, row.estimate.map(SQLite.Value.integer) ?? .null,
                 row.pick.map(SQLite.Value.text) ?? .null, row.pickError.map(SQLite.Value.text) ?? .null,
                 .integer(row.single ? 1 : 0), .integer(row.poster ? 1 : 0)]
            )
        }
        return plan
    }

    /// 对话里各人的头像：新的人、换了头像的、上次没下成的，排队下载。
    /// queue 是 false（导入时先不下）：新的人只记地址（remote），已经有的不动。
    /// 作者编号要当文件名用，只收字母、数字、-、_（X 的是一串数字），别的跳过
    private func sync(source: String, avatars: [Contents.Avatar], queue: Bool, at time: Date) throws {
        for avatar in avatars where Self.isSafeFileName(avatar.authorId) {
            // Instagram 同一张头像每次给的地址都不一样
            if source == Source.ins.id, let stored = try database.rows("SELECT url FROM avatars WHERE source = ? AND author_id = ? AND state = 'done'",
                                                                       [.text(source), .text(avatar.authorId)]).first?[0].text,
               InsMedia.isSamePicture(stored, avatar.url) { continue }
            let values: [SQLite.Value] = [.text(source), .text(avatar.authorId), .text(avatar.url), .text(CoreDatabase.timestamp(time))]
            guard queue else {
                try database.execute("INSERT INTO avatars (source, author_id, url, state, updated_at) VALUES (?, ?, ?, 'remote', ?) ON CONFLICT DO NOTHING", values)
                continue
            }
            try database.execute(
                """
                INSERT INTO avatars (source, author_id, url, state, updated_at) VALUES (?, ?, ?, 'pending', ?)
                ON CONFLICT (source, author_id) DO UPDATE SET url = excluded.url, state = 'pending', error = NULL,
                  updated_at = excluded.updated_at, version = NULL
                WHERE avatars.url != excluded.url OR avatars.state IN ('failed', 'remote', 'slow')
                """,
                values
            )
        }
    }

    static func isSafeFileName(_ name: String) -> Bool {
        !name.isEmpty && name.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_") }
    }

    /// 待下载的，最多 limit 件：头像先下（小，一排评论都等着它），再按新存的收藏先下。
    /// skipping 是这一轮存不进去、连失败都记不上的，别再领
    func pending(limit: Int, skipping stuck: Set<Job.Target>, videos: Bool? = nil) throws -> [Job] {
        var avatarFilter = videos == true ? " AND 0" : "", avatarValues: [SQLite.Value] = []
        var fileFilter = videos.map { " AND kind \($0 ? "=" : "!=") 'video'" } ?? "", fileValues: [SQLite.Value] = []
        for target in stuck {
            switch target {
            case .file(let item, let url):
                fileFilter += " AND NOT (item_id = ? AND url = ?)"
                fileValues += [.integer(item), .text(url)]
            case .avatar(let source, let author):
                avatarFilter += " AND NOT (source = ? AND author_id = ?)"
                avatarValues += [.text(source), .text(author)]
            }
        }
        let avatars = try database.rows(
            "SELECT source, author_id, url FROM avatars WHERE state = 'pending'\(avatarFilter) LIMIT ?",
            avatarValues + [.integer(Int64(limit))]
        ).compactMap { row -> Job? in
            guard let source = row[0].text, let author = row[1].text, let url = row[2].text else { return nil }
            return Job(target: .avatar(source: source, authorId: author), url: url, kind: .image, listed: false)
        }
        // 用户另挑的那一档（视频）也是马上下；和自动下的是同一档时 UNION 并成一件
        let files = try database.rows(
            """
            SELECT item_id, url, kind, listed, download FROM (
              SELECT item_id, url, kind, MAX(listed) AS listed, \(Self.download) AS download, MIN(rowid) AS first FROM files
              WHERE state = 'pending'\(Self.coverLast)\(fileFilter) GROUP BY item_id, url, kind
              UNION SELECT item_id, url, kind, 0, MAX(pick), MIN(rowid) FROM files
              WHERE pick IS NOT NULL AND pick_error IS NULL\(fileFilter) GROUP BY item_id, url, kind
            ) ORDER BY item_id DESC, first LIMIT ?
            """,
            fileValues + fileValues + [.integer(Int64(limit - avatars.count))]
        ).compactMap(Self.fileJob)
        return avatars + files
    }

    /// 领活时下哪个地址：用户另挑了一档的下那档，没挑的下 url（媒体下载第 03 张）。和 item_id、url、kind 一起 GROUP BY 着用
    static let download = "COALESCE(MAX(variant), url)"

    /// SELECT item_id, url, kind, MAX(listed), \(download)（或 pick）的一行
    static func fileJob(_ row: [SQLite.Value]) -> Job? {
        guard let item = row[0].integer, let url = row[1].text, let kind = row[2].text.flatMap(Contents.File.Kind.init) else { return nil }
        return Job(target: .file(item: item, url: url), url: row[4].text ?? url, kind: kind, listed: row[3].integer == 1)
    }

    /// 这张图现在还等着的名字（一张图在对话里出现两次就有两个），和那个名字要不要缩略图；下载途中被重新抓取去掉了、
    /// 这一档不是还要的那档了（下着自动那档时用户另挑的先下好了，或者用户挑回了存着的那档）是空的
    func waiting(_ job: Job) throws -> [(name: String, listed: Bool)] {
        guard case .file(let item, let url) = job.target else { return [] }
        return try database.rows(
            """
            SELECT name, listed FROM files WHERE item_id = ? AND url = ? AND kind = ?
              AND ((state IN \(Self.queued) AND COALESCE(variant, url) = ?) OR pick = ?) ORDER BY rowid
            """,
            [.integer(item), .text(url), .text(job.kind.rawValue), .text(job.url), .text(job.url)]
        ).compactMap { row in row[0].text.map { ($0, row[1].integer == 1) } }
    }

    /// 这个头像还等着下吗（下载途中换了头像，旧的就不存了）
    func isWaiting(avatar job: Job) throws -> Bool {
        guard case .avatar(let source, let author) = job.target else { return false }
        return try !database.rows("SELECT 1 FROM avatars WHERE source = ? AND author_id = ? AND url = ? AND state IN \(Self.queued)",
                                  [.text(source), .text(author), .text(job.url)]).isEmpty
    }

    /// 存好了。只记还等着的那几个名字：别的名字早存好了，它们的质量不跟着改。thumbnail：列表要的缩略图也写好了
    func finish(_ job: Job, quality: Int?, thumbnail: Bool, at time: Date) throws {
        try mark(job, state: .done, error: nil, quality: quality, thumbnail: thumbnail, at: time)
    }

    func fail(_ job: Job, reason: String, at time: Date) throws {
        try mark(job, state: .failed, error: reason, quality: nil, thumbnail: false, at: time)
    }

    /// 原网站说没有了（404、410）：记成 gone，重开后台、点「重试」都不再去要（头像也是：换了头像地址变了才再下）。
    /// 单独下载的记号去掉：不然合并收藏时带过去，又去要一回
    func gone(_ job: Job, reason: String, at time: Date) throws {
        try mark(job, state: .gone, error: reason, quality: nil, thumbnail: false, at: time)
        guard case .file(let item, let url) = job.target else { return }
        try database.execute("UPDATE files SET single = 0 WHERE item_id = ? AND url = ? AND state = 'gone'", [.integer(item), .text(url)])
    }

    /// 视频另下一档（媒体下载第 03 张）：记上挑的那档（download 是它的下载地址）、估的大小，排进马上下（不看「下载媒体」开关），记成单独下载的。
    /// 下好以前这一行的状态、存着的那份都不动；挑的就是存着的那档：不下，还在下的别的那档也不要了
    func choose(item: Int64, url: String, download: String, estimate: Int64?) throws {
        try database.execute(
            """
            UPDATE files SET pick = CASE WHEN state = 'done' AND COALESCE(variant, url) = ? THEN NULL ELSE ? END, pick_error = NULL, estimate = ?, single = 1
            WHERE item_id = ? AND url = ? AND kind = ?
            """,
            [.text(download), .text(download), estimate.map(SQLite.Value.integer) ?? .null, .integer(item), .text(url), .text(Contents.File.Kind.video.rawValue)]
        )
    }

    /// 这件不下了、只记原地址（合并时要拷过来的那张没拷成，又关着下载）
    func leaveRemote(_ job: Job, at time: Date) throws {
        try mark(job, state: .remote, error: nil, quality: nil, thumbnail: false, at: time)
    }

    /// 这个来源里还没有视频记录的收藏（以前存的收藏补记视频用，媒体下载第 03 张；本来就没有视频的也在里面，读了原始数据才知道）
    func itemsWithoutVideos(source: String) throws -> [Int64] {
        try database.rows("SELECT id FROM items WHERE source = ? AND NOT EXISTS (SELECT 1 FROM files WHERE item_id = items.id AND kind = ?) ORDER BY id",
                          [.text(source), .text(Contents.File.Kind.video.rawValue)]).compactMap { $0[0].integer }
    }

    /// 这条收藏的文件（详情用）
    func files(of item: Int64) throws -> [ItemFile] {
        try database.rows("SELECT name, kind, state, error, updated_at, COALESCE(variant, url), pick, pick_error FROM files WHERE item_id = ?", [.integer(item)])
            .compactMap { row in
                guard let name = row[0].text, let kind = row[1].text.flatMap(Contents.File.Kind.init), let state = row[2].text.flatMap(State.init),
                      let download = row[5].text else { return nil }
                return ItemFile(name: name, kind: kind, state: state, error: row[3].text, updatedAt: row[4].text, download: download,
                                pick: row[6].text, pickError: row[7].text)
            }
    }

    /// 核心库现在记着的、这条收藏里不在本地的（只记地址、拿不到了）：文件名 → 原地址（内容.md 照它写原地址）。
    /// untilStored（公众号）：在下的、没下成的也算
    func remoteFiles(item: Int64, untilStored: Bool = false) throws -> [String: String] {
        var names: [String: String] = [:]
        let states = State.linkedRemotely.map { "'\($0.rawValue)'" }.joined(separator: ", ")
        let which = untilStored ? "state != 'done'" : "state IN (\(states))"
        for row in try database.rows("SELECT name, COALESCE(variant, url) FROM files WHERE item_id = ? AND \(which)", [.integer(item)]) {
            if let name = row[0].text, let url = row[1].text { names[name] = url }
        }
        return names
    }

    /// 这条收藏还有没有排着马上下的图（公众号的图都不在下了，才把内容.md、原版改回本地路径）。视频不算：内容.md、原版里不写视频的路径，
    /// 几百 MB 的视频还在下时不该拖着图一直从微信显示（第 23 张）
    func downloading(item: Int64) throws -> Bool {
        try !database.rows("SELECT 1 FROM files WHERE item_id = ? AND state = 'pending' AND kind != ? LIMIT 1",
                           [.integer(item), .text(Contents.File.Kind.video.rawValue)]).isEmpty
    }

    /// 这几样不下载了：还在排队（马上下的、慢慢下的）、没下成的改成只记地址（不再下），单独下载的照下。回改了哪几条收藏（要重写它们的 内容.md）
    func stopQueued(_ choice: SettingsAPI.MediaChoice, at time: Date) throws -> [Int64] {
        guard !choice.isEmpty else { return [] }
        let (chosen, values) = BackfillRecords.chosen(choice)
        let filter = "state IN ('pending', 'failed', 'slow') AND single = 0 AND \(chosen)"
        let items = try database.rows("SELECT DISTINCT item_id FROM files WHERE \(filter)", values).compactMap { $0[0].integer }
        try database.execute("UPDATE files SET state = 'remote', error = NULL, updated_at = ? WHERE \(filter)", [.text(CoreDatabase.timestamp(time))] + values)
        return items
    }

    /// 资料库里下过收藏里的媒体没有（升级时定「下载媒体」照旧开着还是默认关）
    func hasDownloaded() throws -> Bool {
        try !database.rows("SELECT 1 FROM files WHERE state IN ('done', 'pending', 'failed') LIMIT 1").isEmpty
    }

    /// 失败的都重新排队
    func retryFailed(at time: Date) throws {
        try database.transaction {
            for table in ["files", "avatars"] {
                try database.execute("UPDATE \(table) SET state = 'pending', updated_at = ? WHERE state = 'failed'",
                                     [.text(CoreDatabase.timestamp(time))])
            }
        }
    }

    /// 没下成的一共几张、各是什么原因各几张（张数多的在前，一样多的按原因排）；图片、动图、头像都算
    func failures() throws -> (failed: Int, reasons: [(reason: String, count: Int)]) {
        let rows = try database.rows(
            """
            SELECT reason, COUNT(*) AS n FROM (
              SELECT COALESCE(error, '未注明原因') AS reason FROM files WHERE state = 'failed'
              UNION ALL SELECT COALESCE(error, '未注明原因') FROM avatars WHERE state = 'failed'
            ) GROUP BY reason ORDER BY n DESC, reason
            """
        )
        let reasons = rows.compactMap { row -> (reason: String, count: Int)? in
            guard let reason = row[0].text, let count = row[1].integer else { return nil }
            return (reason, Int(count))
        }
        return (reasons.reduce(0) { $0 + $1.count }, reasons)
    }

    /// 还在排队等下的（一张图在对话里出现两次也只算一张）
    func waitingCount() throws -> Int {
        let files = try database.rows(
            """
            SELECT COUNT(*) FROM (SELECT item_id, url, kind, \(Self.download) FROM files WHERE state = 'pending' GROUP BY item_id, url, kind
              UNION SELECT item_id, url, kind, MAX(pick) FROM files WHERE pick IS NOT NULL AND pick_error IS NULL GROUP BY item_id, url, kind)
            """
        )
        let avatars = try database.rows("SELECT COUNT(*) FROM avatars WHERE state = 'pending'")
        return Int((files.first?[0].integer ?? 0) + (avatars.first?[0].integer ?? 0))
    }

    /// 改名没改成：这几个名字下的文件不知道是哪张了，重新下载
    func requeue(item: Int64, names: [String], at time: Date) throws {
        for name in names {
            try database.execute("UPDATE files SET state = 'pending', thumbnail = 0, thumbnail_version = NULL, quality = NULL, updated_at = ? WHERE item_id = ? AND name = ?",
                                 [.text(CoreDatabase.timestamp(time)), .integer(item), .text(name)])
        }
    }

    /// 合并收藏时复用已下好的原文件；URL 和类型相同即可，不再下载、也不再压一次。
    func completed(of item: Int64) throws -> [(file: StoredFile, quality: Int?)] {
        try database.rows("SELECT item_id, name, url, kind, quality FROM files WHERE item_id = ? AND state = 'done'", [.integer(item)])
            .compactMap { row in Self.storedFile(row).map { ($0, row[4].integer.map(Int.init)) } }
    }

    /// 等着下的两种：马上下的、慢慢下的（存好、失败、拿不到都照这两种认是不是还等着）
    static let queued = "('pending', 'slow')"

    private func mark(_ job: Job, state: State, error: String?, quality: Int?, thumbnail: Bool, at time: Date) throws {
        let common: [SQLite.Value] = [.text(state.rawValue), error.map(SQLite.Value.text) ?? .null, .text(CoreDatabase.timestamp(time))]
        switch job.target {
        case .file(let item, let url):
            let file: [SQLite.Value] = [.integer(item), .text(url), .text(job.kind.rawValue), .text(job.url)]
            try database.execute(
                """
                UPDATE files SET state = ?, error = ?, updated_at = ?, quality = ?, thumbnail = listed AND ?,
                  thumbnail_version = CASE WHEN listed AND ? THEN ? ELSE NULL END
                WHERE item_id = ? AND url = ? AND kind = ? AND state IN \(Self.queued) AND COALESCE(variant, url) = ?
                """,
                common + [quality.map { .integer(Int64($0)) } ?? .null, .integer(thumbnail ? 1 : 0), .integer(thumbnail ? 1 : 0), .text(UUID().uuidString)] + file
            )
            // 用户另挑的那一档：下好了换成它（存着的那份已经照同一个文件名换掉）；没下成、原网站没有了只记原因，存着的那份、内容.md 都照旧
            switch state {
            case .done:
                try database.execute(
                    """
                    UPDATE files SET state = 'done', error = NULL, updated_at = ?, variant = NULLIF(pick, url), pick = NULL, pick_error = NULL
                    WHERE item_id = ? AND url = ? AND kind = ? AND pick = ?
                    """,
                    [common[2]] + file
                )
            case .failed, .gone:
                try database.execute("UPDATE files SET pick_error = ? WHERE item_id = ? AND url = ? AND kind = ? AND pick = ?",
                                     [.text(error ?? "未注明原因")] + file)
            default: break
            }
        case .avatar(let source, let author):
            try database.execute(
                "UPDATE avatars SET state = ?, error = ?, updated_at = ?, version = ? WHERE source = ? AND author_id = ? AND url = ? AND state IN \(Self.queued)",
                common + [state == .done ? .text(UUID().uuidString) : .null, .text(source), .text(author), .text(job.url)]
            )
        }
    }

    private func rows(of item: Int64) throws -> [Row] {
        try database.rows("SELECT name, url, kind, listed, thumbnail, state, quality, thumbnail_version, variant, estimate, pick, pick_error, single, poster FROM files WHERE item_id = ?",
                          [.integer(item)])
            .compactMap { row in
                guard let name = row[0].text, let url = row[1].text, let kind = row[2].text, let state = row[5].text else { return nil }
                return Row(name: name, url: url, kind: kind, listed: row[3].integer == 1, thumbnail: row[4].integer == 1,
                           state: state, quality: row[6].integer, thumbnailVersion: row[7].text, variant: row[8].text, estimate: row[9].integer,
                           pick: row[10].text, pickError: row[11].text, single: row[12].integer == 1, poster: row[13].integer == 1)
            }
    }

    static func storedFile(_ row: [SQLite.Value]) -> StoredFile? {
        guard let item = row[0].integer, let name = row[1].text, let url = row[2].text,
              let kind = row[3].text.flatMap(Contents.File.Kind.init) else { return nil }
        return StoredFile(item: item, name: name, url: url, kind: kind)
    }
}
