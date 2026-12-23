import Foundation
import Shared

// 核心库里记着的「备份和本机哪里不一样」（备份整理第 03 张，docs/adr/0014）。三张表：
// backup_differences 一个文件（或整条收藏）一行；backup_places 它在哪个备份位置的哪一份留存版本里；backup_kept 那里有哪几份留存版本。
// 用户在 himind 里删的那几行由触发器当场记（files 的状态从存好变成只记地址），又存好了的当场去掉，不靠代码记得记；
// 彻底删除由 PurgedRecords 记，连同这条在核心库里的记录另存一份（整条恢复时照它写回）。比的时候再补上在哪里、多大。
struct BackupDifferences {
    enum Kind: String, Sendable {
        /// 用户删的，备份里还有；purged 是整条彻底删除
        case gone, purged
        /// 不是在 himind 里删的：文件不见了、坏了
        case missing, damaged
    }

    /// 一处不同
    struct Row: Sendable, Equatable {
        var id: Int64
        var folder: String
        var file: String
        var kind: Kind
        var url: String
        var bytes: Int64?
        var at: Date
        /// 备份位置 → 那一份的时间（restic 写的原样）
        var places: [String: String]
    }

    private let database: SQLite
    init(_ database: SQLite) { self.database = database }

    /// 全部，先出现的在前
    func all() throws -> [Row] {
        var places: [Int64: [String: String]] = [:]
        for row in try database.rows("SELECT difference, destination, time FROM backup_places WHERE bad = 0") {
            if let id = row[0].integer, let destination = row[1].text, let time = row[2].text { places[id, default: [:]][destination] = time }
        }
        return try database.rows("SELECT id, folder, file, kind, url, bytes, at FROM backup_differences ORDER BY id").compactMap { row in
            guard let id = row[0].integer, let folder = row[1].text, let file = row[2].text, let kind = row[3].text.flatMap(Kind.init), let url = row[4].text
            else { return nil }
            return Row(id: id, folder: folder, file: file, kind: kind, url: url, bytes: row[5].integer, at: Self.date(row[6]), places: places[id] ?? [:])
        }
    }

    /// 这几个文件夹在核心库里怎样。folders 是 restic 说的写法，文件名里带音标的字（が、é）有拆开、合着两种存法，都找一遍
    func facts(_ folders: [String]) throws -> [String: BackupCompare.Facts] {
        guard !folders.isEmpty else { return [:] }
        let spellings = folders.flatMap { [$0, $0.precomposedStringWithCanonicalMapping, $0.decomposedStringWithCanonicalMapping] }
        let marks = Array(repeating: "?", count: spellings.count).joined(separator: ",")
        let values = spellings.map(SQLite.Value.text)
        var found: [String: BackupCompare.Facts] = [:]
        for row in try database.rows("SELECT folder, updated_at FROM items WHERE folder IN (\(marks))", values) {
            guard let folder = row[0].text else { continue }
            found[folder, default: .init()].exists = true
            found[folder]?.updatedAt = Self.date(row[1])
        }
        let files = try database.rows("SELECT items.folder, files.name, files.kind, files.url, files.state, files.updated_at FROM files JOIN items ON items.id = item_id WHERE folder IN (\(marks))", values)
        for row in files {
            guard let folder = row[0].text, let name = row[1].text, let kind = row[2].text.flatMap(Contents.File.Kind.init), let url = row[3].text else { continue }
            found[folder, default: .init()].files.append(.init(place: kind.folder + "/" + name, url: url, done: row[4].text == "done", updatedAt: Self.date(row[5])))
        }
        for row in try database.rows("SELECT folder, name, sha256 FROM local_files JOIN items ON items.id = item_id WHERE folder IN (\(marks))", values) {
            guard let folder = row[0].text else { continue }
            found[folder]?.original = row[1].text
            found[folder]?.originalHash = row[2].text
        }
        for row in try database.rows("SELECT folder, file, kind, url, at FROM backup_differences WHERE folder IN (\(marks)) AND kind IN ('gone', 'purged', 'missing')", values) {
            guard let folder = row[0].text, let file = row[1].text, let url = row[3].text else { continue }
            if row[2].text == Kind.purged.rawValue { found[folder, default: .init()].purged = true; continue }
            found[folder, default: .init()].removed.append(.init(file: file, url: url, at: Self.date(row[4]), missing: row[2].text == Kind.missing.rawValue))
        }
        return found
    }

