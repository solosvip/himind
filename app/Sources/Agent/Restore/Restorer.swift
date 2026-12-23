import Foundation
import Shared

// 从备份还原（第 1 段第 30 张工单；规格用户故事 82～84，施工地图「restic 和 rclone 怎么装进 himind」的分层还原）。
// 只往空的资料库里还原（换新 Mac 时用；不空的说为什么）。三步：
// ① 拿回数据库：restic 把备份里 .备份快照/ 的数据库下到 数据库/.还原暂存/，记下「等重开」，叫后台重开（正式版退出、系统马上拉起；检查里换成记一下）；
//    重开时打开资料库之前换上（RestoreRecord.swapIfPending），列表、设置、分类、备份目的地马上都在。
// ② 下收藏里的文件：照核心库按保存时间从新到旧，一批 batch 个文件夹交给 restic（--overwrite if-changed：下完整的跳过，断了重跑这一批只补没下完的；
//    --verify：下完读回来核对）。每批做完记下游标；断了隔 retry 自己再试，后台重开了接着；能暂停（叫 restic 停下）。
//    点开还没下到的那一条（hurry）另起一次只下它：restic 还原只加共享锁，两个一起跑不打架（2026-11-20 实测）。
// ③ 收尾：整份再过一遍（补上收藏以外的文件），再照 restic ls 逐个看文件在不在、大小对不对（RestoreCheck：边读边比，整份清单不进内存）；
//    核心库写着存好了、硬盘上没有的改成从原网站看（RestoreSettle）。
// 备份密码进钥匙串（和设备份密码同一处，还原完接着备份用它）；服务器、对象存储的账号进钥匙串的 account 那一条，拿回数据库以后存到对得上的那个备份目的地名下，还原完删掉。
actor Restorer {
    static let batch = 200
    static let retryAfter: Duration = .seconds(30)
    /// 还原期间服务器、对象存储的账号在钥匙串里叫什么（和备份密码同一组）
    static let account = "restore"
    /// 点开一条等它下来最多等多久
    static let hurryAtMost: Duration = .seconds(20)

    let library: Library
    let backups: Backups
    private let restart: @Sendable () -> Void
    private let retry: Duration
    private var record: RestoreRecord?
    private var job: Task<Void, Never>?
    /// 拿回数据库时下到几成
    private var fraction: Double?
    /// 正在单独下的文件夹（点开的那几条）
    private var hurried: Set<String> = []

    /// restart：数据库拿回来了，叫后台重开（正式版退出进程，系统照 KeepAlive 马上再开起来）
    init(library: Library, backups: Backups, restart: @escaping @Sendable () -> Void, retry: Duration = Restorer.retryAfter) {
        self.library = library
        self.backups = backups
        self.restart = restart
        self.retry = retry
        record = RestoreRecord.read(library.root)
    }

    private var root: URL { library.root }

    func state() async throws -> RestoreAPI.Restore {
        guard let record else { return .init(phase: .idle, blocked: try await blocked()) }
        let canStartAgain = record.phase == .failed || record.phase == .done
        return .init(phase: record.phase, blocked: canStartAgain ? try await blocked() : nil, snapshotTime: record.snapshotTime, done: record.done,
                     total: record.total, paused: record.paused, message: record.message, mismatched: record.mismatched,
                     fraction: record.phase == .database ? fraction : nil)
    }

    /// 不能还原时说为什么：资料库里已经有收藏（还原会把它们换掉）
    private func blocked() async throws -> String? {
        let count = try await library.restoreItemCount()
        return count == 0 ? nil : "资料库中已有 \(count) 条收藏。从备份还原仅适用于空资料库（如更换 Mac 时）"
    }

    /// 找一找：那里有没有 himind 的备份、密码对不对、最近一份是什么时候的；有几个资料库的连各是哪台 Mac 的一起回（RestoreMacs）
    func check(_ fields: [String: JSONValue], password: String) async throws -> RestoreAPI.Checked {
        do {
            let found = try await backups.libraries(try await backups.restoreSource(fields), password: password)
            guard let newest = found.first else { return .init(ok: false, message: "此处有一份备份，但其中尚无内容") }
            return .init(ok: true, time: newest.time, files: newest.files, bytes: newest.bytes, macs: found.count > 1 ? found : nil)
        } catch let invalid as BackupRemote.Invalid {
            return .init(ok: false, message: invalid.message, field: invalid.field)
        }
    }

    /// 开始还原：先拿回数据库
    func start(_ fields: [String: JSONValue], password: String) async throws -> RestoreAPI.Restore {
        if let record, record.phase != .failed, record.phase != .done { throw Rejection(status: 409, message: "正在还原") }
        if let reason = try await blocked() { throw Rejection(status: 409, message: reason) }
        let source: RestoreSource, newest: BackupAPI.Version
        do {
            source = try await backups.restoreSource(fields)
            newest = try await backups.latest(source, password: password, library: fields[RestoreAPI.library]?.string)
        } catch let invalid as BackupRemote.Invalid {
            throw Rejection.badRequest(invalid.message)
        }
        do {
            try backups.secrets.setKey(password, for: Backups.account)
            if source.place != nil { try backups.secrets.setKey(try BackupRemote.encode(source.account), for: Self.account) }
        } catch {
            throw Rejection(status: 500, message: "未能将密码储存到钥匙串：\(error)")
        }
        record = RestoreRecord(phase: .database, source: source.record, snapshot: newest.id, snapshotTime: newest.time)
        try record?.write(root)
        fraction = 0
        job = Task { await self.fetchDatabase() }
        return try await state()
    }

    /// 暂停、接着（只在下文件、核对的时候）
    func setPaused(_ paused: Bool) async throws -> RestoreAPI.Restore {
        guard let phase = record?.phase, phase == .files || phase == .verify else {
            throw Rejection(status: 409, message: record?.phase == .database ? "正在还原数据库，请在完成后再暂停" : "当前没有正在进行的还原")
        }
        try update { $0.paused = paused }
        if paused {
            job?.cancel()
            job = nil
        } else if job == nil {
            job = Task { await self.run() }
        }
        return try await state()
    }

    /// 后台开起来时：上回没做完、没暂停的接着做
    func resume() {
        guard job == nil, let record, !record.paused else { return }
        switch record.phase {
        case .database: job = Task { await self.fetchDatabase() }
        case .files, .verify: job = Task { await self.run() }
        default: break
        }
    }

    func stop() {
        job?.cancel()
    }

    /// 等这一步做完（检查用）
    func finish() async {
        await job?.value
    }

    /// 点开一条：还原还在下、它的文件夹还没下来，就另起一次只下它，等它下来（最多 hurryAtMost）。等完了还没下来回 true
    func hurry(_ item: Int64) async -> Bool {
        guard let phase = record?.phase, phase == .files || phase == .verify, let folder = try? await library.folder(of: item) else { return false }
        let raw = root.appending(path: folder).appending(path: Library.rawDataFile)
        if FileManager.default.fileExists(atPath: raw.path) { return false }
        if !hurried.contains(folder) {
            hurried.insert(folder)
            Task { await self.fetch(folder) }
        }
        let deadline = ContinuousClock.now + Self.hurryAtMost
        while hurried.contains(folder), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(100))
        }
        return !FileManager.default.fileExists(atPath: raw.path)
    }

    // MARK: 三步

    private func fetchDatabase() async {
        guard let record else { return }
        let staging = root.appending(path: Library.Area.database.rawValue).appending(path: RestoreRecord.staging, directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: staging)
        do {
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            let (source, password) = try await opened(record)
            let only = ["restore", record.snapshot, "--target", staging.path, "--include", "/" + Library.backupSnapshot]
            let finished = try await backups.restic.runPastStaleLock(only, target: source.target, password: password, onlyReading: true, progress: { line in
                Task { await self.progressed(line) }
            })
            if Task.isCancelled { return }
            guard finished.code == 0 else { throw Rejection.badRequest("未能还原数据库：\(Self.explain(finished, source))") }
            let core = staging.appending(path: Library.backupSnapshot).appending(path: CoreDatabase.fileName)
            guard FileManager.default.fileExists(atPath: core.path) else { throw Rejection.badRequest("此备份中没有数据库，请选择其他备份后重试") }
            try update {
                $0.phase = .restart
                $0.message = nil
            }
            AgentLog.write("从备份还原：数据库拿回来了，后台重开换上")
            restart()
        } catch {
            if Task.isCancelled { return }
            try? FileManager.default.removeItem(at: staging)
            try? update {
                $0.phase = .failed
                $0.message = (error as? Rejection)?.message ?? "\(error)"
            }
        }
    }

    private func progressed(_ line: Restic.Line) {
        if line.messageType == "status", let done = line.percentDone { fraction = min(max(done, 0), 1) }
    }

    /// 第二、三步：一批批下收藏里的文件，下完整份过一遍、逐个核对。断了说为什么，隔 retry 再试
    private func run() async {
        while !Task.isCancelled, let record, !record.paused {
            do {
                let (source, password) = try await opened(record)
                if !record.linked {
                    // 还原来的数据库是旧 Mac 备份前拍的：每个备份位置改成看到还原这一刻为止，旧 Mac 之后还在写才问它还用不用（备份整理第 02 张）
                    try await library.seeEveryBackup()
                    try await link(record.source, account: source.account)
                    try update { $0.linked = true }
                }
                switch record.phase {
                case .files: try await nextBatch(record, source, password)
                case .verify:
                    try await verify(record, source, password)
                    return
                default: return
                }
            } catch {
                if Task.isCancelled { return }
                try? update { $0.message = (error as? Rejection)?.message ?? "\(error)" }
                try? await Task.sleep(for: retry)
            }
        }
    }

    private func nextBatch(_ record: RestoreRecord, _ source: RestoreSource, _ password: String) async throws {
        if record.total == 0, record.cursor == nil {
            let total = try await library.restoreTotal(notAfter: record.snapshotTime)
            try update { $0.total = total }
        }
        let batch = try await library.restoreBatch(after: record.cursor.map { ($0.savedAt, $0.id) }, notAfter: record.snapshotTime, limit: Self.batch)
        guard let last = batch.last else {
            try update { $0.phase = .verify }
            return
        }
        let includes = batch.flatMap { ["--include", Self.pattern($0.folder)] }
        let finished = try await restore(record, source, password, ["--overwrite", "if-changed", "--verify"] + includes)
        if Task.isCancelled { return }
        guard finished.code == 0 else { throw Rejection.badRequest(Self.explain(finished, source)) }
        try update {
            $0.cursor = .init(savedAt: last.savedAt, id: last.id)
            $0.done = min($0.done + batch.count, max($0.total, $0.done + batch.count))
            $0.message = nil
        }
    }

    private func verify(_ record: RestoreRecord, _ source: RestoreSource, _ password: String) async throws {
        let finished = try await restore(record, source, password, ["--overwrite", "if-changed", "--verify", "--exclude", "/" + Library.backupSnapshot])
        if Task.isCancelled { return }
        guard finished.code == 0 else { throw Rejection.badRequest(Self.explain(finished, source)) }
        // 整份清单边读边比（RestoreCheck），不留在内存里（第 44 张）
        let check = RestoreCheck(root: root)
        let listed = try await backups.restic.runPastStaleLock(["ls", record.snapshot], target: source.target, password: password, onlyReading: true,
                                                               each: { check.add($0) })
        if Task.isCancelled { return }
        guard listed.code == 0 else { throw Rejection.badRequest(Self.explain(listed, source)) }
        let unloaded = try await RestoreSettle(library: library).run()
        try update {
            $0.phase = .done
            $0.mismatched = check.count
            $0.message = check.message
        }
        try? backups.secrets.removeKey(for: Self.account)
        try? FileManager.default.removeItem(at: root.appending(path: Library.Area.database.rawValue).appending(path: RestoreRecord.before))
        AgentLog.write("从备份还原：做完了，对不上 \(check.count) 个，备份里没有、改成从原网站看的 \(unloaded) 个")
    }

    /// 单独下一个文件夹（点开的那一条）
    private func fetch(_ folder: String) async {
        defer { hurried.remove(folder) }
        guard let record, let (source, password) = try? await opened(record) else { return }
        _ = try? await restore(record, source, password, ["--overwrite", "if-changed", "--include", Self.pattern(folder)])
    }

    // MARK: 零件

    private func restore(_ record: RestoreRecord, _ source: RestoreSource, _ password: String, _ extra: [String]) async throws -> Restic.Finished {
        try await backups.restic.runPastStaleLock(["restore", record.snapshot, "--target", root.path] + extra, target: source.target, password: password,
                                                  onlyReading: true)
    }

    /// 记下的备份在哪 + 钥匙串里的备份密码
    private func opened(_ record: RestoreRecord) async throws -> (RestoreSource, String) {
        let source = try await backups.restoreSource(record.source)
        guard let password = try backups.secrets.key(for: Backups.account) else {
            throw Rejection.badRequest("钥匙串中没有备份密码，请重新点「从备份还原」")
        }
        return (source, password)
    }

    /// 拿回来的备份目的地里，和用来还原的是同一个地方的：服务器、对象存储的账号存到它名下（换了 Mac，钥匙串里原来没有），接着往那里备份
    private func link(_ source: RestoreRecord.Source, account: BackupRemote.Account) async throws {
        guard source.kind != .folder, account != BackupRemote.Account() else { return }
        for destination in try await library.backupDestinations() where destination.kind == source.kind && destination.location == source.location {
            try backups.secrets.setKey(try BackupRemote.encode(account), for: BackupRemote.account(for: destination.id))
        }
    }

    private func update(_ change: (inout RestoreRecord) -> Void) throws {
        guard var record else { return }
        change(&record)
        self.record = record
        try record.write(root)
    }

    /// restic 的还原写法：从备份的最外层算起的完整路径，* ? [ ] \ 照字面算
    static func pattern(_ folder: String) -> String {
        Backups.pattern(URL(filePath: "/" + folder))
    }

    static func explain(_ finished: Restic.Finished, _ source: RestoreSource) -> String {
        if let place = source.place { return BackupRemote.explain(finished.complaints.joined(separator: "\n"), place).message }
        if !Backups.reachable(source.record.location) { return "找不到 \(source.record.location)：外接硬盘未连接，连接后将继续下载" }
        return finished.said.isEmpty ? "restic 退出码 \(finished.code)" : finished.said
    }
}
