import Foundation
import Shared

// 资料库：用户选定的一个文件夹，himind 统一管（规格「资料库」）。最外层是 收藏、数据库、模型、运行环境、缓存。
// 后台一次只写一件事：所有读写都经过这一个 actor，一件做完才做下一件。
actor Library {
    static let rawDataFile = ".原始数据.json"
    /// 给 AI 读的那份；「复制路径」复制的就是它
    static let contentsFile = "内容.md"
    /// 原样的网页（公众号文章有，Contents.original）：和 内容.md 一起写，图的地址照同一份下载状态换
    static let originalFile = "原版.html"

    enum Area: String, CaseIterable {
        case items = "收藏"
        case database = "数据库"
        case models = "模型"
        case runtimes = "运行环境"
        case cache = "缓存"
        /// 排版样式（公众号这条线第 10 张）：用户自己写的，跟着备份
        case styles = "排版样式"
        /// 从收藏里圈出来的提示词，一条一个文件夹（提示词第 01 张）：头一条存下时才建
        case prompts = "提示词"
        /// 助手写的报告另存的 MD，一份一个文件（助手第 06 张）：头一份写好时才建
        case reports = "报告"

        /// 能重新下载或重建的，设成时间机器不备份
        var rebuildable: Bool { [.models, .runtimes, .cache].contains(self) }
    }

    let root: URL
    /// 资料库最外层的某一块（模型、运行环境、缓存……）
    nonisolated func folder(_ area: Area) -> URL { root.appending(path: area.rawValue) }
    // 下面三样资料库自己的文件（Library+Downloads.swift）也要用，别处不碰
    let database: CoreDatabase
    let now: @Sendable () -> Date
    /// 收下、重新抓取过哪几条：窗口等着这个（推送）
    nonisolated let changes = ChangeFeed()
    /// 正在翻的那几条翻到哪了
    nonisolated let desk = TranslationDesk()
    /// 转文字的队伍里有新排上的（视频下好、选了马上转）：按一下，转文字那件活醒过来（Library+Transcribe.swift，视频转文字第 04 张）
    nonisolated let transcriptionBell = Bell()
    /// 插件上次来说话的时间最近一次写进核心库是什么时候（Library+Settings.swift：不每回都写）
    var pluginSeenWritten: Date?
    /// 插件报到时说的版本、更新不了没有，最近一次写进核心库的是什么（一样的不再写）
    var pluginVersionWritten: String?
    var pluginStuckWritten: Bool?
    /// 语义索引（搜索第 05 张）：每条收藏切好的几段和向量，核心库之外单独一个库（Library+Semantic.swift）
    let semanticIndex: SemanticIndex
    /// 知识库（Library+Knowledge）：树的数记在它里面，整个资料库只开这一个
    let knowledge: KnowledgeStore
    /// 知识库「找」用的索引，核心库之外单独一个库（Library+KnowledgeFind）
    let knowledgeIndex: KnowledgeIndex
    /// 知识库改过了、语义搜索打开了：按一下，给它算向量的那件活（KnowledgeFinder）醒过来
    nonisolated let knowledgeBell = Bell()
    /// 统计页「AI 处理」读视频文字时记着上回读的，只重读改过的（统计页第 03 张）
    let transcriptTallies = TranscriptTallies()
    /// 后台这次什么时候开起来的（统计页「后台与备份」的运行时间，第 05 张）：资料库在后台一开起来就打开，就拿打开它的这一刻算
    let startedAt: Date
    /// 语义索引的队伍里有新排上的：按一下，算向量的那件活（SemanticWorker）醒过来
    nonisolated let semanticBell = Bell()
    /// 有等着认图里的字的了
    nonisolated let pictureBell = Bell()
    /// 新存的最多等认图多久再归类（Library+Pictures）；nil 是新存的不自己认（检查用）
    let pictureHold: TimeInterval?
    /// 有新排上等着判断该放哪个分类的、快速决策换了模型：按一下，自动放分类那件活（AutoFiler）醒过来
    nonisolated let filingBell = Bell()
    /// 有等着写介绍的 GitHub 项目了、换了写介绍的模型
    nonisolated let introBell = Bell()
    /// 刚存下、重新抓取了 GitHub 项目：没有封面的去仓库里找（ShotFinder）
    nonisolated let shotBell = Bell()
    /// 图片的画面算好了、分类改过了、打开了图片自动归类：按一下，照画面归类那件活（PhotoFiler）醒过来
    nonisolated let photoBell = Bell()
    /// 有等着整理提示词的收藏了，提示词等着的图、视频下好了
    nonisolated let promptBell = Bell()
    /// 有外文等着翻了（AutoTranslator）
    nonisolated let translateBell = Bell()
    /// 后台自己翻的，这会儿轮到哪一条收藏（AutoTranslator）
    var autoTranslating: Int64?
    /// 存下的推文有视频缺地址（XVideoFiller）
    nonisolated let lostVideoBell = Bell()
    /// 每日检查的开关动了
    nonisolated let checkBell = Bell()
    /// 模型设置改过了：「拆」和「沉淀」停住的队伍接上（Library+AIModels）
    nonisolated let splitBell = Bell()
    /// 知识库改过了、有一件拆完了、停下了：按一下，归进知识树那件活（Settler）醒过来去看有没有要归的、要写的
    nonisolated let settleBell = Bell()
    /// 用户在「尚未归类」顶上点了「查找」：按一下，新建分类以后找一遍那件活（CategoryFinder）醒过来
    nonisolated let findingBell = Bell()
    /// 找一遍正等着接口缓过来（CategoryFinder 等的时候写上，接着问时擦掉）：在找的那几行带上它，窗口写「稍后自动继续」
    var findWaiting: FindAPI.Waiting?
    /// 语义搜索换了人算、那个接口的密钥改过：本地处理队列从头看一遍（LocalQueue.moved）
    nonisolated let vectorBell = Bell()
    /// 自动放分类整队在等、停住了（AutoFiler 写上；改了模型设置、点了重试的擦掉）：只记在内存里，后台重开马上再试
    var filingHold: FilingHold?
    /// 正在下的哔哩哔哩视频下到几成（哔哩哔哩这条线第 07 张）
    nonisolated let biliProgress = BiliProgress()
    /// 能撤的操作怎么改回去（Library+Undo.swift，第 15 张工单）
    var undoLog = UndoLog()
    /// 助手正在归类的那一批（Library+Sort）
    var sortingNow: Int64?
    /// 每日检查正在往哪张单子上列（Library+Check）
    var checkingNow: Int64?
    /// 彻底删除拖进来的文件时在后台算校验值、真删的那件活（Library+DiscardLocal.swift）
    var discarding: Task<Void, Never>?
    let timeZone: TimeZone
    /// 认得的来源（Source.all）；检查另给一份，看各处是不是按来源分派
    nonisolated let sources: [Source]

    /// 这个编号的来源；不认得是 nil
    nonisolated func source(_ id: String) -> Source? { sources.first { $0.id == id } }

    /// 网络请求开始前看到的内容；写回时在同一个 actor 里核对，避免盖掉等待期间插件的新收件。
    struct CollectionSnapshot: Sendable {
        let rawData: JSONValue?
        fileprivate let sequence: Int
    }

    /// 没有就建好；now、timeZone 给检查固定时间和时区用
    init(root: URL, now: @escaping @Sendable () -> Date = { Date() }, timeZone: TimeZone = .current, sources: [Source] = Source.all,
         pictureHold: TimeInterval? = 600) throws {
        for area in Area.allCases where ![.prompts, .reports].contains(area) {
            var folder = root.appending(path: area.rawValue, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if area.rebuildable {
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try folder.setResourceValues(values)
            }
        }
        Self.forgetHeldMedia(root: root)
        self.root = root
        self.now = now
        startedAt = now()
        self.timeZone = timeZone
        self.sources = sources
        self.pictureHold = pictureHold
        database = try CoreDatabase(path: root.appending(path: Area.database.rawValue).appending(path: CoreDatabase.fileName).path)
        try Self.backfillPreviews(database, root: root, timeZone: timeZone, sources: sources)
        try Self.redoTranslatedSummaries(database, root: root, timeZone: timeZone, sources: sources)
        try Self.redoFourPictures(database, root: root, timeZone: timeZone, sources: sources)
        try Self.redoLocalVideoCovers(database, root: root, timeZone: timeZone, sources: sources)
        try Self.queueWebCovers(database)
        try PromptSpotting.begin(database, at: startedAt)
        try Self.beginTranslatingNew(database, at: startedAt)
        try database.backfill.queueOwnCovers(at: startedAt)
        try Self.backfillSearch(database, root: root, timeZone: timeZone, sources: sources)
        Self.moveWechatNotes(database, root: root, sources: sources)
        // 以前就存过图片的，图片那一套分类这时补上（StarterCategories）；没建成下回打开再来，不挡着开库
        do {
            for starter in StarterCategories.all { _ = try database.startCategories(starter, at: startedAt) }
            try database.describeImageCategories(at: startedAt)
        } catch { AgentLog.write("先建好的分类没建上：\(error)") }
        Self.clearUnfinishedFile(database, root: root)
        Self.clearDiscarded(root: root)
        semanticIndex = try SemanticIndex(folder: root.appending(path: Area.database.rawValue).appending(path: SemanticIndex.folderName))
        knowledge = database.attachKnowledge(root: root)
        knowledge.clock = (now, timeZone)
        knowledgeIndex = try KnowledgeIndex(folder: root.appending(path: Area.database.rawValue).appending(path: KnowledgeIndex.folderName))
        knowledge.changed = { [changes, knowledgeBell, settleBell] in
            changes.recordKnowledge($0)
            knowledgeBell.ring()
            settleBell.ring()
        }
        let more = knowledge.fileSplits() != nil  // 上回没写成的、后来并过的几条，先写一批
        let store = knowledge, core = database
        store.unfiled = { [weak self] in Task { await self?.fileMoreSplits() } }
        if more { store.unfiled() }
        // 没改成的下回打开再来，不挡着开库
        do { try store.unproveOwnWord(at: startedAt) } catch { AgentLog.write("知识库：以前自己给自己作证的几句没改成：\(error)") }
        do {
            let gathers = try Self.storedAIModels(core).gathersPrompts
            try OldPromptDirection(database: core, knowledge: store).retire(gathers: gathers, at: startedAt)
        } catch { AgentLog.write("知识库：自带的「提示词」方向没挪成：\(error)") }
    }

    /// 保存时间不照现在的：at 是哪天；old 是以前的一大批（不马上算、不自动归类）
    struct Dated: Sendable {
        let at: Date
        let old: Bool
    }

    /// 收下一条。已有的：保存答「已存过」、不动它；重新抓取把新内容合进原始数据，阅读状态这些不碰。
    /// 内容.md 里的图片、头像同时记进核心库排队，下载工人在后面慢慢下
    /// imported：从旧推文数据库导进来的（第 35 张工单），是它在旧库里第一次抓到的时间，记成这条的保存时间。
    /// 导入只添新的：himind 里已经有这个对话的（在废纸篓里的也算）一概不动，答「已存过」
    /// dated：保存时间不照现在的（跟着 GitHub 星标收的照点星的时间，GitHub这条线第 07 张）
    /// prepare：新的一条写 内容.md 以前先往文件夹里放好的（从 HiGitHub 搬来的介绍、封面，第 06 张）
    func collect(_ incoming: Capture, ifUnchanged snapshot: CollectionSnapshot? = nil, imported: Date? = nil,
                 dated: Dated? = nil, prepare: ((URL) throws -> Void)? = nil) throws -> PluginProtocol.Status {
        let capture = try skippingDeleted(incoming)
        // 同一平台的另一个来源里已经有这一篇（小绿书以前存在公众号里、还没挪过来，Library+WechatNotes）：不另存一份
        for other in family(of: capture.source) where other != capture.source {
            if try database.item(source: other.id, sourceId: capture.sourceId) != nil { return .alreadyCollected }
        }
        // 取链接的网络请求在 actor 外面等；等的那会儿插件已经补全了，就不能用「只有链接」盖回去或另建一条。
        if capture.needsCompletion, try database.hasContent(source: capture.source.id, member: capture.sourceId) { return .alreadyCollected }
        let matches = try capture.needsCompletion
            ? database.item(source: capture.source.id, sourceId: capture.sourceId).map { [$0] } ?? []
            : database.overlappingItems(source: capture.source.id, members: capture.memberIds)
        if imported != nil, !matches.isEmpty { return .alreadyCollected }
        // 整串回话还可能合并其他旧收藏：所有会被写到的成员都要核对，不能只看链接指向的那条。
        if let snapshot, changes.hasChanges(to: matches.map(\.id), since: snapshot.sequence) { return .alreadyCollected }
        // 已知整段对话的根不在这次数据里：只是成员单条的降级回话，不能把原来的主帖改成回复。
        if !capture.needsCompletion, matches.contains(where: { !capture.memberIds.contains($0.sourceId) }) { return .alreadyCollected }
        // 只有链接的半截推文搬进收件箱时放进了废纸篓（公众号这条线第 17 张，资料库第 40 步）：存下整条时拿回来，在原处补全
        let halves = capture.needsCompletion ? [] : matches.filter { $0.trashed && $0.needsCompletion }.map(\.id)
        if !halves.isEmpty { _ = try database.trash.move(halves, to: .here, at: now()) }
        // 在废纸篓里的再存一次（第 15 张工单）：从废纸篓放回来，插件说「已从废纸篓放回」（归档着的没进过废纸篓，照常说已保存）；彻底删掉过的已经不在核心库里，照常存成新的
        let trashed = matches.filter { $0.trashed && !halves.contains($0.id) }.map(\.id)
        if !trashed.isEmpty {
            let back = try database.trash.move(trashed, to: .here, at: now())
            changes.record(trashed, content: false)
            return back.allSatisfy { $0.before.archived != nil } ? .accepted : .restored
        }
        if let item = matches.first {
            guard capture.action == .refresh || (!capture.needsCompletion && (item.needsCompletion || item.sourceId != capture.sourceId || matches.count > 1)) else { return .alreadyCollected }
            return try update(item, merging: Array(matches.dropFirst()), with: capture, later: dated?.old == true)
        }
        let relative = try newFolder(for: capture)
        let folder = root.appending(path: relative, directoryHint: .isDirectory)
        let saved = imported ?? dated?.at ?? now()
        // 导入的（第 35 张）先什么都不下，头像也不下（媒体下载第 01 张）；平时照设置「下载媒体」
        let rule = DownloadRecords.Rule(download: try imported == nil ? downloadsMedia(capture.source) : [], avatars: imported == nil)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let id: Int64
        do {
            try prepare?(folder)
            let contents = try write(capture, capture.rawData([]), saved: saved, to: folder, item: nil, rule: rule)
            id = try database.insert(capture, folder: relative, contents: contents, rule: rule, at: saved)
        } catch {
            try? FileManager.default.removeItem(at: folder)  // 没记进核心库的文件夹不留着
            throw error
        }
        changes.record([id])
        // 彻底删掉以前圈出来的提示词，又连上了
        let prompts = try database.prompts.ids(of: [id])
        if !prompts.isEmpty { changes.recordPrompts(prompts) }
        // 导入的、以前点过星的那一大批不马上算：排成不急的，本地处理队列夜里分批算（搜索第 06 张）
        let old = imported != nil || dated?.old == true
        if old { queueSemantic([id], later: [id: CoreDatabase.timestamp(saved)]) } else { queueSemantic([id]) }
        startCategories(for: capture.source.id)
        noteLostVideos(id, capture.source)
        if capture.source == .github { shotBell.ring() }
        // 以前的收藏一大批进来，不自动判断该放哪个分类（规格「什么时候问」）
        if !old {
            queueIntro(id, source: capture.source)
            queuePictures(id)
            queueFiling([id])
            queueTranslation(id)
            settleBell.ring()
        }
        try queueCaptions(item: id)
        return .accepted
    }

    /// 删除名单里的评论（第 11 张工单）：这次送来的里有，就不算这条收藏里的、合进原始数据以后再拿掉（原来那份里早删了）。
    /// 用户点保存的那一条（sourceId）不拦
    private func skippingDeleted(_ capture: Capture) throws -> Capture {
        let others = capture.memberIds.filter { $0 != capture.sourceId }
        let skipped = try database.deletedComments.listed(source: capture.source.id, among: others)
        guard !skipped.isEmpty else { return capture }
        var kept = capture
        let merge = capture.rawData, source = capture.source
        kept.memberIds.removeAll(where: skipped.contains)
        kept.rawData = { existing in source.adapter.removing(skipped, from: merge(existing)) }
        return kept
    }

    func hasContent(source: Source, member: String) throws -> Bool {
        try database.hasContent(source: source.id, member: member)
    }

    /// 具体字段和重试规则由来源适配器解释；资料库只负责读取、写回前核对。
    func snapshot(source: Source, member: String) throws -> CollectionSnapshot {
        CollectionSnapshot(rawData: try rawData(source: source, member: member), sequence: changes.sequence)
    }

    private func rawData(source: Source, member: String) throws -> JSONValue? {
        guard let item = try database.overlappingItems(source: source.id, members: [member]).first else { return nil }
        return try existingRawData(in: root.appending(path: item.folder))
    }

    /// 窗口的列表里的一段；位置用的那一条已经没有了是 nil
    func page(_ scope: ItemPages.Scope, at position: ItemPages.Position, limit: Int) throws -> WindowAPI.Page? {
        try database.pages.page(scope, at: position, limit: limit)
    }

    /// 按编号再要几条（窗口听说它们变了）
    func lookup(_ ids: [Int64]) throws -> [WindowAPI.Item] {
        try database.pages.lookup(ids)
    }

    /// 时间轴用的条数
    func counts(_ scope: ItemPages.Scope, edges: [Int64]) throws -> WindowAPI.Counts {
        try database.pages.counts(scope, edges: edges)
    }

    /// 按资料库的本地日历分天；重新抓取不改 saved_at，不会重复计数。
    func status() throws -> AgentStatus {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let start = calendar.startOfDay(for: now())
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let edges = [start, end].map { Int64(($0.timeIntervalSince1970 * 1000).rounded()) }
        let today = try database.pages.counts(ItemPages.Scope(source: nil), edges: edges).counts.first ?? 0
        return AgentStatus(build: AppBuild.current, today: today)
    }

    /// ids 里哪些收过（插件拿来显示蓝勾）
    /// 插件说的是平台（公众号）：这个平台下的几个来源（公众号、小绿书，第 19 张）存过哪个都算
    func collected(source: Source, ids: [String]) throws -> [String] {
        try database.collected(sources: family(of: source).map(\.id), ids: ids)
    }

    /// 插件说的这个平台下有哪几个来源（只有它自己的就是它）
    nonisolated func family(of source: Source) -> [Source] {
        let found = sources.filter { $0.platformId == source.platformId }
        return found.isEmpty ? [source] : found
    }

    /// 刚收下（或早就收过）的这一条在核心库里的编号：插件提示里「在 himind 里看」照它定位（公众号这条线第 05 张）。
    /// 找法同 collect：先按平台编号，再按成员（X 点对话里哪条都算这一条）；找不到（已经彻底删掉、这回没存）是 nil
    /// 同一平台的几个来源都找（还没挪到小绿书的那条也找得到，第 19 张）
    func itemID(of capture: Capture) throws -> Int64? {
        for source in family(of: capture.source) {
            if let item = try database.item(source: source.id, sourceId: capture.sourceId) { return item.id }
        }
        return try database.overlappingItems(source: capture.source.id, members: capture.memberIds).first?.id
    }

    /// 收藏/<来源>/@<作者>/<日期 开头几个字>，同名的加「 2」「 3」；磁盘上有的、核心库里记着的都算占用
    private func newFolder(for capture: Capture) throws -> String {
        let parent = [Area.items.rawValue, capture.source.folder, FolderName.author(capture.authorHandle)].joined(separator: "/")
        let title = FolderName.title(published: capture.published, text: capture.lead, fallback: capture.leadFallback, timeZone: timeZone)
        let name = try FolderName.unique(title) { name in
            let path = parent + "/" + name
            if FileManager.default.fileExists(atPath: root.appending(path: path).path) { return true }
            return try database.folderIsTaken(path)
        }
        return parent + "/" + name
    }

    /// 文件夹里原来的原始数据；没有是 nil。有但读不懂就报错、不覆盖，免得把以前抓到的评论冲掉
    func existingRawData(in folder: URL) throws -> JSONValue? {
        let file = folder.appending(path: Self.rawDataFile)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONValue.parse(Data(contentsOf: file))
    }

    /// 内容.md 照原始数据写，两份说的总是同一回事；两份都先算好再写，算不出来就哪份都不动。
    /// 文件夹里另外记的译文（第 23 张工单）、视频文字（视频转文字第 01 张）一起写进去：重新抓取、删评论、翻译、转文字都走这里，这两节不会丢。
    /// item 是 nil：新的一条；rule：这条的媒体怎么记（不在本地的，内容.md 写原地址，Library+MediaDownload）
    func write(_ capture: Capture, _ rawData: JSONValue, saved: Date, to folder: URL, item: Int64?, rule: DownloadRecords.Rule) throws -> Contents {
        // 自带字幕的（YouTube）先把字幕写进视频文字，下面读出来一起写进 内容.md（Library+Captions）
        try storeCaptions(capture.source, rawData, in: folder)
        let annotations = Annotations.read(in: folder)
        let render = { [timeZone] raw in
            capture.source.adding(annotations.pictures, to: try capture.contents(raw, saved, timeZone, annotations), raw)
        }
        return try write(rawData, contents: render, to: folder) {
            capture.source.contentsLinks(try self.remoteAfterRecording(item: item, files: $0.files, rule: rule, untilStored: capture.source.remoteUntilStored))
        }
    }

    /// 改过原始数据以后重写两份（删评论、翻译）：内容.md 由来源的适配器照它重算，不在本地的照样写原地址
    /// （只记地址的照旧只记地址，DownloadRecords.next；防：不下载时存的、后来开了下载再翻译，内容.md 指到一张没下的本地图）
    func write(_ source: Source, _ rawData: JSONValue, saved: Date, to folder: URL, item: Int64, rule: DownloadRecords.Rule) throws -> Contents {
        let annotations = Annotations.read(in: folder)
        return try write(rawData, contents: { try source.contents($0, saved: saved, timeZone: timeZone, annotations: annotations) }, to: folder) {
            source.contentsLinks(try self.remoteAfterRecording(item: item, files: $0.files, rule: rule, untilStored: source.remoteUntilStored))
        }
    }

    private func write(_ rawData: JSONValue, contents make: (JSONValue) throws -> Contents, to folder: URL,
                       notLocal: (Contents) throws -> [String: String]) throws -> Contents {
        let raw = try rawData.encoded()
        let contents = try make(rawData)
        let remote = try notLocal(contents)
        try raw.write(to: folder.appending(path: Self.rawDataFile), options: .atomic)
        return try writeLinked(contents, remote: remote, in: folder)
    }

    /// 内容.md（有原版的连 原版.html）里不在本地的图换成原地址，写下来（和文件里的一样就不动）；回换好的那份。
    /// 收下、重新抓取、改原始数据、文件的下载状态变了都走这一处，两份的图总照同一份下载状态写
    func writeLinked(_ contents: Contents, remote: [String: String], in folder: URL) throws -> Contents {
        var contents = contents
        contents.text = Self.linking(contents.text, remote: remote)
        contents.original = contents.original.map { CleanHTML.linking($0, remote: remote) }
        for (name, text) in [(Self.contentsFile, contents.text), (Self.originalFile, contents.original)] {
            guard let text else { continue }
            let file = folder.appending(path: name)
            if (try? String(contentsOf: file, encoding: .utf8)) != text { try Data(text.utf8).write(to: file, options: .atomic) }
        }
        return contents
    }
}
