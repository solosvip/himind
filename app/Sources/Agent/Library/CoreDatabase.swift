import Foundation
import Shared

// 核心库：资料库/数据库/核心库.sqlite，每条收藏一行（规格「资料库」）。原始数据不在这里，在各条的文件夹里，所以它不大。
// 结构只加不删：已经发出去的步骤不改、不删，要改结构就在 migrations 末尾加一步；用户的库打开时自动补上没走过的步骤。
// 改了已经发出去的步骤，CoreDatabaseTests 会拦下（它记着每一步的指纹）。一步步的结构在 CoreDatabase+Migrations.swift，分几段放（它的开头写着新步骤加在哪）。
final class CoreDatabase {
    static let fileName = "核心库.sqlite"

    struct Item: Equatable {
        var id: Int64
        var sourceId: String
        var folder: String
        var savedAt: Date
        var needsCompletion: Bool
        /// 在废纸篓里（第 15 张工单）：再点保存时放回来
        var trashed = false
    }

    private let database: SQLite
    /// 图片和头像下载到哪一步了
    let downloads: DownloadRecords
    /// 补下载、删掉已下载的（媒体下载第 02 张）
    let backfill: BackfillRecords
    let singles: SingleDownloads
    /// 转文字的队伍（视频转文字第 01 张）
    let transcriptions: TranscribeRecords
    /// 知识库「拆」的队伍
    let extracts: ExtractRecords
    /// 窗口的列表按段取
    let pages: ItemPages
    let previews: ItemPreviews
    /// 阅读状态和标星
    let marks: ItemMarks
    /// 分类
    let categories: ItemCategories
    /// 收藏原因
    var reasons: ReasonRecords { ReasonRecords(database: database) }
    /// 把收藏挪到另一个来源（小绿书从公众号里分出来，公众号这条线第 19 张）
    var moves: ItemMoves { ItemMoves(database) }
    /// 电脑上拖进来的文件（第 01 张）
    var localFiles: LocalFileRecords { LocalFileRecords(database) }
    /// 作者
    let authors: ItemAuthors
    /// 各种媒体下好了几个（设置「统计」，统计页第 02 张）
    let media: MediaTallies
    /// AI 处理在核心库里能数的几样（设置「统计」，统计页第 03 张）
    let processing: ProcessingTallies
    /// 删除名单（删掉的评论）
    let deletedComments: DeletedComments
    /// 废纸篓
    let trash: ItemTrash
    /// 关键词搜索
    let search: ItemSearch
    /// 备份目的地
    let backups: BackupRecords
    /// 备份和本机哪里不一样（备份整理第 03 张）
    let differences: BackupDifferences
    /// 彻底删除的收藏另存的那份（备份整理第 03、07 张）
    let purged: PurgedRecords
    /// 旧 Mac 多存的收藏并入这台（备份整理第 11 张）
    var merges: MergeRecords { MergeRecords(database) }
    let tidy: TidyRecords
    /// 从备份删除（备份整理第 06 张）
    let erase: EraseRecords
    /// 从备份还原时下文件的顺序（第 30 张）
    let restoreQueue: RestoreQueue
    /// 随机抽几条收藏（恢复演练，第 44 张）
    let sampler: ItemSampler
    /// 收件箱的名单：还没存的公众号文章、拿不全的推文（公众号这条线第 09、17 张）
    let waiting: WaitingRecords
    let keptLinks: KeptLinkRecords
    /// 点过星的 GitHub 项目（GitHub这条线第 07 张）
    var stars: StarRecords { StarRecords(database) }
    /// 还没有说明书的 GitHub 项目（GitHub这条线第 06 张）
    var readmes: ReadmeRecords { ReadmeRecords(database: database) }
    /// 等着 AI 写介绍的 GitHub 项目
    var intros: IntroRecords { IntroRecords(database: database) }
    var reworks: ReworkRecords { ReworkRecords(database: database) }
    /// 从收藏里圈出来的提示词，和等着整理的收藏（提示词第 01 张）
    var prompts: PromptRecords { PromptRecords(database: database) }
    var promptJobs: PromptJobs { PromptJobs(database: database) }
    var pictureJobs: PictureJobs { PictureJobs(database: database) }
    /// 等着后台自己翻的收藏和提示词（待定第 274 张）
    var translateJobs: TranslateJobs { TranslateJobs(database: database) }
    /// 和助手说过的话（docs/adr/0029）
    var assistant: AssistantRecords { AssistantRecords(database: database) }
    /// 点「存到知识库」摆过的几屏、整理过的几回（docs/adr/0033）
    var keeps: KeepRecords { KeepRecords(database: database) }
    var reports: ReportRecords { ReportRecords(database: database) }
    /// 助手改过的
    var edits: EditRecords { EditRecords(database: database) }
    /// 助手替他点的几样
    var deeds: DeedRecords { DeedRecords(database: database) }
    /// 助手上网见过的网页
    var webPages: WebPageRecords { WebPageRecords(database: database) }
    /// 用途标签表和待确认的建议
    var tags: TagRecords { TagRecords(database: database) }
    var projectHome: ProjectHomeRecords { ProjectHomeRecords(database: database) }
    /// 正在重做的封面
    var redraws: CoverRecords { CoverRecords(database: database) }
    /// 知识库（Knowledge/KnowledgeStore）：和这里用同一个库。拆解方向是资料库里的文件，要资料库的位置，开库以后由资料库挂上来；
    /// 两条收藏并成一条时它跟着挪（refresh）
    private(set) var knowledge: KnowledgeStore?

