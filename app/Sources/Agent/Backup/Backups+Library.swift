import Foundation
import Shared

// 分清备份是哪个资料库的（备份整理第 01 张）。两台 Mac 用同一个备份密码备份到同一个位置时，那里放着两个资料库的：
// 每个资料库有自己的编号（Library.id），备份时打上「library-编号」的标签；清旧版本、历史版本、恢复演练只认自己的。
// 打标签以前备份的几份没有编号，由升级前备份成过的资料库认领：只加标签，内容不动（BackupRecords 的 unclaimed 记着哪些位置还没认领）。
// 从备份还原时还不知道要哪个资料库的，照旧从全部里找（everyLibrary）。
extension Backups {
    static let himindTag = "himind"
    static let libraryTag = "library-"

    /// himind 备份的，不分是哪个资料库的
    static var everyLibrary: [String] { ["--host", host, "--tag", himindTag] }

    /// 这个资料库的标签
    func ownTag() async throws -> String { Self.libraryTag + (try await library.id()) }

    /// 只要这个资料库的（两个标签都要有）
    func ownFilter() async throws -> [String] { ["--host", Self.host, "--tag", "\(Self.himindTag),\(try await ownTag())"] }

    /// 这一份是不是这个资料库的；那里还没认领过时，没有编号的也算
    static func isOwn(_ snapshot: Restic.Snapshot, tag: String, unclaimed: Bool) -> Bool {
        let tags = snapshot.tags ?? []
        return tags.contains(tag) || (unclaimed && !tags.contains { $0.hasPrefix(libraryTag) })
    }

    /// 认领那里没有编号的几份；没认成只记日志、照常备份，下回再认
    func claim(_ destination: BackupRecords.Destination, _ target: Restic.Target, password: String) async {
        guard destination.unclaimed else { return }
        do {
            let tag = try await ownTag()
            let listed = try await restic.run(["snapshots"] + Self.everyLibrary, target: target, password: password, keep: true)
            guard listed.code == 0, let all = Restic.snapshots(listed.output) else {
                return AgentLog.write("「\(destination.name)」升级前的备份没认领成，下回再认：\(listed.said)")
            }
            let old = all.filter { Self.isOwn($0, tag: tag, unclaimed: true) && !($0.tags ?? []).contains(tag) }.map(\.id)
            if !old.isEmpty {
                let tagged = try await restic.run(["tag", "--add", tag] + old, target: target, password: password)
                guard tagged.code == 0 else { return AgentLog.write("「\(destination.name)」升级前的备份没认领成，下回再认：\(tagged.said)") }
                AgentLog.write("「\(destination.name)」升级前的 \(old.count) 份备份打上了资料库编号")
            }
            try await library.recordBackupClaimed(id: destination.id)
        } catch {
            AgentLog.write("「\(destination.name)」升级前的备份没认领成，下回再认：\(error)")
        }
    }
}
