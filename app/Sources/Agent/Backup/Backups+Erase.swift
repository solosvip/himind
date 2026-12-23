import Foundation
import Shared

// 从备份删除（备份整理第 06 张，docs/adr/0014）：「整理备份」里选了删除、过了 7 天（或者点了立即删除）的，从全部旧版本里去掉，再清掉没人用的数据。
// 只在一回备份里做：先恢复、再备份、最后删除，这个位置这一回备份成了、比完差异了才删，前面没成就不删，过 retryErase 再来。
// 算哪几份里去掉哪些在 BackupErase，哪些到期限了、对得上在 EraseRecords。先改普通的几份、最后改留存版本：半路停下（退后台、断电、拔硬盘），
// 留存版本里那份还在，改主意也取得回来；改留存版本以前记一笔（erasing），从那以后撤不了，再开接着删完。
// 有没有真删掉不只看 restic 报的成败：存储桶、硬盘不让删时它清数据照样报成功，所以另看它有没有说删不掉，再列一遍核对要删的真没有了。
extension Backups {
    /// 没删成，隔多久再来（每回都要先备份，不能太勤）
    static let retryErase: TimeInterval = 3600

    /// 正在删哪些：choosing 是正在挑，挑好以前不记新的决定
    enum Erasing: Equatable {
        case choosing
        case folders(Set<String>)
    }

    /// 立即删除：不等期限
    func eraseNow(_ folders: [String]) async throws -> BackupAPI.Backup {
        try await library.eraseNow(folders)
        erasePauses = [:]
        _ = try await continueTidy(asked: true)
        return try await state()
    }

    /// 记决定：正在挑的等它挑完再记；正在删的这几条不许改
    func deciding(_ folders: [String], _ record: () async throws -> Void) async throws {
        while erasing == .choosing { try await Task.sleep(for: .milliseconds(20)) }
        if case .folders(let busy) = erasing, folders.contains(where: busy.contains) {
            throw Rejection(status: 409, message: "此收藏正在从备份删除，请在删除完成后再试")
        }
        recordingDecisions += 1
        defer { recordingDecisions -= 1 }
        try await record()
    }

    /// 有到了期限的、它在的位置连着：备份一回，备份完接着删。不是用户刚点的，照「仅在连接电源时备份」来
    func continueErase(asked: Bool) async throws -> Bool {
        let due = try await library.eraseDue(), now = library.now()
        erasePauses = erasePauses.filter { due.contains($0.key) }
        let here = try await library.backupDestinations().filter { one in due.contains(one.id) && Self.reachable(one) && erasePauses[one.id].map { $0.until <= now } ?? true }
        guard !here.isEmpty else { return false }
        if !asked, !machine().onPower, try await library.backupSchedule().onlyOnPower { return false }
        if let why = try await library.eraseBlocked() {
            for one in here { pause(one, why) }
            return false
        }
        guard !busy else { return false }
        _ = try await start(only: Set(here.map(\.id)))
        return true
    }

    /// 备份完这个位置、比完差异以后：到了期限的从这里删掉（compared 是 nil：没比成，不删；held 是这一回不删的原因，另一台 Mac 也在写）
    func erase(_ destination: BackupRecords.Destination, password: String, _ backup: BackupAPI.Result, compared: Compared?, held: String? = nil) async {
        erasing = .choosing
        defer { erasing = nil }
        // 正在记决定的先记完，再挑：挑好以后改的主意这一回来不及了，要当场说不行
        while recordingDecisions > 0 { await Task.yield() }
        do {
            let work = try await library.eraseWork(destination.id)
            erasing = .folders(Set(work.targets.map(\.folder)))
            guard !work.targets.isEmpty else {
                erasePauses[destination.id] = nil
                return
            }
            // 没连上的等连上，不是没做成
            guard Self.reachable(destination) else { return }
            guard backup == .ok else { throw Failed(backup == .partial ? "备份时有文件未能读取，暂不从备份删除" : "备份未成功，暂不从备份删除") }
            if let held { throw Failed(held) }
            guard let compared else { throw Failed("未能比较备份与本机，暂不从备份删除") }
            if let blocked = work.blocked { throw Failed(blocked) }
            try await erase(work, destination, password: password, listed: compared.snapshots)
            erasePauses[destination.id] = nil
        } catch {
            if Task.isCancelled { return }
            let why = (error as? Failed)?.description ?? "\(error)"
            pause(destination, why)
            AgentLog.write("「\(destination.name)」没从备份删成，过一会儿再来：\(why)")
        }
    }