    func attachKnowledge(root: URL) -> KnowledgeStore {
        let store = KnowledgeStore(database, root: root)
        knowledge = store
        return store
    }

    init(path: String) throws {
        database = try SQLite(path: path)
        try database.execute("PRAGMA journal_mode = WAL")
        try database.execute("PRAGMA foreign_keys = ON")
        downloads = DownloadRecords(database)
        backfill = BackfillRecords(database)
        singles = SingleDownloads(database)
        transcriptions = TranscribeRecords(database)
        extracts = ExtractRecords(database)
        previews = ItemPreviews(database)
        categories = ItemCategories(database)
        authors = ItemAuthors(database)
        media = MediaTallies(database)
        processing = ProcessingTallies(database)
        search = ItemSearch(database)
        pages = ItemPages(database, previews: previews, categories: categories, search: search, slots: ItemSlots(database))
        marks = ItemMarks(database)
        deletedComments = DeletedComments(database)
        trash = ItemTrash(database)
        backups = BackupRecords(database)
        differences = BackupDifferences(database)
        purged = PurgedRecords(database)
        tidy = TidyRecords(database)
        erase = EraseRecords(database)
        restoreQueue = RestoreQueue(database)
        sampler = ItemSampler(database)
        waiting = WaitingRecords(database)
        keptLinks = KeptLinkRecords(database)
        try migrate()
        try KnowledgeStore.retable(database)
        try previews.backfillVersions()
        try KnowledgeStore.dropStrayMarks(database)
        if try setting(Self.speakersKey) == nil {
            try KnowledgeStore.nameSpeakers(database)
            try setSetting(Self.speakersKey, "1")
        }
    }

    /// 核心库 settings 里记「知识库里写错是谁说的那几句改过了」的那一格
    static let speakersKey = "knowledge_speakers"

    /// 一项设置；没设过是 nil
    func setting(_ key: String) throws -> String? {
        try database.rows("SELECT value FROM settings WHERE key = ?", [.text(key)]).first?[0].text
    }

    func setSetting(_ key: String, _ value: String) throws {
        try database.execute("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
                             [.text(key), .text(value)])
    }

    /// 这条收藏的文件夹（相对资料库）；已经没有这条了是 nil
    func folder(of item: Int64) throws -> String? {
        try database.rows("SELECT folder FROM items WHERE id = ?", [.integer(item)]).first?[0].text
    }

    /// 这几条收藏的文件夹（相对资料库）；已经没有了的不在里面
    func folders(of items: [Int64]) throws -> [Int64: String] {
        guard !items.isEmpty else { return [:] }
        let marks = Array(repeating: "?", count: items.count).joined(separator: ", ")
        var found: [Int64: String] = [:]
        for row in try database.rows("SELECT id, folder FROM items WHERE id IN (\(marks))", items.map { .integer($0) }) {
            if let id = row[0].integer, let folder = row[1].text { found[id] = folder }
        }
        return found
    }

