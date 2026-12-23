import Foundation
import Shared

// 核心库里记着的备份目的地（backup_destinations 表，第 1 段第 27 张工单）：在哪、叫什么、上次备份的时间和结果。
// 自动备份（第 29 张）另记上次真去备份、上次清旧版本、上次通知的时间；恢复演练（第 30 张）另记上回演练的结果、上回通知没通过的时间。服务器、对象存储（第 28 张）另记在哪（config：BackupAPI.Server、BackupAPI.Bucket 的 JSON）。备份密码、服务器密码、对象存储的钥匙不在这里（钥匙串里）。这张表跟着数据库进备份：换新 Mac 还原以后目的地还在，只要再输一次密码。
final class BackupRecords {
    /// 一个目的地，和上次备份的结果
    struct Destination: Equatable, Sendable {
        var id: String
        var kind: BackupAPI.Kind
        var name: String
        var location: String
        /// 服务器、对象存储在哪（JSON）；文件夹的没有
        var config: String? = nil
        var lastAt: Date?
        var lastResult: BackupAPI.Result?
        var lastMessage: String?
        var lastAdded: Int64?
        var lastFiles: Int?
        var lastOkAt: Date?
        /// 什么时候加的；上次真去备份了（外接硬盘没连上那回不算）、上次清过期旧版本、上次通知好久没备份成了（第 29 张）
        var addedAt = Date.distantPast
        var triedAt: Date? = nil
        var prunedAt: Date? = nil
        var warnedAt: Date? = nil
        /// 上回恢复演练的结果、上回通知「恢复演练没通过」的时间（第 30 张）
        var drill: BackupAPI.Drill? = nil
        var drillWarnedAt: Date? = nil
        /// 那里还有没编号的几份等着认领（备份整理第 01 张，Backups+Library）
        var unclaimed = false
        /// 上回从那里删除的结果（备份整理第 06 张）
        var erased: BackupAPI.Erased? = nil
        /// 两台 Mac 写同一个资料库（备份整理第 02 张，Backups+Macs）：看到哪一刻为止、另一台在写、这台写的几份还要改标到新编号下
        var seenAt: Date? = nil
        var other: BackupAPI.Other? = nil
        var moving = false
    }

    /// 一次备份的结果
    struct Outcome: Equatable, Sendable {
        var result: BackupAPI.Result
        var message: String?
        var added: Int64? = nil
        var files: Int? = nil
        /// 真去备份了；外接硬盘没连上那回是 false（自动备份照它算隔多久再试，第 29 张）
        var tried = true
    }

    let database: SQLite

    init(_ database: SQLite) {
        self.database = database
    }

    /// 全部，先加的在前
    func all() throws -> [Destination] {
        try database.rows("""
            SELECT id, kind, name, location, last_at, last_result, last_message, last_added, last_files, last_ok_at, config,
              added_at, tried_at, pruned_at, warned_at, drilled_at, drill_ok, drill_files, drill_message, drill_warned_at, unclaimed,
              erased_at, erased_files, erased_bytes, seen_at, other_name, other_at, moving
            FROM backup_destinations ORDER BY added_at, id
            """).compactMap { row in
            guard let id = row[0].text, let kind = row[1].text.flatMap(BackupAPI.Kind.init(rawValue:)), let name = row[2].text, let location = row[3].text else { return nil }
            let date = { (index: Int) in row[index].text.flatMap(CoreDatabase.date(from:)) }
            let drill = date(15).map { BackupAPI.Drill(at: $0, ok: row[16].integer == 1, files: Int(row[17].integer ?? 0), message: row[18].text) }
            return Destination(id: id, kind: kind, name: name, location: location, config: row[10].text, lastAt: date(4),
                               lastResult: row[5].text.flatMap(BackupAPI.Result.init(rawValue:)), lastMessage: row[6].text,
                               lastAdded: row[7].integer, lastFiles: row[8].integer.map(Int.init), lastOkAt: date(9),
                               addedAt: date(11) ?? .distantPast, triedAt: date(12), prunedAt: date(13), warnedAt: date(14),
                               drill: drill, drillWarnedAt: date(19), unclaimed: row[20].integer == 1,
                               erased: date(21).map { .init(at: $0, files: Int(row[22].integer ?? 0), bytes: row[23].integer) },
                               seenAt: date(24), other: row[25].text.flatMap { name in date(26).map { BackupAPI.Other(name: name, at: $0) } },
                               moving: row[27].integer == 1)
        }
    }

