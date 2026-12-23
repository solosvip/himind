import Foundation
import Shared

// 「整理备份」里选了从备份删除的（备份整理第 06 张）在核心库里的那几样：哪些到期限了、哪些同名的不能碰、删到哪一步、删完改账。
// 删是不能撤的事，所以到期限的还要一样样对过才算：整条都定了删、没有又重新下载、没有在等的恢复。
// 彻底删除的整条收藏（备份整理第 07 张）整个文件夹一起删；这个文件夹又回到资料库了的不删。
struct EraseRecords {
    /// 一个备份位置里这回要删的
    struct Work: Sendable {
        var targets: [BackupErase.Target] = []
        /// 没要删的几处：名字 → 最后在哪几份
        var spared: [String: [String]] = [:]
        /// 核心库看来里面的全要删的文件夹（本机那个文件夹空不空另看）
        var whole: Set<String> = []
        /// 要删的里面拖进来的文件：收藏文件夹 → 它的唯一编号（同名的要照它认，见 Backups.draggedCopies）
        var dragged: [String: String] = [:]
        /// 这会儿不能删，为什么
        var blocked: String?
    }

    private let database: SQLite
    init(_ database: SQLite) { self.database = database }

    /// 本机没有、也没在下的
    private static let absent = "('remote', 'gone')"

    /// 有没有到了期限的、删到一半的（后台每分钟看一回，没有就不细查）
    func any(at now: Date) throws -> Bool {
        try !database.rows("SELECT 1 WHERE EXISTS (SELECT 1 FROM backup_differences WHERE decision = 'delete' AND due <= ?) OR EXISTS (SELECT 1 FROM backup_places WHERE erasing = 1)",
                           [.text(CoreDatabase.timestamp(now))]).isEmpty
    }

    // 从备份删除是照文件夹名把每一份里的都去掉。旧 Mac 撞了名并过来、还没取回的（记着备份里原来叫什么，from_folder），
    // 照它现在的名字删会删到别的文件，照原来的名字删又会连这台同名的一起删掉：两头都不删（选的时候就拦，TidyRecords.refuses，这里再挡一道）。
    private static let apart = """
        json_extract(d.record, '$.from_folder') IS NULL AND d.folder NOT IN (
          SELECT json_extract(record, '$.from_folder') FROM backup_differences WHERE json_extract(record, '$.from_folder') IS NOT NULL)
        """

    /// 到了期限、对得上的；在这个位置里已经删到一半的（erasing）不管后来怎样都接着删完（整条收藏的文件夹又回到资料库了的除外）
    func targets(_ destination: String, at now: Date) throws -> [BackupErase.Target] {
        try database.rows("""
            SELECT d.id, d.folder, d.file, d.bytes, COALESCE(p.last_time, p.time) FROM backup_places AS p JOIN backup_differences AS d ON d.id = p.difference
            WHERE p.destination = ?1 AND \(Self.apart)
              AND ((d.kind = 'gone' AND d.file != '') OR (d.kind = 'purged' AND d.file = '' AND NOT EXISTS (SELECT 1 FROM items WHERE items.folder = d.folder)))
              AND (p.erasing = 1 OR (
              d.decision = 'delete' AND d.due <= ?2
              AND NOT EXISTS (SELECT 1 FROM backup_differences AS other WHERE other.folder = d.folder AND other.kind IN ('gone', 'purged') AND other.decision IS NOT 'delete')
              AND NOT EXISTS (
                SELECT 1 FROM files JOIN items ON items.id = item_id WHERE items.folder = d.folder AND state NOT IN \(Self.absent)
                  AND (kind = 'video') = (d.file LIKE '视频/%') AND CASE WHEN d.url = '' THEN name = substr(d.file, 4) ELSE files.url = d.url END)
            )) ORDER BY d.id
            """, [.text(destination), .text(CoreDatabase.timestamp(now))]).compactMap { row in
            guard let id = row[0].integer, let folder = row[1].text, let file = row[2].text, let time = row[4].text else { return nil }
            return .init(id: id, folder: folder, file: file, bytes: row[3].integer, time: time)
        }
    }

    /// 还有在等恢复的、没恢复成的：先恢复、再备份、最后删除
    func blocked() throws -> String? {
        let count = try database.rows("SELECT COUNT(DISTINCT folder) FROM backup_differences WHERE decision = 'restore'").first?[0].integer ?? 0
        return count > 0 ? "有 \(count) 条收藏尚未恢复，恢复完成后再删除" : nil
    }

