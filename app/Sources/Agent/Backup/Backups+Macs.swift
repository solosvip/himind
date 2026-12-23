import Foundation
import Shared

// 两台 Mac 往同一个位置写同一个资料库（备份整理第 02 张）：换了新 Mac、旧的还在备份，或者两台都在用同一份资料库。
// 每份备份打上是哪台写的（BackupMac.tag）。备份前列一遍这个资料库在那里的几份：比看到的那一刻（seen_at）新、别的 Mac 写的，
// 就是另一台在写——这一回照常备份，不比差异、不从备份删除、不清旧版本（另一台收藏的在这台看来是「只在备份里」，比了会列进整理备份、清了会删掉它的），
// 等用户在备份页答「已不用」「还在用」。头一回（刚升级、新加的位置）没看过，只记下看到哪一刻为止、不判，照常清理；
// 从备份还原到这台时记成还原那一刻（RestoreMacs），旧 Mac 还原以前写的不算，之后还在写才问。
extension Backups {
    /// 备份前看一眼的结果
    struct Look: Sendable, Equatable {
        /// 这台最近的一份（restic 拿来比哪些文件没变）；这台还没写过就用升级前没记是哪台的那份，都没有 nil
        var parent: String?
        /// 另一台在写：它最新那一份
        var other: BackupAPI.Other?
        /// 这回看到的最新一刻（没有另一台在写时，记成看到这一刻为止）；那里还一份都没有是 nil
        var newest: Date?
        /// 普通的几份上有哪几种「是哪台写的」：清旧版本时这几种算一串（Backups.prune）
        var series: [String] = []
    }

    /// 比看到的那一刻晚多少才算新写的：restic 的时间只读到毫秒，存进核心库再读回来也差不到一毫秒，这里留足
    static let seenMargin: TimeInterval = 0.01

    /// 列一遍这个资料库在那里的几份（这台换了编号的先把自己写的几份改标过去）；没列成是 nil，这一回不清理
    func look(_ destination: BackupRecords.Destination, _ target: Restic.Target, password: String) async -> Look? {
        if destination.moving { await move(destination, target, password: password) }
        do {
            var all = try await snapshots(destination, target, password: password)
            // 看过的、没记是哪台写的（升级前备份的）：打上这台，清旧版本时和这台以后写的算一串。只加标签，时间、内容不变
            let unmarked = Self.unmarked(all, seen: destination.seenAt)
            if !unmarked.isEmpty {
                let tagged = try await restic.run(["tag", "--add", mac.tag] + unmarked, target: target, password: password)
                if tagged.code == 0 {
                    all = try await snapshots(destination, target, password: password)
                } else {
                    AgentLog.write("「\(destination.name)」升级前的几份没打上是哪台写的，下回再打：\(tagged.said)")
                }
            }
            return Self.look(all, mac: mac, seen: destination.seenAt)
        } catch {
            AgentLog.write("「\(destination.name)」没列出有哪几份备份，这一回不清理：\(error)")
            return nil
        }
    }

    private func snapshots(_ destination: BackupRecords.Destination, _ target: Restic.Target, password: String) async throws -> [Restic.Snapshot] {
        let listed = try await restic.runPastStaleLock(["snapshots"] + (try await ownFilter()), target: target, password: password, keep: true)
        guard listed.code == 0, let all = Restic.snapshots(listed.output) else { throw Failed("restic 没列成", listed) }
        return all
    }

    /// 普通的几份里没记是哪台写的、已经看过的（还没看过的头一回全算）：升级前备份的
    static func unmarked(_ all: [Restic.Snapshot], seen: Date?) -> [String] {
        let since = seen?.addingTimeInterval(seenMargin)
        return all.filter { one in
            guard one.isOrdinary, BackupMac.tag(of: one.tags) == nil else { return false }
            return since.map { since in Restic.time(one.time).map { $0 <= since } ?? false } ?? true
        }.map(\.id)
    }