    private func pause(_ destination: BackupRecords.Destination, _ why: String) {
        erasePauses[destination.id] = (library.now().addingTimeInterval(Self.retryErase), "「\(destination.name)」：\(why)")
    }

    /// listed：比差异时列的、之后没改过的那份，不再列一回；核对时照旧另列（改写以后编号全变了，而且那是删对没删错的保险）
    private func erase(_ work: EraseRecords.Work, _ destination: BackupRecords.Destination, password: String, listed: [Restic.Snapshot]?) async throws {
        mark(BackupAPI.Running(phase: .erase, destination: destination.id))
        let target: Restic.Target, place: BackupRemote.Place?
        switch await self.target(of: destination) {
        case .failure(let invalid): throw Failed(invalid.message)
        case .success(let found): (target, place) = found
        }
        var all: [Restic.Snapshot]
        if let listed { all = listed } else { all = try await snapshots(target, password: password) }
        let half = BackupErase.half(all).map(\.id)
        if !half.isEmpty {
            try await must(["forget"] + half, target, place, password: password)
            all.removeAll { half.contains($0.id) }
        }
        // 拖进来的文件另认是哪几份；认不准的这一回整条不删，别的照删，删完说出来
        let dragged = try await draggedCopies(work.dragged, in: all, target, password: password)
        let targets = work.targets.filter { !dragged.unknown.contains($0.folder) }
        let unsure: Failed? = dragged.unknown.isEmpty ? nil : Failed("有 \(dragged.unknown.count) 条收藏无法确认备份中的同名文件，暂不从备份删除")
        if targets.isEmpty, let unsure { throw unsure }
        let before = await size(target, password: password)
        let steps = BackupErase.steps(targets, spared: work.spared, whole: work.whole, only: dragged.mine, snapshots: all)
        let total = max(steps.reduce(0) { $0 + $1.snapshots.count }, 1), ids = targets.map(\.id)
        var done = 0
        for kept in [false, true] {
            if kept { try await library.eraseBegan(ids, destination: destination.id) }
            for step in steps {
                let some = step.snapshots.filter { $0.isKept == kept }
                guard !some.isEmpty else { continue }
                try await rewrite(some, without: step.paths, target, place, password: password) { [done] seen in
                    BackupAPI.Running(phase: .erase, destination: destination.id, fraction: Double(min(done + seen, total)) / Double(total))
                }
                done += some.count
            }
        }
        mark(BackupAPI.Running(phase: .erase, destination: destination.id, fraction: 1))
        let checked = try await verify(targets, target, password: password)
        try await must(["prune", "--max-unused", "0"], target, place, password: password)
        let after = await size(target, password: password)
        let freed = before.flatMap { before in after.map { max(before - $0, 0) } }
        try await library.erased(ids, destination: destination.id, bytes: freed)
        AgentLog.write("「\(destination.name)」从备份删除了 \(ids.count) 个文件")
        // 里面已经没人要的留存版本顺手去掉（核对时列的那份接着用：prune 只清数据，不动旧版本列表）；没去成的下回清旧版本时再去
        try? await forgetUnwantedKept(destination, target, password: password, listed: checked)
        if let unsure { throw unsure }
    }

