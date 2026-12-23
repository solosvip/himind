import Foundation
import Shared

// 两台 Mac 往同一个位置写同一个资料库（备份整理第 02 张，Backups+Macs）：每个备份位置看到哪一刻为止、另一台在写、这台写的几份还要改标。
extension BackupRecords {
    /// 这一回没看到别的 Mac 写的：看到这一刻为止，另一台那一行没了
    func recordSeen(id: String, at time: Date) throws {
        try database.execute("UPDATE backup_destinations SET seen_at = ?, other_name = NULL, other_at = NULL WHERE id = ?",
                             [.text(CoreDatabase.timestamp(time)), .text(id)])
    }

    /// 另一台在写：记下它叫什么、它最新一份什么时候（看到哪一刻为止不动，等用户答）
    func recordOther(id: String, _ other: BackupAPI.Other) throws {
        try database.execute("UPDATE backup_destinations SET other_name = ?, other_at = ? WHERE id = ?",
                             [.text(other.name), .text(CoreDatabase.timestamp(other.at)), .text(id)])
    }

    /// 那台已不用：看到它最新那一份为止，照常清理
    func retireOthers() throws {
        try database.execute("UPDATE backup_destinations SET seen_at = other_at, other_name = NULL, other_at = NULL WHERE other_name IS NOT NULL")
    }

    /// 这台换了新编号：每个位置都从头看、不认领升级前的、这台写的几份等着改标
    func startMoving() throws {
        try database.execute("UPDATE backup_destinations SET seen_at = NULL, other_name = NULL, other_at = NULL, unclaimed = 0, moving = 1")
    }

    func recordMoved(id: String) throws {
        try database.execute("UPDATE backup_destinations SET moving = 0 WHERE id = ?", [.text(id)])
    }

    /// 还原到这台以后：每个位置都看到还原这一刻为止（还原来的数据库是旧 Mac 备份前拍的，它记的那一刻比它自己那一份还早，不改就把那一份当成另一台在写）
    func seeAll(at time: Date) throws {
        try database.execute("UPDATE backup_destinations SET seen_at = ?, other_name = NULL, other_at = NULL, moving = 0",
                             [.text(CoreDatabase.timestamp(time))])
    }
}
