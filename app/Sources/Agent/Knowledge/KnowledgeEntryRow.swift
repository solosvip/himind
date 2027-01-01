import Foundation

// 条目存在库里的样子：几栏 JSON 各是什么、短栏怎么和用户改的合起来、分在哪几组。

/// 存着的一句原话：前后各留一小段，原文改了还找得回来
struct KeptQuote: Codable, Equatable {
    var text: String
    var before: String
    var after: String
    /// 没写是还在
    var state: Knowledge.Quote.State?
    var now: String?
    /// 原话是外文的，中文意思（一起整理时写的）
    var zh: String?

    var shown: Knowledge.Quote { .init(text: text, state: state ?? .found, now: now, zh: zh) }
}

/// 存着的一张图、一段视频：记下载地址，收藏重新抓取以后编号变了也认得
struct KeptMedia: Codable, Equatable {
    var kind: Knowledge.Media.Kind
    var n: Int
    var url: String
    var cover: String?
}

extension KnowledgeStore {
    /// 条目有名有姓的几栏；别的栏都是短栏
    static let entryFields = ["title", "summary", "stake", "body"]
    /// 用户改短栏，在用户那一格里叫「栏:用途」
    static let column = "栏:"

    /// 几个短栏：有用户的用用户的；用户添的接在后面，清空了的不写
    static func fields(_ row: OwnedRow) -> [Knowledge.Field] {
        let written = read([Knowledge.Field].self, row.row["fields"]) ?? []
        let added = row.mine.filter { mine in mine.key.hasPrefix(column) && !written.contains { column + $0.name == mine.key } }.sorted { $0.key < $1.key }
        return (written.map { .init(name: $0.name, text: row.mine[column + $0.name] ?? $0.text) }
            + added.map { .init(name: String($0.key.dropFirst(column.count)), text: $0.value) }).filter { !$0.text.isEmpty }
    }

    /// 用户改过哪几栏，和 AI 原来写的
    static func edited(_ row: OwnedRow) -> (fields: [String], written: [String: String]?) {
        let columns = row.mine.keys.filter { $0.hasPrefix(column) }.sorted()
        var written = row.written(entryFields) ?? [:]
        let fields = read([Knowledge.Field].self, row.row["fields"]) ?? []
        for key in columns { if let text = fields.first(where: { column + $0.name == key })?.text { written[String(key.dropFirst(column.count))] = text } }
        return (row.edited(entryFields) + columns.map { String($0.dropFirst(column.count)) }, written.isEmpty ? nil : written)
    }

    /// 「视频、图片」分在两组里
    static func groups(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: "、，,；;")).map { String($0.trimmingCharacters(in: .whitespaces).prefix(20)) }
            .reduce(into: []) { if !$1.isEmpty, !$0.contains($1) { $0.append($1) } }
    }

    // MARK: - 分组

    /// 各方向上回照哪一栏分的组：用户在访达里直接改了方向文件，也看得出来
    static let grouping = "knowledge_groups"

    /// 照现在那一栏分好了没有；栏换了就把这个方向的条目重分一遍
    func regroup(_ direction: DirectionFile) throws {
        guard let id = direction.id else { return }
        guard try Self.grouped(database)[id] != direction["group"] else { return }
        try database.transaction { try Self.regroup(database, direction: id, by: direction["group"]) }
    }

    private static func grouped(_ database: SQLite) throws -> [String: String] {
        read([String: String].self, try database.rows("SELECT value FROM settings WHERE key = ?", [.text(grouping)]).first?[0]) ?? [:]
    }

    fileprivate static func regroup(_ database: SQLite, direction: String, by group: String?) throws {
        var known = try grouped(database)
        if known[direction] != group {
            known[direction] = group
            try database.execute("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
                [.text(grouping), try json(known)])
        }
        try database.execute("DELETE FROM kb_entry_groups WHERE direction = ?", [.text(direction)])
        guard let group else { return }
        for row in try database.rows("SELECT id, fields, mine FROM kb_entries WHERE direction = ? AND aside_at IS NULL AND removed_at IS NULL",
            [.text(direction)]) {
            try file(database, row[0].text ?? "", direction, fields(OwnedRow(["fields": row[1], "mine": row[2]])).first { $0.name == group }?.text)
        }
    }

    fileprivate static func file(_ database: SQLite, _ entry: String, _ direction: String, _ text: String?) throws {
        for name in groups(text ?? "") {
            try database.execute("INSERT OR IGNORE INTO kb_entry_groups (direction, name, entry) VALUES (?, ?, ?)",
                [.text(direction), .text(name), .text(entry)])
        }
    }
}

extension KnowledgeTurn {
    /// 这个条目改了栏、移出去、收起来、重拆了：重新归组
    func regroup(_ entry: String) throws {
        try database.execute("DELETE FROM kb_entry_groups WHERE entry = ?", [.text(entry)])
        guard let row = try row(.entries, entry), row["removed_at"] ?? .null == .null, row["aside_at"] ?? .null == .null,
            let direction = row["direction"]?.text,
              let group = try group(direction) else { return }
        try KnowledgeStore.file(database, entry, direction, KnowledgeStore.fields(OwnedRow(row)).first { $0.name == group }?.text)
    }

    /// 方向换了照哪一栏分组：它的条目全部重分
    func regroup(direction: String) throws { try KnowledgeStore.regroup(database, direction: direction, by: directions.file(direction)?["group"]) }
}