    /// 这几份里去掉这几处：新的写好了才去掉旧的，时间、标签照旧
    private func rewrite(_ snapshots: [Restic.Snapshot], without paths: [String], _ target: Restic.Target, _ place: BackupRemote.Place?, password: String,
                         _ progress: @escaping @Sendable (Int) -> BackupAPI.Running) async throws {
        let list = library.folder(.cache).appending(path: "从备份删除-\(UUID().uuidString).txt")
        try Self.patterns(paths).write(to: list, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: list) }
        let seen = Counter()
        try await must(["rewrite", "--forget", "--exclude-file", list.path] + snapshots.map(\.id), target, place, password: password) { line in
            guard line.hasPrefix("snapshot ") else { return }
            let count = seen.next()
            Task { await self.erased(progress(count - 1)) }
        }
    }

    /// 删到几成：晚到的不算（已经在做别的、做完了）
    private func erased(_ now: BackupAPI.Running) {
        if phase == .erase { mark(now) }
    }

    /// 跑一步，没成、说了删不掉的都算没成
    private func must(_ arguments: [String], _ target: Restic.Target, _ place: BackupRemote.Place?, password: String, each: (@Sendable (String) -> Void)? = nil) async throws {
        try Task.checkCancellation()
        let finished = try await restic.run(arguments, target: target, password: password, each: each)
        try Task.checkCancellation()
        let said = finished.complaints.joined(separator: "\n")
        if said.contains("unable to remove") || said.contains(#/Remove\(<[^>]+>\) failed/#) { throw Failed("此位置不允许删除文件，可能已开启防删除保护") }
        guard finished.code != 0 else { return }
        if finished.code == Restic.Code.locked { throw Failed("此位置正被其他程序使用，稍后将再次尝试") }
        if let place { throw Failed(BackupRemote.explain(said, place).message) }
        throw Failed(finished.said.isEmpty ? "restic 退出码 \(finished.code)" : finished.said)
    }

    /// 要删的真没有了：它最后在的那一份（普通的、留存的）列出来看一遍。文件名写法不一样、没认上的，在这里拦住，不能当成删了。整条收藏看文件夹里还有没有文件。
    /// 回这时列出来的全部旧版本
    private func verify(_ targets: [BackupErase.Target], _ target: Restic.Target, password: String) async throws -> [Restic.Snapshot] {
        struct Node: Decodable { var type: String?, path: String? }
        let all = try await snapshots(target, password: password)
        for (time, some) in Dictionary(grouping: targets, by: \.time) {
            let wanted = Set(some.map(\.path)), folders = some.filter(\.whole).map { $0.path + "/" }, left = Counter()
            for snapshot in all where snapshot.time == time {
                try Task.checkCancellation()
                let listed = try await restic.run(["ls", snapshot.id], target: target, password: password, each: { line in
                    guard let node = try? JSONDecoder().decode(Node.self, from: Data(line.utf8)), node.type == "file", let path = node.path,
                          wanted.contains(path) || folders.contains(where: path.hasPrefix) else { return }
                    _ = left.next()
                })
                guard listed.code == 0 else { throw Failed("未能核对是否已删除：\(listed.said)") }
            }
            if left.value > 0 { throw Failed("核对未通过，仍有 \(left.value) 个文件在备份中") }
        }
        return all
    }

    /// 那里的数据现在多大；量不到是 nil
    private func size(_ target: Restic.Target, password: String) async -> Int64? {
        struct Stats: Decodable { var total_size: Int64 }
        guard let finished = try? await restic.run(["stats", "--mode", "raw-data"], target: target, password: password, keep: true), finished.code == 0 else { return nil }
        return finished.output.lazy.compactMap { try? JSONDecoder().decode(Stats.self, from: Data($0.utf8)).total_size }.first
    }

    /// 边读 restic 边数的
    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var held = 0
        var value: Int { lock.withLock { held } }
        func next() -> Int { lock.withLock { held += 1; return held } }
    }
}
