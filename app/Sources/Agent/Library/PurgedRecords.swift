import Foundation

// 彻底删除的收藏在核心库里另存的那份（备份整理第 03、07 张）：彻底删除时照核心库记下（note），整条恢复时照它写回（revive）。
// 存在 backup_differences 里这条收藏整条的那一行（file 是空的）的 record 里，是一段 JSON：
// items、item_members、files、item_categories、local_files（拖进来的文件才有）各表原样的几行（栏名照当时的表），categories 是它在的分类的名字、上一层的名字（最上层是空字，
// 待定第 150 张以后才记：不同的上一层下面可以同名）和放进去的时间，
// reasons 是记着的收藏原因的名字和时间（第 14 张），reason_touches 是用户动没动过。
// 写的和读的都在这里：改了哪张表要另存什么，两边一起改。
struct PurgedRecords {
    private let database: SQLite
    init(_ database: SQLite) { self.database = database }

    /// 记着的分类（one.value）是现在的哪一个：名字一样，上一层的名字也一样；待定第 150 张以前记的没有上一层，只认名字。
    /// 不同的几套里可以同名：认 ?1 这条收藏的来源用的那一套（ItemCategories+Sets）
    private static let sameCategory = """
        categories.name = json_extract(one.value, '$.name') AND (json_type(one.value, '$.parent') IS NULL
          OR COALESCE((SELECT above.name FROM categories AS above WHERE above.id = categories.parent_id), '') = json_extract(one.value, '$.parent'))
          AND categories.source IS (SELECT \(ItemCategories.setSQL("source")) FROM items WHERE id = ?1)
        """

    /// 彻底删除这几条之前（ItemTrash.delete 的同一次写里）：记一行整条的，连同核心库里的记录。一个备份位置都没有时不记。
    /// 这条收藏的本机异常一起去掉：收藏都没了，整条恢复、整条从备份删除时一起处理
    func note(_ items: [Int64], at time: Date) throws {
        guard try !database.rows("SELECT 1 FROM backup_destinations LIMIT 1").isEmpty else { return }
        for item in items {
            let record = "{" + (try Self.parts(of: item, in: database)).joined(separator: ",") + "}"
            try database.execute("""
                INSERT INTO backup_differences (folder, file, url, kind, at, record) SELECT folder, '', '', 'purged', ?, ? FROM items WHERE id = ?
                ON CONFLICT (folder, file, url) DO UPDATE SET at = excluded.at, record = excluded.record, kind = excluded.kind
                """, [.text(CoreDatabase.timestamp(time)), .text(record), .integer(item)])
            try database.execute("DELETE FROM backup_differences WHERE folder = (SELECT folder FROM items WHERE id = ?) AND kind IN ('missing', 'damaged')", [.integer(item)])
        }
    }

    /// 一条收藏另存的那份的几段（"items":[…] 这样一段一段）：这台的核心库彻底删除时用，旧 Mac 的数据库并入时也用（备份整理第 11 张，MergeRecords）
    static func parts(of item: Int64, in database: SQLite) throws -> [String] {
        var record: [String] = []
        for (table, key) in [("items", "id"), ("item_members", "item_id"), ("files", "item_id"), ("item_categories", "item_id"), ("local_files", "item_id")] {
            let columns = try database.rows("SELECT name FROM pragma_table_info('\(table)')").compactMap { $0[0].text }
            // 旧 Mac 的数据库可能还没有这张表
            guard !columns.isEmpty else {
                record.append("\"\(table)\":[]")
                continue
            }
            let fields = columns.map { "'\($0)', \($0)" }.joined(separator: ", ")
            let rows = try database.rows("SELECT json_group_array(json_object(\(fields))) FROM \(table) WHERE \(key) = ?", [.integer(item)])
            record.append("\"\(table)\":\(rows.first?[0].text ?? "[]")")
        }
        // 分类的编号以后可能给了别的分类：另记名字和上一层的名字，恢复时照它们放回
        let named = try database.rows("""
            SELECT json_group_array(json_object('name', categories.name, 'parent', COALESCE(above.name, ''), 'added_at', item_categories.added_at))
            FROM item_categories JOIN categories ON categories.id = item_categories.category_id
            LEFT JOIN categories AS above ON above.id = categories.parent_id WHERE item_categories.item_id = ?
            """, [.integer(item)])
        record.append("\"categories\":\(named.first?[0].text ?? "[]")")
        let reasons = try database.rows("""
            SELECT json_group_array(json_object('name', reasons.name, 'added_at', item_reasons.added_at))
            FROM item_reasons JOIN reasons ON reasons.id = item_reasons.reason_id WHERE item_reasons.item_id = ?
            """, [.integer(item)])
        record.append("\"reasons\":\(reasons.first?[0].text ?? "[]")")
        let touched = try database.rows("SELECT json_group_array(touched_at) FROM reason_touches WHERE item_id = ?", [.integer(item)])
        record.append("\"reason_touches\":\(touched.first?[0].text ?? "[]")")
        return record
    }

