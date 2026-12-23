import Foundation
import Shared

// 照「整理备份」里定的，把文件从备份取回来（备份整理第 05 张，docs/adr/0014）：在后面做，和备份、演练、改密码一次只做一样。
// 定了什么记在核心库（TidyRecords），所以关了窗口、退了后台、拔了硬盘都接着做：BackupScheduler 每分钟看一回有没有能做的。
// 一个备份位置一个备份位置来，连着的先做；一批取到暂存文件夹，大小对得上才挪进资料库（Library.takeBack），不会留半个文件。
// 连不上、本机空间不足这种过一会儿能好的：记一句，隔 retryTidy 再来；这个文件本身取不回来的（备份里没有、大小不对）记在那一条上，不再自己试。
// 取回来过东西的，接着备份一回（规格：先恢复、再备份、最后删除）。
extension Backups {
    /// 没连上、空间不足，隔多久再来
    static let retryTidy: TimeInterval = 600
    /// 一批取几个
    static let tidyBatch = 500
    /// 取回来以后本机至少还要剩这么多
    static let spare: Int64 = 500_000_000

    func tidyList(_ kind: TidyAPI.Kind) async throws -> TidyAPI.List { .init(items: try await library.tidyList(kind)) }

    /// 记下决定；有要取回的马上开始（正在忙就等忙完）
    func decide(_ decisions: [(kind: TidyAPI.Kind, folder: String, choice: TidyAPI.Choice?)]) async throws -> BackupAPI.Backup {
        try await deciding(decisions.map(\.folder)) { try await library.tidyDecide(decisions) }
        tidyPause = nil
        _ = try await continueTidy()
        return try await state()
    }

    /// 有定了恢复、现在做得了的就开始：设着密码、没在忙、没在从备份还原、有一个连着的备份位置里有它。没有要恢复的再看要不要删
    /// asked：用户刚点的
    func continueTidy(asked: Bool = false) async throws -> Bool {
        guard !RestoreRecord.restoring(library.root), try secrets.hasKey(for: Self.account) else { return false }
        if let pause = tidyPause, pause.until > library.now() { return false }
        let pending = try await library.tidyPending()
        guard !pending.isEmpty else {
            tidyPause = nil
            return try await continueErase(asked: asked)
        }
        let reachable = try await library.backupDestinations().filter(Self.reachable).map(\.id)
        // 只剩存着坏的那几个位置的也要走一趟，好记成取不回来
        let some = pending.contains { one in (one.places.isEmpty && !one.bad.isEmpty) || reachable.contains(where: one.possible) }
        guard some, !busy else { return false }
        launch(BackupAPI.Running(phase: .restore)) { await self.tidy() }
        return true
    }

    /// 备份页那一行；一处不同都没有是 nil
    func tidyState() async throws -> TidyAPI.Counts? {
        var counts = try await library.tidyCounts()
        guard counts != TidyAPI.Counts() else { return nil }
        if counts.restoring > 0 { counts.message = tidyPause?.message }
        if counts.deleting > 0 { counts.eraseMessage = erasePauses.min { $0.key < $1.key }?.value.message }
        return counts
    }

    private func tidy() async {
        let staging = library.tidyStaging
        defer { try? FileManager.default.removeItem(at: staging) }
        var restored = 0, message: String?
        // 这一回看过、里面没有它的
        var absent: [Int64: Set<String>] = [:]
        do {
            let destinations = try await library.backupDestinations()
            let total = max(try await library.tidyPending().count, 1)
            for destination in destinations where Self.reachable(destination) {
                try Task.checkCancellation()
                let rows = try await library.tidyPending().filter { $0.possible(destination.id) }
                guard !rows.isEmpty else { continue }
                do {
                    try await take(rows, from: destination, staging: staging, absent: &absent, restored: &restored, total: total)
                } catch let failed as Failed {
                    message = "「\(destination.name)」：\(failed.description)"
                    AgentLog.write("从备份恢复停了一下：\(message ?? "")")
                }
            }
            // 它在的几个位置都看过、都没有：取不回来了。有没连上的先等着
            var lost: [Int64: String] = [:]
            for row in try await library.tidyPending() {
                let places = row.places.isEmpty ? Set(destinations.map(\.id)).subtracting(row.bad) : Set(row.places.keys)
                // 没处可取的（原来那个位置移除了，剩下的存的是坏的）也算
                let none = places.isEmpty ? !row.bad.isEmpty : absent[row.id].map { places.isSubset(of: $0) } ?? false
                if none { lost[row.id] = "备份中没有此文件" }
            }
            try await library.tidyFail(lost)
            let left = try await !library.tidyPending().isEmpty
            tidyPause = left ? (library.now().addingTimeInterval(Self.retryTidy), message) : nil
        } catch {
            if !Task.isCancelled { AgentLog.write("从备份恢复没做完，过一会儿接着做：\(error)") }
            tidyPause = (library.now().addingTimeInterval(Self.retryTidy), message)
        }
        guard restored > 0 else { return }
        AgentLog.write("从备份恢复了 \(restored) 个文件")
        await arrived()
        if !Task.isCancelled, let password = try? secrets.key(for: Self.account), let destinations = try? await library.backupDestinations().filter(Self.reachable), !destinations.isEmpty {
            await backUp(destinations, password: password)
        }
    }

