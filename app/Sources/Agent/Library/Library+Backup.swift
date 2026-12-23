import Foundation
import Shared

// 备份要资料库给的（第 1 段第 27 张工单，Backup/Backups 用）：目的地的记录、什么时候自动备份（第 29 张）、备份前给数据库拍的快照、哪些不备份。
// 资料库里备份的是整个文件夹，除了：数据库/（正在用的库，备份它拍的快照）、模型、运行环境、缓存（能重新下载或重建）。
extension Library {
    /// 备份前给 数据库/ 里每个库拍的完整一致的快照放这里（备份完就删）；还原时（第 30 张）从这里挪回 数据库/
    static let backupSnapshot = ".备份快照"
    private static let backupScheduleKey = "backup_schedule"
    static let idKey = "library_id"

    func backupDestinations() throws -> [BackupRecords.Destination] {
        try database.backups.all()
    }

    func addBackupDestination(id: String, kind: BackupAPI.Kind, name: String, location: String, config: String? = nil) throws {
        try database.backups.add(id: id, kind: kind, name: name, location: location, config: config, at: now())
    }

    func removeBackupDestination(id: String) throws -> Bool {
        try database.backups.remove(id: id)
    }

    func recordBackup(id: String, _ outcome: BackupRecords.Outcome) throws {
        try database.backups.record(id: id, outcome, at: now())
    }

    func recordBackupPruned(id: String) throws {
        try database.backups.recordPruned(id: id, at: now())
    }

    func recordBackupClaimed(id: String) throws {
        try database.backups.recordClaimed(id: id)
    }

    func recordBackupWarned(id: String) throws {
        try database.backups.recordWarned(id: id, at: now())
    }

    /// 恢复演练（第 30 张）做完了：结果照资料库的时钟记时间
    func recordBackupDrill(id: String, ok: Bool, files: Int, message: String?) throws -> BackupAPI.Drill {
        let drill = BackupAPI.Drill(at: now(), ok: ok, files: files, message: message)
        try database.backups.recordDrill(id: id, drill)
        return drill
    }

    func recordBackupDrillWarned(id: String) throws {
        try database.backups.recordDrillWarned(id: id, at: now())
    }

    /// 新的资料库编号（两台 Mac 都还在用时这台换一个，备份整理第 02 张）
    static func newID() -> String { String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16).lowercased()) }

    /// 这个资料库的编号（备份整理第 01 张）：头一回要的时候随机定一个，存在核心库的设置里，跟着备份走，换 Mac 还原以后还是它。
    /// 备份照它分清是哪个资料库的（Backups+Library）
    func id() throws -> String {
        if let known = try database.setting(Self.idKey) { return known }
        let made = Self.newID()
        try database.setSetting(Self.idKey, made)
        return made
    }

    /// 自动备份算「每天几点」用的日历：资料库的时区（检查里固定）
    nonisolated var backupCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// 什么时候自动备份（第 29 张）：设置里一行 JSON；没设过、读不出来是默认的每小时
    func backupSchedule() throws -> BackupAPI.Schedule {
        guard let text = try database.setting(Self.backupScheduleKey) else { return .standard }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return (try? decoder.decode(BackupAPI.Schedule.self, from: Data(text.utf8))) ?? .standard
    }

    func setBackupSchedule(_ schedule: BackupAPI.Schedule) throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        try database.setSetting(Self.backupScheduleKey, String(decoding: try encoder.encode(schedule), as: UTF8.self))
    }

    /// 资料库真正在哪（替身、/var 这种都换成它指向的地方）：restic 在资料库里跑，看到的是这个路径，排除的写法、它说的文件都照它
    nonisolated var realRoot: URL { Self.realPath(root) }

    /// 替身都换成它指向的地方（系统的 realpath；Foundation 的 resolvingSymlinksInPath 会把 /private/var 写回 /var，和 restic 看到的对不上）。不在了就原样
    static func realPath(_ url: URL) -> URL {
        guard let resolved = realpath(url.path, nil) else { return url }
        defer { free(resolved) }
        return URL(filePath: String(cString: resolved), directoryHint: .isDirectory)
    }

    /// 不进备份的：正在用的数据库、能重新下载或重建的几样（照 realRoot 写）
    nonisolated var notBackedUp: [URL] {
        let base = realRoot
        return [Area.database, .models, .runtimes, .cache].map { base.appending(path: $0.rawValue, directoryHint: .isDirectory) }
    }

    /// 备份到服务器时，ssh 头一回连上记下服务器的身份记在这里（第 28 张工单）：和正在用的数据库放一起、不进备份，换 Mac 还原后头一回连再记
    nonisolated var backupKnownHosts: URL {
        root.appending(path: Area.database.rawValue).appending(path: "known_hosts")
    }

    /// 恢复演练抽哪几条收藏（第 44 张）：最多 count 个文件夹，只读这几行
    func drillFolders(count: Int) throws -> [String] {
        var random = SystemRandomNumberGenerator()
        return try database.sampler.folders(count: count, using: &random)
    }

    /// 恢复演练（第 30 张）时把抽到的文件还原到这里来对，对完就删（在缓存里，不进备份）
    nonisolated var backupDrillFolder: URL {
        root.appending(path: Area.cache.rawValue).appending(path: "恢复演练", directoryHint: .isDirectory)
    }

    /// restic 的缓存放这里（能重建）
    nonisolated var backupCache: URL {
        root.appending(path: Area.cache.rawValue).appending(path: "restic", directoryHint: .isDirectory)
    }

    /// 给 数据库/ 最外层的每个库（.sqlite）拍一份完整一致的快照，放进 .备份快照/（原来有的先清掉）。
    /// 另开一个连接用 SQLite 的 VACUUM INTO 拍：库是 WAL 写法，拍的时候收件照常写，不在这个 actor 里排队等
    nonisolated func snapshotDatabases() throws -> URL {
        let folder = root.appending(path: Self.backupSnapshot, directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true  // 时间机器不用备份它：一会儿就删
        var marked = folder
        try marked.setResourceValues(values)
        let databases = root.appending(path: Area.database.rawValue, directoryHint: .isDirectory)
        let files = try FileManager.default.contentsOfDirectory(at: databases, includingPropertiesForKeys: nil).filter { $0.pathExtension == "sqlite" }
        for file in files {
            let copy = try SQLite(path: file.path)
            try copy.execute("VACUUM INTO ?", [.text(folder.appending(path: file.lastPathComponent).path)])
        }
        return folder
    }
}