    /// 资料库里又有这一条了（同一个来源，编号或者对话里的哪一条对得上）
    func recollected(_ record: String) throws -> Bool {
        try !database.rows("""
            SELECT 1 FROM items, json_each(?1, '$.items') AS one WHERE items.source = json_extract(one.value, '$.source')
              AND (items.source_id = json_extract(one.value, '$.source_id') OR items.id IN (
                SELECT item_id FROM item_members WHERE member_id IN (SELECT json_extract(value, '$.member_id') FROM json_each(?1, '$.item_members'))))
            """, [.text(record)]).isEmpty
    }

    /// 另存的那份里拖进来的原件叫什么、多大、校验值（没算过的是 nil）；不是拖进来的文件是 nil
    func original(_ record: String) throws -> (name: String, bytes: Int64, sha256: String?)? {
        let columns = "json_extract(value, '$.name'), json_extract(value, '$.bytes'), json_extract(value, '$.sha256')"
        return try database.rows("SELECT \(columns) FROM json_each(?, '$.local_files')", [.text(record)]).first.flatMap { row in
            guard let name = row[0].text, let bytes = row[1].integer else { return nil }
            return (name, bytes, row[2].text)
        }
    }

    /// 另存的那份改成放回 folder 这个文件夹
    func moved(_ record: String, to folder: String) throws -> String {
        try database.rows("SELECT json_set(?, '$.items[0].folder', ?)", [.text(record), .text(folder)]).first?[0].text ?? record
    }

    /// 彻底删除以后才算出来的原件校验值，记进另存的那份
    func setHash(_ sha256: String, folder: String) throws {
        try database.execute("""
            UPDATE backup_differences SET record = json_set(record, '$.local_files[0].sha256', ?) WHERE kind = 'purged' AND file = '' AND folder = ?
            """, [.text(sha256), .text(folder)])
    }

    /// 这台彻底删除过的整条收藏（except 那一行、并过来还没取回的不算）
    private static let deletedHere = """
        SELECT 1 FROM backup_differences WHERE kind = 'purged' AND file = '' AND id != ? AND json_extract(record, '$.merge') IS NULL
        """

    /// 这台彻底删除过的拖进来的文件里有没有内容是这个校验值的
    func holds(sha256: String, except id: Int64) throws -> Bool {
        let same = Self.deletedHere + " AND json_extract(record, '$.local_files[0].sha256') = ?"
        return try !database.rows(same, [.integer(id), .text(sha256)]).isEmpty
    }

    /// 有没有一样大的：有才值得把取回来的那一份整个读一遍算校验值
    func holds(bytes: Int64, except id: Int64) throws -> Bool {
        let same = Self.deletedHere + " AND json_extract(record, '$.local_files[0].bytes') = ?"
        return try !database.rows(same, [.integer(id), .integer(bytes)]).isEmpty
    }