    func item(source: String, sourceId: String) throws -> Item? {
        guard let row = try database.rows("SELECT id, folder, saved_at, needs_completion, trashed_at IS NOT NULL FROM items WHERE source = ? AND source_id = ?",
                                          [.text(source), .text(sourceId)]).first else { return nil }
        // 读不出来就报错：空的文件夹路径会让原始数据写进资料库最外层
        guard let id = row[0].integer, let folder = row[1].text, !folder.isEmpty,
              let saved = row[2].text.flatMap(Self.date(from:)) else {
            throw SQLite.Failure(description: "核心库里 \(source) \(sourceId) 这一行坏了")
        }
        return Item(id: id, sourceId: sourceId, folder: folder, savedAt: saved, needsCompletion: row[3].integer == 1, trashed: row[4].integer == 1)
    }

    /// 语义搜索要算的（本地处理队列补队伍，搜索第 06 张）：编号 after 之后有内容（不是只存了链接）、不在废纸篓里的 limit 条，编号和保存时间
    func semanticCandidates(after: Int64, limit: Int, open: Bool = false) throws -> [(id: Int64, saved: String)] {
        let secret = open ? "AND withheld = 0" : ""
        return try database.rows("SELECT id, saved_at FROM items WHERE id > ? AND needs_completion = 0 AND trashed_at IS NULL \(secret) ORDER BY id LIMIT ?",
                          [.integer(after), .integer(Int64(limit))]).compactMap { row in
            guard let id = row[0].integer, let saved = row[1].text else { return nil }
            return (id, saved)
        }
    }

    /// 编号比 after 大、到 last 为止的全部收藏（只存了链接的、废纸篓里的都在内）
    func existingItems(after: Int64, through last: Int64) throws -> Set<Int64> {
        Set(try database.rows("SELECT id FROM items WHERE id > ? AND id <= ?", [.integer(after), .integer(last)]).compactMap { $0[0].integer })
    }

    /// 语义搜索要算的一共几条
    func semanticCandidateCount(open: Bool = false) throws -> Int {
        let secret = open ? "AND withheld = 0" : ""
        return Int(try database.rows("SELECT COUNT(*) FROM items WHERE needs_completion = 0 AND trashed_at IS NULL \(secret)")[0][0].integer ?? 0)
    }

    /// 打开详情要的这条收藏的几样（Library+Detail）；没有这一条是 nil
    func detailItem(_ id: Int64) throws -> (source: String, url: String, folder: String, savedAt: Date, needsCompletion: Bool)? {
        guard let row = try database.rows("SELECT source, url, folder, saved_at, needs_completion FROM items WHERE id = ?", [.integer(id)]).first,
              let source = row[0].text, let url = row[1].text, let folder = row[2].text, !folder.isEmpty,
              let saved = row[3].text.flatMap(Self.date(from:)) else { return nil }
        return (source, url, folder, saved, row[4].integer == 1)
    }

    /// 这几个人里头像下好了的：作者编号 → 头像版本
    func avatarVersions(source: String, authors: [String]) throws -> [String: String?] {
        guard !authors.isEmpty else { return [:] }
        var versions: [String: String?] = [:]
        for chunk in stride(from: 0, to: authors.count, by: 500).map({ Array(authors[$0..<min($0 + 500, authors.count)]) }) {
            let marks = Array(repeating: "?", count: chunk.count).joined(separator: ",")
            for row in try database.rows("SELECT author_id, version FROM avatars WHERE source = ? AND state = 'done' AND author_id IN (\(marks))",
                                         [.text(source)] + chunk.map { .text($0) }) {
                if let author = row[0].text { versions[author] = row[1].text }
            }
        }
        return versions
    }

    func folderIsTaken(_ folder: String) throws -> Bool {
        // 彻底删除、备份里还有的也算占着：新存的用了同一个文件夹，从备份里删那一条就会删到这一条的
        try !database.rows("SELECT 1 FROM items WHERE folder = ? UNION ALL SELECT 1 FROM backup_differences WHERE folder = ? AND kind = 'purged'",
                           [.text(folder), .text(folder)]).isEmpty
    }

