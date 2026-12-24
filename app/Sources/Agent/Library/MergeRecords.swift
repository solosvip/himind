import Foundation

// 旧 Mac 多存的收藏（备份整理第 11 张，Backups+Merge）：从备份里取出来的它那份数据库（old）里，比出这台没有的几条，
// 照彻底删除时另存的样子（PurgedRecords.parts）记成整理备份里选了恢复的整条收藏（kind 是 purged、file 是空的、decision 是 restore），
// 记着从哪个位置的哪一份取（backup_places）。另存的那份多两段：merge 写从哪台来（恢复时没有的分类、原因新建，Library+Merge），
// avatars 写作者的头像地址（这台没见过的人恢复时排队下载）。恢复照「从备份恢复」那条路走（Library+Tidy 的 takeBack）。
struct MergeRecords {
    private let database: SQLite
    init(_ database: SQLite) { self.database = database }

    /// 旧 Mac 那份里的一条
    struct Candidate: Equatable, Sendable {
        /// 在旧 Mac 那份里的编号
        var id: Int64
        var source: String
        var title: String
        var folder: String
        /// 拖进来的文件（视频、图片、文件）：文件夹名只在一台 Mac 上避重名，认它看内容
        var local = false
    }

    /// old 里多存的，新存的在前：在旧 Mac 不在废纸篓、补全过的（只存了链接的没有文件夹，取不回来）、after 以后才存的；
    /// 这台没有同一条（同一个来源编号、对话里同一条、同一个文件夹；拖进来的文件不看文件夹、看内容），也没彻底删除过、没记着要并入（另存的那份还在）
    func candidates(in old: SQLite, after: Date?) throws -> [Candidate] {
        let since = after.map { CoreDatabase.timestamp($0) } ?? ""
        let rows = try old.rows("""
            SELECT id, source, source_id, folder, lead FROM items WHERE trashed_at IS NULL AND needs_completion = 0 AND saved_at > ?
            ORDER BY saved_at DESC, id DESC
            """, [.text(since)])
        return try rows.compactMap { row in
            guard let id = row[0].integer, let source = row[1].text, let sourceId = row[2].text, let folder = row[3].text else { return nil }
            let members = try old.rows("SELECT member_id FROM item_members WHERE item_id = ?", [.integer(id)]).compactMap { $0[0].text }
            // 旧 Mac 的数据库可能还没有这张表，那就没有拖进来的文件
            let original = (try? old.rows("SELECT bytes, sha256 FROM local_files WHERE item_id = ?", [.integer(id)]))?.first
            let local = original != nil, hash = original?[1].text
            guard try !known(source: source, sourceId: sourceId, folder: folder, members: members, local: local, sha256: hash) else { return nil }
            return Candidate(id: id, source: source, title: TidyRecords.title(row[4].text ?? ""), folder: folder, local: local)
        }
    }

    /// 这台有这一条，或者彻底删除过、已经记着要并入。local 是拖进来的文件：两边都记过校验值、一样的当场认得出是同一个；
    /// 认不出的先记成要取回的，取回来逐字节比（Library.alreadyHere）
    private func known(source: String, sourceId: String, folder: String, members: [String], local: Bool, sha256: String?) throws -> Bool {
        let folders = SQLite.Value.integer(local ? 0 : 1), hash = sha256.map(SQLite.Value.text) ?? .null
        let same = "SELECT 1 FROM items WHERE (source = ? AND source_id = ?) OR (folder = ? AND ?)"
        if try !database.rows(same, [.text(source), .text(sourceId), .text(folder), folders]).isEmpty {
            return true
        }
        if try !database.rows("SELECT 1 FROM local_files WHERE sha256 = ?", [hash]).isEmpty { return true }
        if !members.isEmpty {
            let marks = Array(repeating: "?", count: members.count).joined(separator: ", ")
            let same = try database.rows("SELECT 1 FROM item_members JOIN items ON items.id = item_id WHERE source = ? AND member_id IN (\(marks)) LIMIT 1",
                                         [.text(source)] + members.map { .text($0) })
            if !same.isEmpty { return true }
        }
        return try !database.rows("""
            SELECT 1 FROM backup_differences WHERE kind = 'purged' AND file = '' AND ((folder = ?1 AND ?4)
              OR (json_extract(record, '$.items[0].source') = ?2 AND json_extract(record, '$.items[0].source_id') = ?3)
              OR json_extract(record, '$.local_files[0].sha256') = ?5)
            """, [.text(folder), .text(source), .text(sourceId), folders, hash]).isEmpty
    }

    /// 记成选了恢复的整条收藏，从 destination 里 time 那一份取；回记了几条（同一个文件夹已经记着的跳过）。
    /// 拖进来的文件同一个文件夹名可能是另一个文件（这台现有的、删过的、刚记下的）：free 给一个没人用的名字记，取的时候照旧 Mac 那边的取
    func queue(_ found: [Candidate], from old: SQLite, name: String, destination: String, time: String, at now: Date,
               free: (String) throws -> String) throws -> Int {
        var queued = 0
        let from = String(decoding: try JSONEncoder().encode(name), as: UTF8.self)
        for one in found {
            var parts = try PurgedRecords.parts(of: one.id, in: old)
            parts.append("\"merge\":\(from)")
            let avatars = try old.rows("""
                SELECT json_group_array(json_object('source', avatars.source, 'author_id', avatars.author_id, 'url', avatars.url))
                FROM avatars JOIN items ON items.source = avatars.source AND items.author_id = avatars.author_id WHERE items.id = ?
                """, [.integer(one.id)])
            parts.append("\"avatars\":\(avatars.first?[0].text ?? "[]")")
            let folder = one.local ? try free(one.folder) : one.folder
            if folder != one.folder {
                let theirs = String(decoding: try JSONEncoder().encode(one.folder), as: UTF8.self)
                parts.append("\"from_folder\":\(theirs)")
            }
            let taken = "SELECT 1 FROM backup_differences WHERE folder = ? AND file = '' AND url = ''"
            guard try database.rows(taken, [.text(folder)]).isEmpty else { continue }
            try database.execute("INSERT INTO backup_differences (folder, file, url, kind, at, record, decision) VALUES (?, '', '', 'purged', ?, ?, 'restore')",
                                 [.text(folder), .text(CoreDatabase.timestamp(now)), .text("{" + parts.joined(separator: ",") + "}")])
            try database.execute("INSERT INTO backup_places (difference, destination, time) VALUES (last_insert_rowid(), ?, ?)",
                                 [.text(destination), .text(time)])
            queued += 1
        }
        return queued
    }

    /// 另存的那份是不是并入的：恢复前先把没有的分类、原因建好（Library+Merge）
    static func isMerge(_ record: String) -> Bool {
        (try? JSONSerialization.jsonObject(with: Data(record.utf8)) as? [String: Any])?["merge"] is String
    }

    /// 并入的那份里记着的分类（名字、上一层的名字，最上层是空字）、原因的名字
    static func names(_ record: String) -> (categories: [(name: String, parent: String)], reasons: [String], source: String) {
        guard let value = try? JSONSerialization.jsonObject(with: Data(record.utf8)) as? [String: Any] else { return ([], [], "") }
        let categories = (value["categories"] as? [[String: Any]] ?? []).compactMap { one in
            (one["name"] as? String).map { (name: $0, parent: one["parent"] as? String ?? "") }
        }
        let reasons = (value["reasons"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        return (categories, reasons, (value["items"] as? [[String: Any]])?.first?["source"] as? String ?? "")
    }
}