    /// 记下比出来的几处在这个备份位置的哪一份里、多大；归类以后、记以前又变了的（撤销了、又下回来了、又收藏了）不记。
    /// 整条彻底删除的照最晚的那一份；别的头一回记下以后，从哪一份取、多大都不往后改：后面几份里的可能是坏的
    /// （又坏一回、坏了以后删掉、自己放了好的回去）；「最后在哪一份」每回照旧往后记，从备份删除删到那儿。又存好了的那一处当场去掉，以后照新的那份记
    func record(_ found: [BackupCompare.Found], bytes: [String: Int64], destination: String, at time: Date) throws {
        for one in found {
            guard let size = bytes[one.path] else { continue }
            let folder = try database.rows("SELECT folder FROM items WHERE folder IN (?, ?, ?)", Self.spellings(one.place.folder)).first?[0].text
            switch one.kind {
            case .purged: if folder != nil { continue }
            case .gone: if try stored(folder, one) { continue }
            case .missing, .damaged: if folder == nil { continue }
            }
            let key: [SQLite.Value] = [.text(try known(one) ?? folder ?? one.place.folder), .text(one.place.file), .text(one.url)]
            // 发现坏了以后才备份的那些份里是坏的：头一回在这个位置记到它（后加的备份位置），不从这儿取回
            let bad = try noticed(key).map { (Restic.time(one.from) ?? .distantPast) > $0 } ?? false
            let whole = one.kind == .purged, now = SQLite.Value.text(CoreDatabase.timestamp(time))
            try database.execute("""
                INSERT INTO backup_differences (folder, file, url, kind, bytes, at, broken_at) VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT (folder, file, url) DO UPDATE SET bytes = \(whole ? "excluded.bytes" : "COALESCE(bytes, excluded.bytes)"),
                  broken_at = COALESCE(broken_at, excluded.broken_at)
                """, key + [.text(one.kind.rawValue), .integer(size), now, one.kind == .missing || one.kind == .damaged ? now : .null])
            try database.execute("""
                INSERT INTO backup_places (difference, destination, time, last_time, bad)
                SELECT id, ?, ?, ?, ? FROM backup_differences WHERE folder = ? AND file = ? AND url = ?
                ON CONFLICT (difference, destination) DO UPDATE SET last_time = excluded.last_time\(whole ? ", time = excluded.time" : "")
                """, [.text(destination), .text(one.from), .text(one.from), .integer(bad ? 1 : 0)] + key)
        }
    }

    /// 这一处是哪天发现坏的；没坏过是 nil。不看 kind：坏了以后在应用里删掉的，记成了用户删的
    private func noticed(_ key: [SQLite.Value]) throws -> Date? {
        try database.rows("SELECT broken_at FROM backup_differences WHERE folder = ? AND file = ? AND url = ? AND broken_at IS NOT NULL", key)
            .first.map { Self.date($0[0]) }
    }

    /// 本机异常的几行（路径 → 编号）：文件回来了的由 forget 去掉
    func anomalies() throws -> [(id: Int64, kind: Kind, path: String)] {
        try database.rows("SELECT id, kind, folder, file FROM backup_differences WHERE kind IN ('missing', 'damaged')").compactMap { row in
            guard let id = row[0].integer, let kind = row[1].text.flatMap(Kind.init), let folder = row[2].text, let file = row[3].text else { return nil }
            return (id, kind, folder + "/" + file)
        }
    }

    /// 本机异常里还没发过系统通知的，记上这回说了；回涉及几条收藏（一条收藏丢了几张也算一条，和整理备份里一样数）
    func tell(at time: Date) throws -> Int {
        let untold = "kind IN ('missing', 'damaged') AND told_at IS NULL"
        let count = try database.rows("SELECT COUNT(DISTINCT folder) FROM backup_differences WHERE \(untold)").first?[0].integer ?? 0
        if count > 0 { try database.execute("UPDATE backup_differences SET told_at = ? WHERE \(untold)", [.text(CoreDatabase.timestamp(time))]) }
        return Int(count)
    }

