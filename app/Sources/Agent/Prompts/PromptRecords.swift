import Foundation
import Shared

/// 核心库里的提示词和它们的图、视频（提示词第 01 张；几张表怎么用写在 CoreDatabase+Migrations66）。排队在 PromptJobs，文件在 PromptFolder。
struct PromptRecords {
    let database: SQLite

    /// 存着的一条里，存文件、重来时对着看要用的几样
    struct Row: Sendable, Equatable {
        let id: Int64
        var item: Int64?
        var folder: String
        var text: String
        /// 用户改过哪几样，重来时不盖
        var edited: Set<Part>
        var starred: Bool

        /// 用户动过它：重来时没再圈出来也留着
        var mine: Bool { starred || !edited.isEmpty }
    }

    enum Part: String, Codable, Sendable { case title, category }

    /// 要存的一条；图和视频已经对上文件
    struct Entry: Sendable, Equatable {
        var finding: PromptFinding
        var media: [Medium]
        /// 在这条收藏里排第几
        var position: Int
    }

    struct Medium: Sendable, Equatable {
        var role: PromptAPI.Medium.Role
        var url: String
        var file: String?
        var width: Int?
        var height: Int?
        var seconds: Double?

        var milliseconds: Int? { seconds.map { Int(($0 * 1000).rounded()) } }
    }

    /// 出处：收藏删了也留着
    struct Origin: Sendable, Equatable {
        var source: String
        var sourceId: String
        var author: String
        var handle: String?
        var url: String
        var published: Date?
    }

    // MARK: - 列

    /// 新圈的在前；写了 only 只要那一条。废纸篓里的收藏圈出来的照样在：提示词自己一份
    func list(only one: Int64? = nil) throws -> [PromptAPI.Prompt] {
        let pictures = try one.map { [$0: try self.media(of: $0)] } ?? mediaByPrompt()
        return try database.rows("""
            SELECT id, kind, category_id, title, line, text, translation, model, refs, slots, segments, heard, folder, item_id, source, author, handle, url,
              published_at, made_at, starred_at IS NOT NULL
            FROM prompts \(one == nil ? "" : "WHERE id = ?") ORDER BY made_at DESC, item_id DESC, position, id
            """, one.map { [.integer($0)] } ?? []).compactMap { row in
            guard let id = row[0].integer, let kind = row[1].text.flatMap(PromptAPI.Kind.init), let category = row[2].integer, let text = row[5].text,
                  let folder = row[12].text, let made = row[19].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            return PromptAPI.Prompt(
                id: id, kind: kind, category: category, title: row[3].text ?? "", line: row[4].text, text: text, translation: row[6].text, model: row[7].text,
                references: Int(row[8].integer ?? 0), slots: Self.decoded(row[9]), segments: Self.decoded(row[10]),
                media: (pictures[id] ?? []).map { .init(role: $0.role, file: $0.file, url: $0.url, width: $0.width, height: $0.height, seconds: $0.seconds) },
                item: row[13].integer, source: row[14].text ?? "", author: row[15].text ?? "", handle: row[16].text, url: row[17].text ?? "",
                published: row[18].text.flatMap(CoreDatabase.date(from:)), saved: made, starred: row[20].integer == 1,
                heard: row[11].text.flatMap(PromptAPI.Heard.init), folder: folder)
        }
    }

    func categories() throws -> [PromptAPI.Category] {
        try database.rows("SELECT id, kind, name FROM prompt_categories ORDER BY kind, position, id").compactMap { row in
            guard let id = row[0].integer, let kind = row[1].text.flatMap(PromptAPI.Kind.init), let name = row[2].text else { return nil }
            return .init(id: id, kind: kind, name: name)
        }
    }

    /// 给模型看的分类表：说明一起给，「其他」不用列
    func choices() throws -> [PromptAsk.Category] {
        try database.rows("SELECT kind, name, note FROM prompt_categories WHERE rest = 0 ORDER BY kind, position, id").compactMap { row in
            guard let kind = row[0].text.flatMap(PromptAPI.Kind.init), let name = row[1].text else { return nil }
            return .init(kind: kind, name: name, note: row[2].text)
        }
    }

    /// 用过的模型名字，先用过的在前：同一个模型只有一种写法
    func models() throws -> [String] {
        try database.rows("SELECT model FROM prompts WHERE model IS NOT NULL GROUP BY model ORDER BY MIN(id)").compactMap { $0[0].text }
    }