    func work(_ destination: String, at now: Date) throws -> Work {
        var work = Work(targets: try targets(destination, at: now))
        guard !work.targets.isEmpty else { return work }
        work.blocked = try blocked()
        let ids = Set(work.targets.map(\.id)), folders = Set(work.targets.map(\.folder))
        // 整个文件夹能删：核心库里有这条收藏，里面没有一个存着的、在下的，记着的差异也全在这回里
        var items: Set<String> = []
        for row in try database.rows("SELECT folder FROM items") { if let folder = row[0].text, folders.contains(folder) { items.insert(folder) } }
        var whole = Set(work.targets.filter { items.contains($0.folder) || $0.whole }.map(\.parent))
        for row in try database.rows("""
            SELECT DISTINCT folder, kind = 'video' FROM files JOIN items ON items.id = item_id
            WHERE state NOT IN \(Self.absent) AND folder IN (SELECT folder FROM backup_differences WHERE kind = 'gone')
            """) {
            if let folder = row[0].text { whole.remove("/" + folder + "/" + (row[1].integer == 1 ? "视频" : "图片")) }
        }
        for row in try database.rows("SELECT id, folder, file FROM backup_differences WHERE file != ''") {
            guard let id = row[0].integer, let folder = row[1].text, let file = row[2].text, folders.contains(folder), !ids.contains(id) else { continue }
            whole.remove(BackupErase.Target(id: id, folder: folder, file: file, time: "").parent)
        }
        work.whole = whole
        let local = """
            SELECT folder, json_extract(record, '$.items[0].source_id') FROM backup_differences
            WHERE kind = 'purged' AND file = '' AND json_extract(record, '$.local_files[0].name') IS NOT NULL
            """
        for row in try database.rows(local) {
            if let folder = row[0].text, let id = row[1].text, folders.contains(folder) { work.dragged[folder] = id }
        }
        let others = "SELECT d.id, d.folder, d.file, COALESCE(p.last_time, p.time) FROM backup_places AS p JOIN backup_differences AS d ON d.id = p.difference"
        for row in try database.rows(others + " WHERE p.destination = ?", [.text(destination)]) {
            guard let id = row[0].integer, let folder = row[1].text, let file = row[2].text, let time = row[3].text, folders.contains(folder), !ids.contains(id) else { continue }
            work.spared["/" + folder + "/" + file, default: []].append(time)
        }
        return work
    }

    /// 开始改留存版本了：从这一步起撤不了（里面那份可能已经没了）
    func begin(_ ids: [Int64], destination: String) throws {
        for id in ids { try database.execute("UPDATE backup_places SET erasing = 1 WHERE destination = ? AND difference = ?", [.text(destination), .integer(id)]) }
    }

    /// 在这个位置删好了：记下结果；哪里都没有了的那几处去掉（还有位置没比过的先留着，比到了接着删）
    func done(_ ids: [Int64], destination: String, _ erased: BackupAPI.Erased) throws {
        for id in ids {
            try database.execute("DELETE FROM backup_places WHERE destination = ? AND difference = ?", [.text(destination), .integer(id)])
            try database.execute("""
                DELETE FROM backup_differences WHERE id = ? AND decision = 'delete' AND NOT EXISTS (SELECT 1 FROM backup_places WHERE difference = backup_differences.id)
                  AND NOT EXISTS (SELECT 1 FROM backup_destinations WHERE compared_at IS NULL OR compared_at <= backup_differences.at)
                """, [.integer(id)])
        }
        try database.execute("UPDATE backup_destinations SET erased_at = ?, erased_files = ?, erased_bytes = ? WHERE id = ?",
                             [.text(CoreDatabase.timestamp(erased.at)), .integer(Int64(erased.files)), erased.bytes.map { .integer($0) } ?? .null, .text(destination)])
    }

    /// 立即删除：期限改成现在。decision 前面的加号见 TidyRecords.wholeWaiting
    static let dueNow = "UPDATE backup_differences SET due = ? WHERE folder = ? AND kind IN ('gone', 'purged') AND +decision = 'delete'"
    func now(_ folder: String, at time: Date) throws {
        try database.execute(Self.dueNow, [.text(CoreDatabase.timestamp(time)), .text(folder)])
    }
}