    func forget(_ ids: [Int64]) throws {
        for id in ids { try database.execute("DELETE FROM backup_differences WHERE id = ?", [.integer(id)]) }
    }

    /// 比完一个备份位置：记下比到哪一份、那里有哪几份留存版本。owned 是这台认得、以后没人要了能清的；别的只记着、不清。
    /// 每个位置都比过、哪里都没有的那几行去掉（没备份过就删了的）；已经不在这条收藏里的异常也去掉
    func compared(destination: String, snapshot: Restic.Snapshot, kept: [(time: String, owned: Bool)]) throws {
        for one in kept {
            try database.execute("INSERT INTO backup_kept (destination, time, owned) VALUES (?, ?, ?) ON CONFLICT (destination, time) DO UPDATE SET owned = MAX(owned, excluded.owned)",
                                 [.text(destination), .text(one.time), .integer(one.owned ? 1 : 0)])
        }
        try database.execute("UPDATE backup_destinations SET compared = ?, compared_at = ? WHERE id = ?",
                             [.text(snapshot.time), .text(CoreDatabase.timestamp(snapshot.date)), .text(destination)])
        try database.execute("""
            DELETE FROM backup_differences WHERE NOT EXISTS (SELECT 1 FROM backup_places WHERE difference = backup_differences.id)
              AND NOT EXISTS (SELECT 1 FROM backup_destinations WHERE compared_at IS NULL OR compared_at <= backup_differences.at)
            """)
        try database.execute("""
            DELETE FROM backup_differences WHERE kind IN ('missing', 'damaged') AND url != '' AND EXISTS (SELECT 1 FROM items WHERE items.folder = backup_differences.folder)
              AND NOT EXISTS (SELECT 1 FROM files JOIN items ON items.id = item_id WHERE items.folder = backup_differences.folder AND files.url = backup_differences.url)
            """)
    }

    /// 上回比到哪一份；没比过是 nil
    func comparedUpTo(_ destination: String) throws -> String? {
        try database.rows("SELECT compared FROM backup_destinations WHERE id = ?", [.text(destination)]).first?[0].text
    }

    /// 这个位置里已经认过的留存版本（那一份的时间）
    func kept(_ destination: String) throws -> Set<String> {
        Set(try database.rows("SELECT time FROM backup_kept WHERE destination = ?", [.text(destination)]).compactMap { $0[0].text })
    }

    /// 自己建的、里面的已经没人要了的留存版本：清旧版本时一起清
    func unwantedKept(_ destination: String) throws -> Set<String> {
        Set(try database.rows("""
            SELECT time FROM backup_kept WHERE destination = ? AND owned = 1
              AND NOT EXISTS (SELECT 1 FROM backup_places WHERE destination = backup_kept.destination AND time = backup_kept.time AND bad = 0)
            """, [.text(destination)]).compactMap { $0[0].text })
    }

    func forgetKept(_ times: Set<String>, destination: String) throws {
        for time in times { try database.execute("DELETE FROM backup_kept WHERE destination = ? AND time = ?", [.text(destination), .text(time)]) }
    }

    /// 已经记着的同一处（文件夹的写法可能不一样）
    private func known(_ one: BackupCompare.Found) throws -> String? {
        try database.rows("SELECT folder FROM backup_differences WHERE folder IN (?, ?, ?) AND file = ? AND url = ?",
                          Self.spellings(one.place.folder) + [.text(one.place.file), .text(one.url)]).first?[0].text
    }

    /// 这个文件又存好了
    private func stored(_ folder: String?, _ one: BackupCompare.Found) throws -> Bool {
        guard let folder else { return false }
        return try !database.rows("""
            SELECT 1 FROM files JOIN items ON items.id = item_id WHERE items.folder = ? AND state = 'done'
              AND CASE WHEN ? = '' THEN name = ? ELSE files.url = ? END
            """, [.text(folder), .text(one.url), .text((one.place.file as NSString).lastPathComponent), .text(one.url)]).isEmpty
    }

    private static func spellings(_ folder: String) -> [SQLite.Value] {
        [.text(folder), .text(folder.precomposedStringWithCanonicalMapping), .text(folder.decomposedStringWithCanonicalMapping)]
    }

    private static func date(_ value: SQLite.Value) -> Date { value.text.flatMap(CoreDatabase.date(from:)) ?? .distantPast }
}