    /// 出处照收藏现在的记：账号只有 X、Instagram、YouTube 有，别的来源账号就是名字
    func origin(of item: Int64, author: String?) throws -> Origin {
        guard let row = try database.rows("SELECT source, source_id, author_handle, url, published_at FROM items WHERE id = ?", [.integer(item)]).first,
              let source = row[0].text, let sourceId = row[1].text else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }
        let handle = row[2].text ?? "", named = [Source.x.id, Source.ins.id, Source.youtube.id].contains(source)
        return Origin(source: source, sourceId: sourceId, author: author ?? handle, handle: named && !handle.isEmpty ? handle : nil, url: row[3].text ?? "",
                      published: row[4].text.flatMap(CoreDatabase.date(from:)))
    }

    func rows(of item: Int64) throws -> [Row] { try rows("WHERE item_id = ? ORDER BY position, id", [.integer(item)]) }
    func row(_ id: Int64) throws -> Row? { try rows("WHERE id = ?", [.integer(id)]).first }

    private func rows(_ filter: String, _ values: [SQLite.Value]) throws -> [Row] {
        try database.rows("SELECT id, item_id, folder, text, edited, starred_at IS NOT NULL FROM prompts \(filter)", values).compactMap { row in
            guard let id = row[0].integer, let folder = row[2].text, let text = row[3].text else { return nil }
            return Row(id: id, item: row[1].integer, folder: folder, text: text, edited: Set(Self.decoded(row[4]) as [Part]), starred: row[5].integer == 1)
        }
    }

    // MARK: - 存

    func add(_ entry: Entry, item: Int64, origin: Origin, folder: String, by model: String, at time: Date) throws -> Int64 {
        let one = entry.finding
        let values: [SQLite.Value] = [
            .text(one.kind.rawValue), .integer(try category(one.kind, one.category)), .text(one.title), .optional(one.line), .text(one.text),
            .optional(one.translation), .optional(one.model), .integer(Int64(one.references)), .text(try Self.encoded(one.slots)),
            .text(try Self.encoded(one.segments)), .optional(one.heard?.rawValue), .text(folder), .integer(item), .integer(Int64(entry.position)),
            .text(origin.source), .text(origin.sourceId), .text(origin.author), .optional(origin.handle), .text(origin.url),
            .optional(origin.published.map(CoreDatabase.timestamp)), .text(CoreDatabase.timestamp(time)), .text(model),
        ]
        try database.execute("""
            INSERT INTO prompts (kind, category_id, title, line, text, translation, model, refs, slots, segments, heard, folder, item_id, position, source,
              source_id, author, handle, url, published_at, made_at, made_by)
            VALUES (\(Array(repeating: "?", count: values.count).joined(separator: ", ")))
            """, values)
        let id = try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0
        try setMedia(entry.media, of: id)
        return id
    }

    /// 重来时原来就有的那条：编号、星、文件夹、圈出来的时间不动，用户改过的不盖，别的换成这一回的。字没变的译文留着
    func update(_ row: Row, _ entry: Entry, by model: String) throws {
        let one = entry.finding
        try database.execute("""
            UPDATE prompts SET translation = COALESCE(?1, CASE WHEN text = ?2 THEN translation END), text = ?2, line = ?3, model = ?4, refs = ?5, slots = ?6,
              segments = ?7, heard = ?8, position = ?9, made_by = ?10
            WHERE id = ?11
            """, [.optional(one.translation), .text(one.text), .optional(one.line), .optional(one.model), .integer(Int64(one.references)),
                  .text(try Self.encoded(one.slots)), .text(try Self.encoded(one.segments)), .optional(one.heard?.rawValue), .integer(Int64(entry.position)),
                  .text(model), .integer(row.id)])
        if !row.edited.contains(.title) { try database.execute("UPDATE prompts SET title = ? WHERE id = ?", [.text(one.title), .integer(row.id)]) }
        if !row.edited.contains(.category) {
            try database.execute("UPDATE prompts SET kind = ?, category_id = ? WHERE id = ?",
                                 [.text(one.kind.rawValue), .integer(try category(one.kind, one.category)), .integer(row.id)])
        }
        // 已经拷进来的同一张图照用
        let had = Dictionary(try media(of: row.id).filter { $0.file != nil }.map { ($0.url, $0) }, uniquingKeysWith: { a, _ in a })
        try setMedia(entry.media.map { one in
            guard let kept = had[one.url] else { return one }
            return Medium(role: one.role, url: one.url, file: kept.file, width: kept.width, height: kept.height, seconds: kept.seconds)
        }, of: row.id)
    }

    func remove(_ id: Int64) throws { try database.execute("DELETE FROM prompts WHERE id = ?", [.integer(id)]) }

    func folderTaken(_ name: String) throws -> Bool { try !database.rows("SELECT 1 FROM prompts WHERE folder = ?", [.text(name)]).isEmpty }

    /// 名单里没有的归「其他」
    private func category(_ kind: PromptAPI.Kind, _ name: String) throws -> Int64 {
        let rows = try database.rows("SELECT id FROM prompt_categories WHERE kind = ? AND (name = ? OR rest = 1) ORDER BY rest LIMIT 1",
                                     [.text(kind.rawValue), .text(name)])
        guard let id = rows.first?[0].integer else { throw SQLite.Failure(description: "提示词的分类表里没有「\(PromptAsk.rest)」") }
        return id
    }

    /// 两条收藏并成一条（CoreDatabase.refresh，在删掉 other 那一行以前叫）：提示词算 item 的，接在它自己的后面；排着的一起过来
    func merge(_ other: Int64, into item: Int64) throws {
        try database.execute("""
            UPDATE prompts SET item_id = ?1, position = position + (SELECT COALESCE(MAX(position), 0) + 1 FROM prompts WHERE item_id = ?1) WHERE item_id = ?2
            """, [.integer(item), .integer(other)])
        // 哪一边标过不给其他 AI 看，并起来的都不给（收藏那一头在这以前已经合好了）
        try database.execute("UPDATE prompts SET withheld = (SELECT withheld FROM items WHERE id = ?1) WHERE item_id = ?1", [.integer(item)])
        // 有一边还排着、没成，就重来一遍：原文多了一截
        try database.execute("""
            INSERT INTO prompt_jobs (item_id, rank, state, asked_at, made, missed, none)
            SELECT ?1, rank, state, asked_at, made, missed, none FROM prompt_jobs WHERE item_id = ?2
            ON CONFLICT (item_id) DO UPDATE SET rank = MIN(rank, excluded.rank), media_until = NULL, progress = NULL,
              state = CASE WHEN 'queued' IN (state, excluded.state) THEN 'queued' ELSE state END
            """, [.integer(item), .integer(other)])
    }

    // MARK: - 图和视频

    func media(of id: Int64) throws -> [Medium] {
        try database.rows("SELECT role, url, file, width, height, milliseconds FROM prompt_media WHERE prompt_id = ? ORDER BY position", [.integer(id)])
            .compactMap(Self.medium)
    }

    private func mediaByPrompt() throws -> [Int64: [Medium]] {
        try database.rows("SELECT role, url, file, width, height, milliseconds, prompt_id FROM prompt_media ORDER BY prompt_id, position")
            .reduce(into: [:]) { found, row in
                if let id = row[6].integer, let medium = Self.medium(row) { found[id, default: []].append(medium) }
            }
    }

    private static func medium(_ row: [SQLite.Value]) -> Medium? {
        guard let role = row[0].text.flatMap(PromptAPI.Medium.Role.init), let url = row[1].text else { return nil }
        return Medium(role: role, url: url, file: row[2].text, width: row[3].integer.map(Int.init), height: row[4].integer.map(Int.init),
                      seconds: row[5].integer.map { Double($0) / 1000 })
    }

    func setMedia(_ media: [Medium], of id: Int64) throws {
        try database.execute("DELETE FROM prompt_media WHERE prompt_id = ?", [.integer(id)])
        for (position, one) in media.enumerated() {
            try database.execute("""
                INSERT INTO prompt_media (prompt_id, position, role, url, file, width, height, milliseconds) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """, [.integer(id), .integer(Int64(position)), .text(one.role.rawValue), .text(one.url), .optional(one.file),
                      .optional(one.width), .optional(one.height), .optional(one.milliseconds)])
        }
    }

    /// 收藏里已经下好、还没拷进来的几条
    func arrived() throws -> [Int64] {
        try database.rows("""
            SELECT DISTINCT prompt_id FROM prompt_media JOIN prompts ON prompts.id = prompt_id
            JOIN files ON files.item_id = prompts.item_id AND files.url = prompt_media.url AND files.state = 'done'
            WHERE prompt_media.file IS NULL ORDER BY prompt_id
            """).compactMap { $0[0].integer }
    }

    /// 有一条正等着这条收藏的这个文件
    func awaits(_ url: String, of item: Int64) throws -> Bool {
        try !database.rows("""
            SELECT 1 FROM prompt_media JOIN prompts ON prompts.id = prompt_id WHERE prompt_media.url = ? AND file IS NULL AND item_id = ? LIMIT 1
            """, [.text(url), .integer(item)]).isEmpty
    }

    /// 拷进来一个，量过了
    func setFile(_ medium: Medium, of id: Int64) throws {
        try database.execute("""
            UPDATE prompt_media SET file = ?, width = ?, height = ?, milliseconds = ? WHERE prompt_id = ? AND url = ? AND role = ? AND file IS NULL
            """, [.optional(medium.file), .optional(medium.width), .optional(medium.height), .optional(medium.milliseconds),
                  .integer(id), .text(medium.url), .text(medium.role.rawValue)])
    }

    // MARK: - JSON

    private static func encoded<Value: Encodable>(_ value: Value) throws -> String { String(decoding: try JSONEncoder().encode(value), as: UTF8.self) }

    private static func decoded<Value: Decodable>(_ value: SQLite.Value) -> [Value] {
        value.text.flatMap { try? JSONDecoder().decode([Value].self, from: Data($0.utf8)) } ?? []
    }
}

extension PromptFinding {
    /// 字不是作者打的
    var heard: PromptAPI.Heard? {
        switch origin {
        case .written: nil
        case .picture: .picture
        case .video: .video
        }
    }
}

extension SQLite.Value {
    static func optional(_ text: String?) -> Self { text.map { .text($0) } ?? .null }
    static func optional(_ number: Int?) -> Self { number.map { .integer(Int64($0)) } ?? .null }
}