    static func look(_ all: [Restic.Snapshot], mac: BackupMac, seen: Date?) -> Look {
        let dated = all.compactMap { one in Restic.time(one.time).map { (snapshot: one, time: $0, mac: BackupMac.of(one.tags)) } }
        let newest = { (some: [(snapshot: Restic.Snapshot, time: Date, mac: BackupMac?)]) in some.max { $0.time < $1.time } }
        let parent = newest(dated.filter { !$0.snapshot.isKept && $0.mac?.id == mac.id }) ?? newest(dated.filter { !$0.snapshot.isKept && $0.mac == nil })
        let since = seen?.addingTimeInterval(seenMargin)
        let other = since.flatMap { since in newest(dated.filter { $0.time > since && $0.mac.map { $0.id != mac.id } ?? false }) }
        let series = Set(all.filter { !$0.isKept }.compactMap { BackupMac.tag(of: $0.tags) }).sorted()
        return Look(parent: parent?.snapshot.id, other: other.flatMap { one in one.mac.map { BackupAPI.Other(name: $0.name, at: one.time) } },
                    newest: newest(dated)?.time, series: series)
    }

    /// 备份完记下这回看到的；回这一回能不能清理（比差异、从备份删除、清旧版本）
    func settle(_ destination: BackupRecords.Destination, _ look: Look?) async -> Bool {
        guard let look else { return false }
        do {
            if let other = look.other {
                if destination.other?.at != other.at { AgentLog.write("「\(destination.name)」：「\(other.name)」也在往这里备份，清理先停着，等你在备份页答它还用不用") }
                try await library.recordBackupOther(id: destination.id, other)
                return false
            }
            if let newest = look.newest { try await library.recordBackupSeen(id: destination.id, at: max(newest, destination.seenAt ?? newest)) }
            return true
        } catch {
            AgentLog.write("「\(destination.name)」看到哪份为止没记下来，这一回不清理：\(error)")
            return false
        }
    }

    /// 用户答了另一台还用不用
    /// merge：已不用时把那台多存的并入这台（第 11 张，Backups+Merge）：先记下要取回的，再照常清理，接着取回
    func decideMacs(_ choice: BackupAPI.MacChoice, merge: Bool = false) async throws -> BackupAPI.Backup {
        switch choice {
        case .retired:
            let merged = merge ? try await self.merge() : 0
            try await library.retireBackupOthers()
            if merged > 0 {
                tidyPause = nil
                _ = try await continueTidy()
            }
        case .separate:
            if busy { throw Rejection(status: 409, message: "正在备份，请在备份完成后再试") }
            try await library.separateFromOtherMac()
        }
        return try await state()
    }

    /// 这台换了新编号：那里这台写的几份从旧编号下改标到新编号下（另一台下回就看不到这台在写了）；没改成下回备份前再来
    private func move(_ destination: BackupRecords.Destination, _ target: Restic.Target, password: String) async {
        do {
            guard let old = try await library.previousID() else { return try await library.recordBackupMoved(id: destination.id) }
            let oldTag = Self.libraryTag + old
            let listed = try await restic.run(["snapshots", "--host", Self.host, "--tag", "\(Self.himindTag),\(oldTag)"], target: target,
                                              password: password, keep: true)
            guard listed.code == 0, let all = Restic.snapshots(listed.output) else { return AgentLog.write("「\(destination.name)」没改标成，下回再来：\(listed.said)") }
            let mine = all.filter { BackupMac.of($0.tags)?.id == mac.id }.map(\.id)
            if !mine.isEmpty {
                let tagged = try await restic.run(["tag", "--add", try await ownTag(), "--remove", oldTag] + mine, target: target, password: password)
                guard tagged.code == 0 else { return AgentLog.write("「\(destination.name)」没改标成，下回再来：\(tagged.said)") }
                AgentLog.write("「\(destination.name)」这台写的 \(mine.count) 份改到新的资料库编号下")
            }
            try await library.recordBackupMoved(id: destination.id)
        } catch {
            AgentLog.write("「\(destination.name)」没改标成，下回再来：\(error)")
        }
    }
}