    /// 照另存的那份把整条收藏写回核心库，回它的编号。at 是什么时候彻底删除的。
    /// 编号另起一个（原来的可能已经给了新存的那条）；放回废纸篓外面。只写另存时有的栏，之后才加的栏照默认的。
    /// present 是取回来的文件夹里有的图片、视频（「图片/1.webp」）：在的算单独下载（用户自己要回来的，以后关来源、整批删都不动它）；
    /// 记着存好了、备份里却没有的（备份以后才下的）改成只记地址；缩略图重做。
    /// 分类照名字放回还在的那几个；早先另存的只记了分类编号，那个分类在删除以前就建了才算同一个。列表信息、要搜的字由 Library 照原始数据补
    func revive(_ record: String, at: String, present: Set<String>) throws -> Int64 {
        let value = SQLite.Value.text(record)
        let extracted = { (columns: [String]) in columns.map { "json_extract(value, '$.\($0)')" }.joined(separator: ", ") }
        let items = try columns("items", in: record, at: "$.items[0]").filter { !["id", "trashed_at", "archived"].contains($0) }
        try database.execute("INSERT INTO items (\(items.joined(separator: ", "))) SELECT \(extracted(items)) FROM json_each(?, '$.items') LIMIT 1", [value])
        let item = try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0
        try database.execute("INSERT INTO item_members (item_id, member_id) SELECT ?, json_extract(value, '$.member_id') FROM json_each(?, '$.item_members')",
                             [.integer(item), value])
        let files = try columns("files", in: record, at: "$.files[0]").filter { !["item_id", "state", "single", "thumbnail", "thumbnail_version"].contains($0) }
        if !files.isEmpty {
            let presentList = String(decoding: try JSONEncoder().encode(present.sorted()), as: UTF8.self)
            let here = "(CASE json_extract(value, '$.kind') WHEN 'video' THEN '视频/' ELSE '图片/' END || json_extract(value, '$.name')) IN (SELECT value FROM json_each(?3))"
            try database.execute("""
                INSERT INTO files (item_id, state, single, thumbnail, \(files.joined(separator: ", ")))
                SELECT ?1, CASE WHEN json_extract(value, '$.state') = 'done' AND NOT \(here) THEN 'remote' ELSE json_extract(value, '$.state') END,
                  CASE WHEN json_extract(value, '$.state') = 'done' AND \(here) THEN 1 ELSE COALESCE(json_extract(value, '$.single'), 0) END,
                  0, \(extracted(files))
                FROM json_each(?2, '$.files')
                """, [.integer(item), value, .text(presentList)])
        }
        // 拖进来的文件：原件叫什么、多大记回去，详情和打开照它找原件
        let original = try columns("local_files", in: record, at: "$.local_files[0]").filter { $0 != "item_id" }
        if !original.isEmpty {
            let names = original.joined(separator: ", ")
            try database.execute("INSERT INTO local_files (item_id, \(names)) SELECT ?, \(extracted(original)) FROM json_each(?, '$.local_files') LIMIT 1",
                                 [.integer(item), value])
        }
        let hasNames = try database.rows("SELECT json_type(?, '$.categories')", [value]).first?[0].text != nil
        try database.execute("""
            INSERT OR IGNORE INTO item_categories (category_id, item_id, added_at)
            SELECT categories.id, ?1, json_extract(one.value, '$.added_at') FROM json_each(?2, ?3) AS one JOIN categories ON \(hasNames
                ? Self.sameCategory : "categories.id = json_extract(one.value, '$.category_id') AND categories.created_at <= ?4")
            """, hasNames ? [.integer(item), value, .text("$.categories")] : [.integer(item), value, .text("$.item_categories"), .text(at)])
        // 记着哪几个原因，照名字放回；第 14 张以前存的没有这两样，什么都不放
        try database.execute("""
            INSERT OR IGNORE INTO item_reasons (reason_id, item_id, added_at)
            SELECT reasons.id, ?1, json_extract(one.value, '$.added_at') FROM json_each(?2, '$.reasons') AS one
            JOIN reasons ON reasons.name = json_extract(one.value, '$.name')
            """, [.integer(item), value])
        try database.execute("INSERT OR IGNORE INTO reason_touches (item_id, touched_at) SELECT ?1, value FROM json_each(?2, '$.reason_touches')",
                             [.integer(item), value])
        // 旧 Mac 并入的（备份整理第 11 张）记着作者的头像地址：这台没见过的人排队下载。作者编号要当文件名用，只收字母、数字、-、_
        try database.execute("""
            INSERT INTO avatars (source, author_id, url, state, updated_at)
            SELECT json_extract(value, '$.source'), json_extract(value, '$.author_id'), json_extract(value, '$.url'), 'pending', ?2
            FROM json_each(?1, '$.avatars')
            WHERE json_extract(value, '$.url') IS NOT NULL AND json_extract(value, '$.author_id') != ''
              AND json_extract(value, '$.author_id') NOT GLOB '*[^A-Za-z0-9_-]*'
            ON CONFLICT DO NOTHING
            """, [value, .text(at)])
        return item
    }

    /// 这张表现在的栏里，另存的那份（path 那一行）也有的
    private func columns(_ table: String, in record: String, at path: String) throws -> [String] {
        let saved = Set(try database.rows("SELECT key FROM json_each(?, ?)", [.text(record), .text(path)]).compactMap { $0[0].text })
        return try database.rows("SELECT name FROM pragma_table_info('\(table)')").compactMap { $0[0].text }.filter(saved.contains)
    }
}
