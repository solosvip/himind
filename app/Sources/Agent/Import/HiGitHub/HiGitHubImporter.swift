import Foundation
import Shared

// 从 HiGitHub 导入（GitHub这条线第 06 张；路和回话在 Shared 的 HiGitHubAPI，文件怎么读在 HiGitHubExport，一个个怎么收在 Library+HiGitHub）。
// 看一眼只数、不动；开始以后从旧到新一个个收，每收一个记下收到第几个（核心库的 settings）：后台中途停了，再开从那里接着，不漏不重复。
// 都收完了叫 GitHubCollector 去补说明书。文件只读；收到一半文件不见了就停住说明白，再选一次同一份接着。
actor HiGitHubImporter {
    typealias API = HiGitHubAPI

    struct Record: Codable, Equatable {
        var path: String
        var archived: Bool
        /// 哪一份导出：换了一份从头来
        var exportedAt: Date?
        var phase = API.State.Phase.running
        var total: Int
        var done = 0
        var added = 0
        var had = 0
        var unreadable = 0
        var message: String?
    }

    let library: Library
    let downloads: Downloads
    let collector: GitHubCollector
    /// 每收一个叫一下（检查用：在这里把它停掉，就和导到一半后台被关掉一样）
    private let checkpoint: @Sendable (Record) async -> Void
    private var record: Record?
    private var loaded = false
    private var job: Task<Void, Never>?

    init(library: Library, downloads: Downloads, collector: GitHubCollector, checkpoint: @escaping @Sendable (Record) async -> Void = { _ in }) {
        self.library = library
        self.downloads = downloads
        self.collector = collector
        self.checkpoint = checkpoint
    }

    func state() async throws -> API.State {
        let counts = try await library.readmeCounts(), paused = try await library.readmesPaused()
        // 自己停着的只在还有得取时说
        let pause = counts.left > 0 && !paused ? await collector.pause() : nil
        var state = API.State(left: counts.left, missing: counts.missing, paused: paused, held: pause?.why, until: pause?.until)
        guard let record = try await current() else { return state }
        (state.phase, state.total, state.done, state.added) = (record.phase, record.total, record.done, record.added)
        (state.had, state.unreadable, state.message) = (record.had, record.unreadable, record.message)
        return state
    }

    func look(path: String) async throws -> API.Look {
        let export = try Self.read(path)
        let known = try await library.knownProjects(export.projects.map(\.id))
        func tally(_ projects: [HiGitHubExport.Project]) -> API.Tally {
            .init(total: projects.count, had: projects.count { known.contains($0.id) }, intros: projects.count { $0.intro != nil },
                  covers: projects.count { $0.cover != nil })
        }
        let categories = try await library.plannedCategories(Self.categories(of: export, archived: false))
        return API.Look(path: path, exportedAt: export.exportedAt, active: tally(export.projects(archived: false)),
                        archived: tally(export.projects.filter(\.archived)),
                        matched: categories.matched, fresh: categories.fresh, unreadable: export.unreadable)
    }

    /// 上回停在半路的同一份接着来，别的从头
    func start(path: String, archived: Bool) async throws -> API.State {
        if try await current()?.phase == .running { throw Rejection(status: 409, message: "导入正在进行") }
        let export = try Self.read(path)
        var next = Record(path: path, archived: archived, exportedAt: export.exportedAt, total: export.projects(archived: archived).count,
                          unreadable: export.unreadable)
        if let record, record.phase == .failed, record.archived == archived, record.exportedAt == export.exportedAt, record.total == next.total {
            (next.done, next.added, next.had) = (record.done, record.added, record.had)
        }
        try await save(next)
        launch(export)
        return try await state()
    }

    func readmes(_ action: API.Readmes.Action) async throws -> API.State {
        switch action {
        case .pause: try await library.pauseReadmes(true)
        case .resume:
            try await library.pauseReadmes(false)
            await collector.retry()
        case .retry:
            try await library.retryReadmes()
            await collector.retry()
        }
        return try await state()
    }

    /// 后台开起来时：上回没导完的接着导
    func resume() async {
        guard let record = try? await current(), record.phase == .running else { return }
        do { launch(try Self.read(record.path)) } catch { await halt((error as? Rejection)?.message ?? "\(error)") }
    }

    func stop() async {
        cancel()
        await job?.value
    }

    /// 收完手上这一个就停，不等它（检查用：在 checkpoint 里叫）
    func cancel() { job?.cancel() }

    /// 等手上这一轮导完（检查用）
    func finished() async { await job?.value }

    private static func read(_ path: String) throws -> HiGitHubExport {
        do { return try HiGitHubExport(path: path) } catch { throw Rejection.badRequest(error.message) }
    }

    /// 要对的分类：开着的，加上关了、里面还有项目要导的
    private static func categories(of export: HiGitHubExport, archived: Bool) -> [HiGitHubExport.Category] {
        let used = Set(export.projects(archived: archived).compactMap(\.category))
        return export.categories.filter { $0.enabled || used.contains($0.id) }
    }

    private func current() async throws -> Record? {
        if !loaded {
            record = try await library.higithubRecord().flatMap { try? JSONDecoder().decode(Record.self, from: Data($0.utf8)) }
            loaded = true
        }
        return record
    }

    private func save(_ next: Record) async throws {
        record = next
        try await library.setHigithubRecord(String(decoding: try JSONEncoder().encode(next), as: UTF8.self))
    }

    private func halt(_ why: String) async {
        guard var next = record else { return }
        next.phase = .failed
        next.message = why
        do { try await save(next) } catch { AgentLog.write("从 HiGitHub 导入停住了，没记上：\(error)") }
    }

    private func launch(_ export: HiGitHubExport) {
        job = Task { await self.run(export) }
    }

    private func run(_ export: HiGitHubExport) async {
        guard var next = record else { return }
        do {
            let projects = export.projects(archived: next.archived)
            try await library.matchTags(export.tags)
            let categories = try await library.matchCategories(Self.categories(of: export, archived: next.archived))
            for project in projects.dropFirst(next.done) {
                if Task.isCancelled { return }
                if try await library.collectMoved(project, categories: categories) { next.added += 1 } else { next.had += 1 }
                next.done += 1
                try await save(next)
                if next.done.isMultiple(of: Self.batch) { await downloads.kick() }
                await checkpoint(next)
            }
            // 搬来的都是老的，不算刚收进来的
            try await library.shelveProjects()
            next.phase = .done
            try await save(next)
            await downloads.kick()
            await collector.wake()
        } catch {
            AgentLog.write("从 HiGitHub 导入停住了：\(error)")
            await halt((error as? Rejection)?.message ?? "保存时出错，详细信息已记录在后台日志中")
        }
    }

    /// 收几个叫下载队伍动一下：封面、头像不用等都收完
    private static let batch = 20
}
