import Foundation

// 「拆」在资料库这一头（知识库第 02 张）：一条收藏给 AI 看的全文、要认的图、还在等的材料。队伍在核心库 kb_jobs（ExtractRecords）。
extension Library {
    /// 一条收藏拿来拆的几样
    struct ExtractSource: Sendable {
        /// 来源/平台编号
        let key: String
        let head: String
        let body: String
        let version: String
    }

    /// 排着的这一条现在能不能拆
    enum ExtractReady: Equatable {
        /// 收藏没了、在最近删除里：跳过
        case gone
        case downloading
        /// 视频文字正排着、在转
        case transcribing
        /// 有几段视频没转过文字，可以先转
        case untranscribed(Int)
        /// 可以拆了；unheard 是几段视频没有文字
        case ready(unheard: Int)
    }

    /// 这一条是哪条收藏、第一行字；收藏没了是 nil
    func extractName(_ item: Int64) throws -> (key: String, title: String)? { try database.extracts.item(item).map { ($0.key, $0.title) } }

    /// 照「来源/平台编号」找收藏；找不到、在最近删除里的回 nil
    func extractItem(_ key: String) throws -> Int64? {
        let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, let item = try database.item(source: parts[0], sourceId: parts[1]) else { return nil }
        return try database.extracts.item(item.id)?.trashed == false ? item.id : nil
    }

    /// 只存了链接、内容还没拿到
    func extractLinkOnly(_ item: Int64) throws -> Bool { try database.detailItem(item)?.needsCompletion == true }

    func extractReady(_ item: Int64) throws -> ExtractReady {
        guard let row = try database.extracts.item(item), !row.trashed else { return .gone }
        guard try !database.extracts.downloading(item) else { return .downloading }
        guard let found = try transcribableOrNone(item) else { return .ready(unheard: 0) }
        let known = Transcripts.read(in: found.folder)
        let missing = Set(found.videos.map(\.url)).filter { known[$0] == nil }
        guard !missing.isEmpty else { return .ready(unheard: 0) }
        let states = try database.transcriptions.states(of: item)
        if missing.contains(where: { [.queued, .running].contains(states[$0]?.state) }) { return .transcribing }
        let failed = missing.filter { states[$0]?.state == .failed }.count
        guard failed < missing.count, try storedTranscribe().ready else { return .ready(unheard: missing.count) }
        return .untranscribed(missing.count)
    }

    /// 全文：开头几行和接着的正文分开给（长的分几回问，开头每一回都带）
    func extractSource(_ item: Int64) throws -> ExtractSource {
        guard let row = try database.extracts.item(item) else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        var material = try knowledgeMaterial(item, studied: true)
        material.head.usual = try knowledge.usual(source: material.source)
        return .init(key: row.key, head: material.head.text, body: material.text.reading, version: material.text.version)
    }

    /// 要认的图：在本机、还没认过的；unseen 是不在这台电脑上的几张
    func extractPictures(_ item: Int64) throws -> (folder: URL, todo: [KnowledgeText.Picture], unseen: Int) {
        guard let row = try database.extracts.item(item) else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        let folder = root.appending(path: row.folder, directoryHint: .isDirectory)
        let seen = KnowledgeText.seen(in: folder)
        let new = try knowledgeMaterial(item, studied: true).text.pictures.filter { seen[$0.url] == nil }
        let here = new.filter { !$0.path.contains("://") && FileManager.default.fileExists(atPath: folder.appending(path: $0.path).path) }
        return (folder, here, new.count - here.count)
    }

    /// 认过一张：记进收藏文件夹里的 .图里的字.json，没有字的也记，不再认第二回
    func keepPictureText(_ url: String, _ words: String, in folder: URL) throws {
        var seen = KnowledgeText.seen(in: folder)
        seen[url] = words
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        try encoder.encode(seen).write(to: folder.appending(path: KnowledgeText.seenFile), options: .atomic)
    }