    /// 从一个备份位置取这几处，一份一份、一批一批来；restored 是放进资料库几个（半路停下的也算）。连不上、空间不足抛 Failed
    private func take(_ rows: [TidyRecords.Pending], from destination: BackupRecords.Destination, staging: URL, absent: inout [Int64: Set<String>],
                      restored: inout Int, total: Int) async throws {
        mark(BackupAPI.Running(phase: .restore, destination: destination.id, fraction: Double(min(restored, total)) / Double(total)))
        guard let password = try self.password(for: destination.id) else { throw Failed("尚未设置备份密码") }
        let target: Restic.Target
        switch await self.target(of: destination) {
        case .failure(let invalid): throw Failed(invalid.message)
        case .success(let (found, place)):
            target = found
            if let place {
                switch await reach(target, place, password: password) {
                case .found: break
                case .empty: throw Failed("此位置找不到备份，可能已被删除或移走")
                case .failed(let invalid): throw Failed(invalid.message)
                }
            }
        }
        let all = try await snapshots(target, password: password)
        // 有整条收藏的那几份先取：同一条里删之前单独删的图在更早的一份里，要等收藏回来了才放得回去
        let rank = { (some: [TidyRecords.Pending]) in some.contains(where: \.whole) ? 0 : 1 }
        for (time, some) in Dictionary(grouping: rows, by: { $0.places[destination.id] ?? "" }).sorted(by: { (rank($0.value), $0.key) < (rank($1.value), $1.key) }) {
            let snapshot = time.isEmpty ? all.last(where: \.isOrdinary) : all.first { $0.isKept && $0.time == time } ?? all.first { $0.isOrdinary && $0.time == time }
            guard let snapshot else {
                for row in some { absent[row.id, default: []].insert(destination.id) }
                continue
            }
            for start in stride(from: 0, to: some.count, by: Self.tidyBatch) {
                try Task.checkCancellation()
                let batch = Array(some[start..<min(start + Self.tidyBatch, some.count)])
                try room(for: batch.reduce(0) { $0 + ($1.bytes ?? 0) })
                let taken = try await fetch(batch, snapshot, target, password: password, staging: staging)
                for row in batch where taken[row.id] == nil { absent[row.id, default: []].insert(destination.id) }
                for part in stride(from: 0, to: batch.count, by: 50) {
                    let files = batch[part..<min(part + 50, batch.count)].compactMap { row in taken[row.id].map { (id: row.id, file: $0) } }
                    if !files.isEmpty { restored += try await library.takeBack(files) }
                    mark(BackupAPI.Running(phase: .restore, destination: destination.id, fraction: Double(min(restored, total)) / Double(total)))
                }
            }
        }
    }

    /// 一批取到暂存文件夹，回真取到的（大小不对的不算，记在那一条上）。整条收藏取整个文件夹，比里面的文件加起来多大
    private func fetch(_ rows: [TidyRecords.Pending], _ snapshot: Restic.Snapshot, _ target: Restic.Target, password: String, staging: URL) async throws -> [Int64: URL] {
        try? FileManager.default.removeItem(at: staging)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        // 写成文件交给它：文件名里带音标的字（が、é）放进命令行会被系统换一种写法；备份里是哪种写法不一定，两种都写
        let list = library.folder(.cache).appending(path: "恢复-\(UUID().uuidString).txt")
        try Self.patterns(rows.map(\.path)).write(to: list, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: list) }
        let finished = try await restic.run(["restore", snapshot.id, "--target", staging.path, "--include-file", list.path, "--verify"], target: target, password: password)
        try Task.checkCancellation()
        guard finished.code == 0 else { throw Failed(finished.said.isEmpty ? "restic 退出码 \(finished.code)" : finished.said) }
        var taken: [Int64: URL] = [:], wrong: [Int64: String] = [:]
        for row in rows {
            let file = staging.appending(path: row.path, directoryHint: row.whole ? .isDirectory : .notDirectory)
            guard let size = Self.size(of: file) else { continue }
            if let bytes = row.bytes, bytes != size { wrong[row.id] = "备份中的文件大小不符，可能已损坏" } else { taken[row.id] = file }
        }
        try await library.tidyFail(wrong)
        return taken
    }

    /// 交给 restic 的一份名单：一行一处，特殊的字照字面算，文件名的两种写法都写
    static func patterns(_ paths: [String]) -> String {
        paths.flatMap { path in Set([path, path.precomposedStringWithCanonicalMapping, path.decomposedStringWithCanonicalMapping].map { Data($0.utf8) }) }
            .map { escaped(String(decoding: $0, as: UTF8.self)).replacingOccurrences(of: "$", with: "$$") + "\n" }.joined()
    }

    /// 一个文件多大；文件夹是里面的文件加起来；没有是 nil
    private static func size(of file: URL) -> Int64? {
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: file.path, isDirectory: &directory) else { return nil }
        guard directory.boolValue else { return (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? Int64 }
        return ((try? FileManager.default.subpathsOfDirectory(atPath: file.path)) ?? []).reduce(0) { total, path in
            let attributes = try? FileManager.default.attributesOfItem(atPath: file.appending(path: path).path)
            return attributes?[.type] as? FileAttributeType == .typeRegular ? total + (attributes?[.size] as? Int64 ?? 0) : total
        }
    }

    private func room(for bytes: Int64) throws {
        let values = try? library.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = values?.volumeAvailableCapacityForImportantUsage, free > 0, free < bytes + Self.spare else { return }
        throw Failed("本机储存空间不足")
    }
}
