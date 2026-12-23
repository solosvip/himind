import Foundation
import Shared

// 两台 Mac 往同一个位置写同一个资料库（备份整理第 02 张，Backups+Macs）：资料库这一层记的那几样。
extension Library {
    /// 换新编号以前那个：这台写的几份还要从它下面改标到新编号下
    private static let previousKey = "library_previous_id"

    func recordBackupSeen(id: String, at time: Date) throws {
        try database.backups.recordSeen(id: id, at: time)
    }

    func recordBackupOther(id: String, _ other: BackupAPI.Other) throws {
        try database.backups.recordOther(id: id, other)
    }

    func retireBackupOthers() throws {
        try database.backups.retireOthers()
    }

    /// 两台都还在用：这台换一个新的资料库编号（另一台留着原来的），各个位置等着改标
    func separateFromOtherMac() throws {
        let old = try id()
        try database.setSetting(Self.previousKey, old)
        try database.setSetting(Self.idKey, Self.newID())
        try database.backups.startMoving()
    }

    func previousID() throws -> String? {
        try database.setting(Self.previousKey)
    }

    func recordBackupMoved(id: String) throws {
        try database.backups.recordMoved(id: id)
    }

    func seeEveryBackup() throws {
        try database.backups.seeAll(at: now())
    }
}
