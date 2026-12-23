import Foundation
import Shared

// 清过期的旧版本（备份整理第 02 张起，这个资料库普通的几份算一串）：备份完、一周一回，Backups.backUp 叫它
extension Backups {
    /// 清过期的旧版本（BackupAPI.keep）：一周一回。没清成只记进日志，下回备份完再试，不算备份没成。
    /// series：这个资料库在那里的几份普通的备份上有哪几种「是哪台写的」（Look.series，加上这台）
    func prune(_ destination: BackupRecords.Destination, password: String, series: [String]) async {
        guard case .success(let (target, _)) = await self.target(of: destination) else { return }
        let keep = BackupAPI.keep.flatMap { ["--keep-\($0.0)", String($0.1)] }
        do {
            // 留存版本（备份整理第 03 张）不照这个规矩清：里面的已经没人要了的才清
            try await forgetUnwantedKept(destination, target, password: password)
            // 这个资料库普通的几份算一串：资料库挪过地方（路径变了）、换过 Mac、改过电脑名、已不用的那台（标签里是哪台不一样）都不会各留一串（备份整理第 02 张）。
            // 只挑带「是哪台写的」的（几种之间是「或」），留存版本没有它，不进这一串：进了会占掉时段，把同一时段里整份的那一份挤掉。
            // 只列这个资料库的，别的资料库的不碰（备份整理第 01 张）
            let own = try await ownTag()
            let filter = ["--host", Self.host] + Set(series).sorted().flatMap { ["--tag", "\(Self.himindTag),\(own),\($0)"] }
            let arguments = ["forget"] + filter + ["--group-by", "host", "--keep-tag", Self.keptTag] + keep + ["--prune"]
            let finished = try await restic.run(arguments, target: target, password: password)
            guard finished.code == 0 else { return AgentLog.write("「\(destination.name)」的旧版本没清成：\(finished.said)") }
            try await library.recordBackupPruned(id: destination.id)
        } catch {
            AgentLog.write("「\(destination.name)」的旧版本没清成：\(error)")
        }
    }
}