    /// 一次写：里面的几样要么都成、要么都不成
    func together<T>(_ body: () throws -> T) throws -> T { try database.transaction(body) }

    /// 一个来源的全部收藏（废纸篓里的也算），从旧到新
    func items(from source: Source) throws -> [Int64] {
        try database.rows("SELECT id FROM items WHERE source = ? ORDER BY id", [.text(source.id)]).compactMap { $0[0].integer }
    }

    /// 照条件挑的收藏，最近存的在前；条件是写死的字，值走问号
    func ids(where condition: String, _ values: [SQLite.Value]) throws -> [Int64] {
        try database.rows("SELECT id FROM items WHERE \(condition) ORDER BY saved_at DESC, id DESC", values).compactMap { $0[0].integer }
    }

    /// 手机可能先存了几条单独的链接；拿到整段对话以后才知道它们是一条收藏。最早保存的留下。
    func overlappingItems(source: String, members: [String]) throws -> [Item] {
        guard !members.isEmpty else { return [] }
        let marks = Array(repeating: "?", count: members.count).joined(separator: ", ")
        let rows = try database.rows("SELECT source_id FROM items WHERE source = ? AND id IN (SELECT item_id FROM item_members WHERE member_id IN (\(marks))) ORDER BY saved_at, id",
                                     [.text(source)] + members.map { .text($0) })
        return try rows.compactMap { row in try row[0].text.flatMap { try item(source: source, sourceId: $0) } }
    }

    /// 不算废纸篓里的：再存一次要走到收件、从废纸篓放回来（第 15 张工单）
    func hasContent(source: String, member: String) throws -> Bool {
        try !database.rows("SELECT 1 FROM item_members JOIN items ON items.id = item_id WHERE source = ? AND member_id = ? AND needs_completion = 0 AND trashed_at IS NULL LIMIT 1",
                           [.text(source), .text(member)]).isEmpty
    }

