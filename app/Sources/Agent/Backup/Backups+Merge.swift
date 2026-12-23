import Foundation
import Shared

// 旧 Mac 不用了，把它多存的收藏并入这台（备份整理第 11 张，照 12-16 发给用户的小样）：点「已不用」先问多存了哪几条（macsExtra），
// 确认时带 merge（decideMacs）。两样都从另一台在备份里最近那一份取出它的数据库（备份前拍的那份快照，Library.backupSnapshot）来读，
// 比出这台没有的（Library+Merge）；并入时把它们记成整理备份里选了恢复的整条收藏、记着从哪一份取，接着照「从备份恢复」那条路取回（Backups+Tidy）。
// 这台「看到哪一刻为止」（seen_at；还原到这台时是还原那一刻）以前另一台写的最近那一份，是这台已经有的：那以后它存的才算多存的，
// 那一份里有、这台现在没有的是这台删掉的，不带回来。
extension Backups {
    /// 另一台的那份数据库取到了哪、它叫什么、从哪个位置的哪一份取的、这台已经有的是它哪一刻以前存的（没有是 nil：都算）
    struct OtherCopy {
        var name: String
        var destination: String
        var snapshot: Restic.Snapshot
        var base: Date?
        var database: URL
        /// 用完删掉的暂存文件夹
        var folder: URL
    }

    /// 那一刻以前那一份往前再让多久：它拍数据库快照和开始传之间存的、刚好在那一份时间前后的，宁可多看一眼（这台有的、删掉的照样不带回来）
    static let mergeMargin: TimeInterval = 600

    /// 备份里另一台的数据库那份快照在哪（备份时从资料库最外层起写）
    static var databaseCopy: String { "/" + Library.backupSnapshot + "/" + CoreDatabase.fileName }

    /// 另一台多存了哪几条：几条、前几条是什么
    func macsExtra() async throws -> BackupAPI.Extra {
        let copy = try await otherCopy()
        defer { try? FileManager.default.removeItem(at: copy.folder) }
        let found = try await library.mergeCandidates(copy.database, after: copy.base)
        return .init(name: copy.name, count: found.count, items: found.prefix(BackupAPI.extraListed).map { .init(source: $0.source, title: $0.title) })
    }

    /// 已不用、并入：先记下要取回的几条（照的是那一份里看到的），再照常清理，接着取回。回记了几条
    func merge() async throws -> Int {
        let copy = try await otherCopy()
        defer { try? FileManager.default.removeItem(at: copy.folder) }
        let queued = try await library.queueMerge(copy.database, after: copy.base, from: copy.name, destination: copy.destination, time: copy.snapshot.time)
        AgentLog.write("「\(copy.name)」多存的 \(queued) 条记成从备份恢复，接着取回")
        return queued
    }

    /// 从另一台在写的几个位置里（它最近写的那个先）取出它最近那一份的数据库；都取不到回 502 说为什么
    func otherCopy() async throws -> OtherCopy {
        let writing = try await library.backupDestinations().filter { $0.other != nil }.sorted { $0.other!.at > $1.other!.at }
        guard !writing.isEmpty else { throw Rejection(status: 404, message: "没有别的 Mac 在备份到这里") }
        var why: String?
        for destination in writing {
            do {
                return try await otherCopy(from: destination)
            } catch let failed as Failed {
                AgentLog.write("没从「\(destination.name)」读到另一台的数据库：\(failed.description)")
                why = why ?? failed.description
            }
        }
        throw Rejection(status: 502, message: why ?? "未能读取另一台 Mac 的备份")
    }

    private func otherCopy(from destination: BackupRecords.Destination) async throws -> OtherCopy {
        if destination.kind == .folder, !Self.reachable(destination.location) { throw Failed("「\(destination.name)」未连接") }
        guard let password = try password(for: destination.id) else { throw Failed("尚未设置备份密码") }
        let target: Restic.Target
        switch await self.target(of: destination) {
        case .failure(let invalid): throw Failed(invalid.message)
        case .success(let (found, place)):
            target = found
            if let place {
                switch await reach(target, place, password: password) {
                case .found: break
                case .empty: throw Failed("「\(destination.name)」中找不到备份，可能已被删除或移走")
                case .failed(let invalid): throw Failed(invalid.message)
                }
            }
        }
        let all = try await snapshots(target, password: password)
        guard let (newest, base, name) = Self.other(all, mac: mac, seen: destination.seenAt) else { throw Failed("「\(destination.name)」中没有另一台 Mac 的备份") }
        let folder = library.folder(.cache).appending(path: "并入-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let list = folder.appending(path: "要取的.txt")
            try Self.patterns([Self.databaseCopy]).write(to: list, atomically: true, encoding: .utf8)
            let staging = folder.appending(path: "取回", directoryHint: .isDirectory)
            let finished = try await restic.run(["restore", newest.id, "--target", staging.path, "--include-file", list.path],
                                                target: target, password: password)
            guard finished.code == 0 else { throw Failed("未能从「\(destination.name)」读取", finished) }
            let database = staging.appending(path: String(Self.databaseCopy.dropFirst()))
            guard FileManager.default.fileExists(atPath: database.path) else { throw Failed("「\(name)」的备份中没有数据库") }
            return OtherCopy(name: name, destination: destination.id, snapshot: newest, base: base, database: database, folder: folder)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    /// 另一台写的普通的那几份里：最近那一份、看到的那一刻以前它最近那一份是什么时候（这台已经有的）、它叫什么
    static func other(_ all: [Restic.Snapshot], mac: BackupMac, seen: Date?) -> (Restic.Snapshot, Date?, String)? {
        let others = all.compactMap { one in BackupMac.of(one.tags).flatMap { $0.id == mac.id || !one.isOrdinary ? nil : (one, $0) } }
        guard let newest = others.max(by: { $0.0.date < $1.0.date }) else { return nil }
        let since = seen?.addingTimeInterval(seenMargin)
        let base = since.flatMap { since in others.map(\.0.date).filter { $0 <= since }.max() }?.addingTimeInterval(-mergeMargin)
        return (newest.0, base, newest.1.name)
    }
}
