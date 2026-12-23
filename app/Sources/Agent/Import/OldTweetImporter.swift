import Foundation
import Shared

// 导入旧推文数据库（第 1 段第 35 张工单，规格「迁移」；路和回话在 Shared 的 ImportAPI）。
// 一个对话导成一条收藏：拼成和插件一样的一次收件，交给 X 的采集适配器和 Library.collect（一样的文件夹名、内容.md、图片排队下载），
// 收藏时间照旧库里第一次抓到的时间；himind 里已经有这个对话的不动。一批 batch 个对话，每批做完记下导到哪了（核心库的 settings），
// 再叫下载工人来下这一批的图片；暂停、后台重开都从记下的地方接着，导过的不会再导一遍。旧库只读（OldTweetDatabase）。
actor OldTweetImporter {
    static let batch = 200

    /// 记在核心库里的进度：网页看到的那些，加上导到哪个对话了
    struct Record: Codable, Equatable {
        var state: ImportAPI.State
        /// 导完的最后一个对话的编号；没导过是空的
        var cursor: String
    }

    let library: Library
    let downloads: Downloads
    /// 导完以后，导的时候只记了地址的头像交给慢慢下的队伍补（媒体下载第 02 张）
    let slow: SlowDownloads
    private let batch: Int
    /// 每批记下进度以后叫一下（检查用：在这里把它停掉，就和导到一半后台被关掉一样）
    private let checkpoint: @Sendable (ImportAPI.State) async -> Void
    private var record: Record?
    private var loaded = false
    private var job: Task<Void, Never>?

    init(library: Library, downloads: Downloads, slow: SlowDownloads, batch: Int = OldTweetImporter.batch,
         checkpoint: @escaping @Sendable (ImportAPI.State) async -> Void = { _ in }) {
        self.library = library
        self.downloads = downloads
        self.slow = slow
        self.batch = batch
        self.checkpoint = checkpoint
    }

    func state() async throws -> ImportAPI.State {
        try await current()?.state ?? ImportAPI.State(phase: .idle)
    }

    /// 开始导入 path 那个文件：先看它是不是旧推文数据库。导过同一个文件的从上次导到的地方接着；换了文件从头来
    func start(path: String) async throws -> ImportAPI.State {
        if try await current()?.state.phase == .running { throw Rejection(status: 409, message: "已有导入正在进行") }
        let total: Int
        do {
            total = try OldTweetDatabase(path: path).conversationCount()
        } catch let wrong as OldTweetDatabase.NotOldDatabase {
            throw Rejection.badRequest(wrong.description)
        }
        var next = record?.state.path == path ? record! : Record(state: ImportAPI.State(phase: .running, path: path), cursor: "")
        next.state.phase = .running
        next.state.total = total
        next.state.paused = false
        next.state.message = nil
        try await save(next)
        launch()
        return next.state
    }

    /// 暂停、接着。暂停时导完手上这一条就停（记下导到哪了）
    func setPaused(_ paused: Bool) async throws -> ImportAPI.State {
        guard var next = try await current(), next.state.phase == .running else { throw Rejection(status: 409, message: "当前没有正在进行的导入") }
        next.state.paused = paused
        try await save(next)
        if paused { job?.cancel() } else { launch() }
        return next.state
    }

    /// 后台开起来时：上回没导完、没暂停的接着导
    func resume() async {
        guard let record = try? await current(), record.state.phase == .running, !record.state.paused else { return }
        launch()
    }

    func stop() {
        job?.cancel()
    }

    /// 等手上这一轮导完、停下（检查用）
    func finished() async {
        await job?.value
    }

    private func current() async throws -> Record? {
        if !loaded {
            record = try await library.importRecord().flatMap { try? JSONDecoder().decode(Record.self, from: Data($0.utf8)) }
            loaded = true
        }
        return record
    }

    private func save(_ next: Record) async throws {
        record = next
        try await persist()
    }

    private func persist() async throws {
        guard let record else { return }
        try await library.setImportRecord(String(decoding: try JSONEncoder().encode(record), as: UTF8.self))
    }

    /// 上一轮停下（暂停时它还在导手上那一条）再开新的一轮，两轮不会同时导
    private func launch() {
        let previous = job
        previous?.cancel()
        job = Task {
            await previous?.value
            await self.run()
        }
    }

    /// 进度直接记在 record 上（不另拿一份）：导的时候点了暂停，暂停那一下改的不会被这里盖回去
    private func run() async {
        guard let path = record?.state.path, record?.state.phase == .running, record?.state.paused == false else { return }
        do {
            let old = try OldTweetDatabase(path: path)
            let total = try old.conversationCount()
            let left = try old.conversationCount(after: record?.cursor ?? "")
            record?.state.total = total
            record?.state.done = total - left
            try await persist()
            while !Task.isCancelled, let cursor = record?.cursor {
                let conversations = try old.conversations(after: cursor, limit: batch)
                if conversations.isEmpty {
                    record?.state.phase = .done
                    break
                }
                for conversation in conversations {
                    if Task.isCancelled { break }
                    let outcome = try await add(conversation)
                    switch outcome {
                    case .added: record?.state.added += 1
                    case .existing: record?.state.existing += 1
                    case .unreadable: record?.state.unreadable += 1
                    }
                    record?.cursor = conversation.key
                    record?.state.done += 1
                }
                try await persist()
                await downloads.kick()
                if let state = record?.state { await checkpoint(state) }
            }
            try await persist()
            if record?.state.phase == .done {
                try await library.queueImportedAvatars()
                await slow.kick()
            }
        } catch {
            AgentLog.write("导入旧推文停住了：\(error)")
            record?.state.phase = .failed
            record?.state.message = (error as? OldTweetDatabase.NotOldDatabase)?.description ?? "导入时出错：\(error)"  // 网页的标题写着「导入中断」
            try? await persist()
        }
    }

    enum Outcome { case added, existing, unreadable }

    /// 导一个对话。原始数据读不懂（编号、作者、发布时间都读不出）算 unreadable；写资料库出错往上报，停在这个对话前面，下回接着
    private func add(_ conversation: OldTweetDatabase.Conversation) async throws -> Outcome {
        guard let (capture, saved) = Self.capture(conversation) else { return .unreadable }
        let status = try await library.collect(capture, imported: saved)
        return status == .accepted ? .added : .existing
    }

    /// 拼成和插件一样的一次收件：第一条是对话的编号那条；它不在旧库里时用读得懂的里面最早的那条。
    /// 收藏时间是这个对话里最早抓到的那一条的时间（读不出时间就用发布时间）
    static func capture(_ conversation: OldTweetDatabase.Conversation) -> (Capture, Date)? {
        let tweets = conversation.rows.compactMap { row in
            (try? JSONValue.parse(Data(row.raw.utf8))).flatMap(OldTweetFormat.tweet)
        }
        let ids = tweets.compactMap { XTweet($0)?.id }
        guard let earliest = ids.min(by: XTweet.precedes) else { return nil }
        let rootId = ids.contains(conversation.key) ? conversation.key : earliest
        let fetched = conversation.rows.compactMap(\.fetchedAt).compactMap { text in OldTweetFormat.date(text).map { (text, $0) } }
        let first = fetched.min { $0.1 < $1.1 }
        let request = CollectRequest(kind: .tweet, rootId: rootId, capturedAt: first?.0 ?? "",
                                     raw: .object(["conversation_id": .string(conversation.key), "tweets": .array(tweets)]))
        guard let capture = try? XConversation.capture(request) else { return nil }
        return (capture, first?.1 ?? capture.published)
    }
}