    /// 记一条新收藏，连同它要下载的图片和头像（同一次写，不会记了收藏、漏了图片）。返回它在核心库里的编号
    /// also：和这一条同一次写的别的记录（电脑上的文件记自己那一行）
    func insert(_ capture: Capture, folder: String, contents: Contents, rule: DownloadRecords.Rule, at time: Date,
                also: (Int64) throws -> Void = { _ in }) throws -> Int64 {
        try database.transaction {
            try database.execute(
                """
                INSERT INTO items (source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead, needs_completion,
                                   lead_translated)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [.text(capture.source.id), .text(capture.sourceId), .text(capture.url), .text(capture.authorId),
                 .text(capture.authorHandle), .text(Self.timestamp(capture.published)), .text(Self.timestamp(time)),
                 .text(Self.timestamp(time)), .text(folder), .text(capture.lead), .integer(capture.needsCompletion ? 1 : 0),
                 contents.translatedLead.map { .text($0) } ?? .null]
            )
            let id = try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0
            try addMembers(capture.memberIds, to: id)
            _ = try downloads.record(item: id, source: capture.source.id, contents, rule: rule, at: time)  // 新的一条没有要改名的
            try previews.record(item: id, preview: contents.preview ?? ListPreview(authorName: capture.authorHandle))
            try search.record(item: id, text: contents.search)
            try also(id)
            return id
        }
    }

    /// 重新抓取：记一下时间、补上新的成员、照这次的 内容.md 对一遍图片和头像；阅读状态这些一概不碰。
    /// 返回编号挪了以后 图片/ 里要怎么改名
    func refresh(_ item: Item, with capture: Capture, contents: Contents, rule: DownloadRecords.Rule, at time: Date,
                 merging others: [Item] = []) throws -> DownloadRecords.Plan {
        try database.transaction {
            for other in others {
                // 只合核心库里的记录；目录和里面的文件都保留。任一条被读过、标过星、标过不给其他 AI 看，合并后照旧算，放进过的分类都留着。
                try database.execute("UPDATE items SET read_state = 'read' WHERE id = ? AND EXISTS (SELECT 1 FROM items WHERE id = ? AND read_state = 'read')",
                                     [.integer(item.id), .integer(other.id)])
                try database.execute("UPDATE items SET starred = 1 WHERE id = ? AND EXISTS (SELECT 1 FROM items WHERE id = ? AND starred = 1)",
                                     [.integer(item.id), .integer(other.id)])
                try database.execute("UPDATE items SET withheld = 1 WHERE id = ? AND EXISTS (SELECT 1 FROM items WHERE id = ? AND withheld = 1)",
                                     [.integer(item.id), .integer(other.id)])
                try database.execute("INSERT OR IGNORE INTO item_members SELECT ?, member_id FROM item_members WHERE item_id = ?",
                                     [.integer(item.id), .integer(other.id)])
                // 在哪些分类里也合过来（删掉那一条时它自己的跟着删）；谁放的、从哪移出去过先合，要照合之前各自在哪看
                try categories.filing.merge(other.id, into: item.id)
                try reasons.merge(other.id, into: item.id)
                try database.execute("INSERT OR IGNORE INTO item_categories (category_id, item_id, added_at) SELECT category_id, ?, added_at FROM item_categories WHERE item_id = ?",
                                     [.integer(item.id), .integer(other.id)])
                try database.execute("DELETE FROM item_members WHERE item_id = ?", [.integer(other.id)])
                try database.execute("DELETE FROM files WHERE item_id = ?", [.integer(other.id)])
                try knowledge?.merge(other.id, into: item.id)
                try prompts.merge(other.id, into: item.id)
                try database.execute("DELETE FROM items WHERE id = ?", [.integer(other.id)])
            }
            try database.execute("UPDATE items SET updated_at = ?, lead = ?, lead_translated = ? WHERE id = ?",
                                 [.text(Self.timestamp(time)), .text(capture.lead), contents.translatedLead.map { .text($0) } ?? .null, .integer(item.id)])
            if !capture.needsCompletion {
                // 只存链接时作者还不知道，发布时间从编号算的；补全时换成平台给的，保存时间、阅读状态和路径不动。
                try database.execute("UPDATE items SET source_id = ?, url = ?, author_id = ?, author_handle = ?, published_at = ?, needs_completion = 0 WHERE id = ?",
                                     [.text(capture.sourceId), .text(capture.url), .text(capture.authorId), .text(capture.authorHandle),
                                      .text(Self.timestamp(capture.published)), .integer(item.id)])
            }
            try addMembers(capture.memberIds, to: item.id)
            try previews.record(item: item.id, preview: contents.preview ?? ListPreview(authorName: capture.authorHandle))
            try search.record(item: item.id, text: contents.search)
            return try downloads.record(item: item.id, source: capture.source.id, contents, rule: rule, at: time)
        }
    }

    /// 删掉一条收藏里的几条评论（Library+Comments，内容.md 和原始数据已经照删好的写好）：记进删除名单、不再算这条收藏里的，
    /// 列表的样子、图片跟着新的 内容.md 重记（删掉的评论的图片在回的 Plan 里，连文件一起不要）
    func removeComments(item: Int64, source: String, ids: [String], contents: Contents, rule: DownloadRecords.Rule, at time: Date) throws -> DownloadRecords.Plan {
        try database.transaction {
            try deletedComments.record(source: source, ids: ids, item: item, at: time)
            try database.execute("UPDATE items SET updated_at = ? WHERE id = ?", [.text(Self.timestamp(time)), .integer(item)])
            if let preview = contents.preview { try previews.record(item: item, preview: preview) }
            return try downloads.record(item: item, source: source, contents, rule: rule, at: time)
        }
    }

    /// 照原始数据重算过（以前存的收藏补记视频，媒体下载第 03 张；内容.md 已经写好）：列表的样子、图片跟着新的 内容.md 重记
    func rebuilt(item: Int64, source: String, contents: Contents, rule: DownloadRecords.Rule, at time: Date) throws -> DownloadRecords.Plan {
        try database.transaction {
            if let preview = contents.preview { try previews.record(item: item, preview: preview) }
            return try downloads.record(item: item, source: source, contents, rule: rule, at: time)
        }
    }

    /// 翻过了、转好了视频文字（Library+Translate、Library+Transcribe，隐藏文件和 内容.md 已经写好）：列表那一行换成第一条的译文、
    /// 简介也换成译文（文章类的，待定第 184 张），要搜的字照新的算（加上译文、视频文字）。这两样不添图片，图片的记录不动
    func annotated(item: Int64, contents: Contents, at time: Date) throws {
        try database.transaction {
            try database.execute("UPDATE items SET updated_at = ?, lead_translated = ? WHERE id = ?",
                                 [.text(Self.timestamp(time)), contents.translatedLead.map { .text($0) } ?? .null, .integer(item)])
            if let preview = contents.preview { try previews.record(item: item, preview: preview) }
            try search.record(item: item, text: contents.search)
        }
    }

    /// ids 里哪些收过：是某条收藏本身，或在某条收藏里，都算；废纸篓里的不算（插件不打蓝勾，用户再点保存就放回来，第 15 张工单）。按 ids 原来的顺序返回
    func collected(sources: [String], ids: [String]) throws -> [String] {
        let marks = Array(repeating: "?", count: sources.count).joined(separator: ", ")
        return try ids.filter { id in
            try !database.rows(
                """
                SELECT 1 FROM item_members JOIN items ON items.id = item_id
                WHERE items.source IN (\(marks)) AND member_id = ? AND items.trashed_at IS NULL LIMIT 1
                """,
                sources.map { .text($0) } + [.text(id)]
            ).isEmpty
        }
    }

    private func addMembers(_ ids: [String], to item: Int64) throws {
        for id in ids {
            try database.execute("INSERT OR IGNORE INTO item_members (item_id, member_id) VALUES (?, ?)", [.integer(item), .text(id)])
        }
    }

    /// 走过几步记在库自己的 user_version 里；每一步和「走到第几步」一起提交，中途断了下次从断的那步重来
    private func migrate() throws {
        let done = Int(try database.rows("PRAGMA user_version")[0][0].integer ?? 0)
        for (index, step) in Self.migrations.enumerated() where index >= done {
            // 外键只能在事务外面开关（SQLite 的规矩）：这一步跑完不管成没成都开回来
            let rebuild = Self.rebuildSteps.contains(index)
            if rebuild { try database.execute("PRAGMA foreign_keys = OFF") }
            defer { if rebuild { try? database.execute("PRAGMA foreign_keys = ON") } }
            try database.transaction {
                // 只认这一步弄断的：库里本来就有连不上的（别处的老毛病），不能让升级每回都没做成、himind 打不开
                let before = rebuild ? try database.rows("PRAGMA foreign_key_check").count : 0
                try database.script(step)
                if rebuild, case let after = try database.rows("PRAGMA foreign_key_check"), after.count > before {
                    throw BrokenLinks(table: after.last?[0].text ?? "?", step: index + 1)
                }
                try database.script("PRAGMA user_version = \(index + 1)")
            }
        }
    }

    /// 重建表的那一步跑完，有记录连到了不存在的行：整步撤回，库照旧停在上一步
    struct BrokenLinks: Error, CustomStringConvertible {
        let table: String
        let step: Int
        var description: String { "资料库升级第 \(step) 步没做成：\(table) 里有记录连不上，已撤回，资料库没动" }
    }

    /// 例如 2026-10-24T00:00:00.000Z。带到毫秒：同一秒里先存后重新抓取，也分得出先后
    static func timestamp(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    /// 毫秒（从 1970 年起）写成和 timestamp 一样的样子。不先换成 Date：毫秒换成秒的小数有误差，.001 会被写成 .000
    static func timestamp(milliseconds: Int64) -> String {
        let (seconds, rest) = milliseconds.quotientAndRemainder(dividingBy: 1000)
        let whole = Date(timeIntervalSince1970: TimeInterval(seconds)).formatted(Date.ISO8601FormatStyle())
        return whole.dropLast() + String(format: ".%03lldZ", rest)
    }

    static func date(from timestamp: String) -> Date? {
        try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(timestamp)
    }
}