    func add(id: String, kind: BackupAPI.Kind, name: String, location: String, config: String? = nil, at time: Date) throws {
        try database.execute("INSERT INTO backup_destinations (id, kind, name, location, config, added_at) VALUES (?, ?, ?, ?, ?, ?)",
                             [.text(id), .text(kind.rawValue), .text(name), .text(location), config.map { .text($0) } ?? .null, .text(CoreDatabase.timestamp(time))])
    }

    /// 没有这个就什么都不做；回删掉了没有
    func remove(id: String) throws -> Bool {
        let had = try !database.rows("SELECT 1 FROM backup_destinations WHERE id = ?", [.text(id)]).isEmpty
        try database.execute("DELETE FROM backup_destinations WHERE id = ?", [.text(id)])
        return had
    }

    /// 记下这次备份的结果；成功（含有些文件读不到的）还记下成功的时间，真去备份了还记下试的时间
    func record(id: String, _ outcome: Outcome, at time: Date) throws {
        let stamp = CoreDatabase.timestamp(time)
        try database.execute("""
            UPDATE backup_destinations SET last_at = ?, last_result = ?, last_message = ?, last_added = ?, last_files = ?,
              last_ok_at = CASE WHEN ? = 'failed' THEN last_ok_at ELSE ? END,
              tried_at = CASE WHEN ? THEN ? ELSE tried_at END
            WHERE id = ?
            """, [.text(stamp), .text(outcome.result.rawValue), outcome.message.map { .text($0) } ?? .null, outcome.added.map { .integer($0) } ?? .null,
                  outcome.files.map { .integer(Int64($0)) } ?? .null, .text(outcome.result.rawValue), .text(stamp),
                  .integer(outcome.tried ? 1 : 0), .text(stamp), .text(id)])
    }

    /// 清过一回过期的旧版本（第 29 张）
    func recordPruned(id: String, at time: Date) throws {
        try database.execute("UPDATE backup_destinations SET pruned_at = ? WHERE id = ?", [.text(CoreDatabase.timestamp(time)), .text(id)])
    }

    /// 那里没编号的几份认领好了（备份整理第 01 张）
    func recordClaimed(id: String) throws {
        try database.execute("UPDATE backup_destinations SET unclaimed = 0 WHERE id = ?", [.text(id)])
    }

    /// 一回恢复演练做完了（第 30 张）：记下结果，时间用 drill.at
    func recordDrill(id: String, _ drill: BackupAPI.Drill) throws {
        try database.execute("UPDATE backup_destinations SET drilled_at = ?, drill_ok = ?, drill_files = ?, drill_message = ? WHERE id = ?",
                             [.text(CoreDatabase.timestamp(drill.at)), .integer(drill.ok ? 1 : 0), .integer(Int64(drill.files)),
                              drill.message.map { .text($0) } ?? .null, .text(id)])
    }

    /// 通知过一回恢复演练没通过（第 30 张）
    func recordDrillWarned(id: String, at time: Date) throws {
        try database.execute("UPDATE backup_destinations SET drill_warned_at = ? WHERE id = ?", [.text(CoreDatabase.timestamp(time)), .text(id)])
    }

    /// 通知过一回好久没备份成了（第 29 张）
    func recordWarned(id: String, at time: Date) throws {
        try database.execute("UPDATE backup_destinations SET warned_at = ? WHERE id = ?", [.text(CoreDatabase.timestamp(time)), .text(id)])
    }
}