    /// 这一条已经照哪几个方向拆过、各几份
    func extractHad(_ key: String) throws -> [Knowledge.ExtractPlan.Had] {
        let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return [] }
        var had: [Knowledge.ExtractPlan.Had] = []
        for entry in try knowledge.grown(source: parts[0], sourceId: parts[1]).entries {
            let at = had.firstIndex { $0.direction == entry.direction.id } ?? had.endIndex
            if at == had.endIndex { had.append(.init(direction: entry.direction.id, entries: 0)) }
            had[at].entries += 1
            if entry.direction.onTree == true { had[at].says = try (had[at].says ?? 0) + knowledge.said(in: entry.id) }
        }
        return had
    }

    // MARK: - 队伍

    /// 没做完的，照做的先后
    func openExtracts() throws -> [ExtractRecords.Job] { try database.extracts.open() }

    /// 给窗口看的那一串：没做完的全给，加上最近做完的
    func listedExtracts() throws -> [ExtractRecords.Job] { try database.extracts.listed() }

    func extractJob(_ id: Int64) throws -> ExtractRecords.Job? { try database.extracts.job(id) }

    func extractJob(item: Int64) throws -> ExtractRecords.Job? { try database.extracts.job(item: item) }

    func addExtract(_ item: Int64, directions: [String]) throws -> ExtractRecords.Job {
        let job = try database.extracts.add(item: item, directions: directions, at: now())
        changes.recordKnowledge([job.name])
        return job
    }

    /// 读出来、改、存回去在资料库里一口气做完（这中间又勾了新方向不会被盖掉），跟开着的窗口说一声
    @discardableResult
    func changeExtract(_ id: Int64, _ change: @Sendable (inout ExtractRecords.Job) -> Void) throws -> ExtractRecords.Job? {
        guard var job = try database.extracts.job(id) else { return nil }
        let was = job.active
        change(&job)
        job.updatedAt = now()
        try database.extracts.save(job)
        changes.recordKnowledge([job.name])
        // 这一件拆完了、停下了、要等：没有别的在拆，沉淀那边就能写正文了
        if was, !job.active { settleBell.ring() }
        return job
    }

    /// 问完一个方向：花了的记在这一件上，也记进账本。问的这会儿收藏彻底删了、这一件没了，账照记
    func extractSpent(_ id: Int64, _ spent: ExtractSpent, model: String) throws {
        guard spent.asks > 0 else { return }
        try database.together {
            try knowledgeSpent(spent, .split, model: model)
            try changeExtract(id) { $0.report.add(spent) }
        }
    }

    /// 重来：排到最后
    func requeueExtract(_ id: Int64, _ change: @Sendable (inout ExtractRecords.Job) -> Void) throws {
        guard var job = try database.extracts.job(id) else { return }
        change(&job)
        try database.extracts.requeue(&job, at: now())
        changes.recordKnowledge([job.name])
    }

    func resumeExtracts() throws { try database.extracts.resume() }

    private static let extractStopped = "knowledge.extract.stopped"

    /// 整队停在这里的原因（要用户去改：没选模型、密钥不对、余额不足）；没停是 nil
    func extractStopped() throws -> String? {
        let why = try database.setting(Self.extractStopped)
        return why?.isEmpty == false ? why : nil
    }

    func setExtractStopped(_ why: String?) throws {
        guard try extractStopped() != why else { return }
        try database.setSetting(Self.extractStopped, why ?? "")
        changes.recordKnowledge(try database.extracts.open().map(\.name))
        if why != nil { settleBell.ring() }
    }

    /// 一个拆解方向拆的时候要的几样；删掉了是 nil
    func extractDirection(_ id: String) throws -> (name: String, settles: Bool, onTree: Bool, version: String)? {
        try knowledge.directions.file(id).map { ($0.name, $0.settles, $0.onTree, $0.version) }
    }
}
