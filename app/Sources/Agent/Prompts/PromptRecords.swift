import Foundation
import Shared

/// 核心库里的提示词和它们的图、视频（提示词第 01 张；几张表怎么用写在 CoreDatabase+Migrations66）。排队在 PromptJobs，文件在 Library+PromptFiles，用户改的在 PromptChanges。
struct PromptRecords {
    let database: SQLite

    /// 存着的一条里，存文件、重来时对着看要用的几样
    struct Row: Sendable, Equatable {
        let id: Int64
        let kind: PromptAPI.Kind
        var item: Int64?
        var folder: String
        var text: String
        /// 用户改过哪几样，重来时不盖
        var edited: Set<Part>
        var starred: Bool
        /// 在废纸篓里：重来时没再圈出来也留着，圈出来了也还在废纸篓里
        var trashed: Bool

        /// 用户动过它：重来时没再圈出来也留着
        var mine: Bool { starred || !edited.isEmpty }
    }

    enum Part: String, Codable, Sendable { case title, category, picture }

    /// 整理时模型说的一样：照它做出来的图、视频，要喂给 AI 的参考图。它看不见图，配图（PromptMatch）只拿它当参考
    struct Said: Codable, Sendable, Equatable {
        var role: PromptAPI.Medium.Role
        var url: String
    }

    /// 要存的一条；图和视频已经对上文件
    struct Entry: Sendable, Equatable {
        var finding: PromptFinding
        var media: [Medium]
        /// 在这条收藏里排第几
        var position: Int

        var said: [Said] { media.map { Said(role: $0.role, url: $0.url) } }
    }

    struct Medium: Sendable, Equatable {
        var role: PromptAPI.Medium.Role
        var url: String
        var file: String?
        var width: Int?
        var height: Int?
        var seconds: Double?
        /// 裁掉图自己带的整圈白边以后剩下的那一块；没有白边的是 nil
        var crop: WhiteMargin.Crop?
        /// 从拼图里切出来的一格：是 url 那张图的哪一块，照转正以后的原图数；整张的是 nil
        var tile: PictureTiles.Tile?

        /// 认是不是同一样：同一张拼图里能有好几格
        struct Key: Hashable { let url: String, tile: String? }
        var key: Key { Key(url: url, tile: tile?.text) }

        var milliseconds: Int? { seconds.map { Int(($0 * 1000).rounded()) } }
        /// 换了文件、裁法变了就不一样：窗口照它认手里那张还算不算数
        var version: String {
            String(KnowledgeTable.digest(([url, file ?? "", crop?.text ?? ""] + (tile.map { [$0.text] } ?? [])).joined(separator: "\n")).prefix(12))
        }

        /// 视频摊成胶片要的一格格画面；不是视频、量不出多长的没有
        func spans(_ segments: [PromptAPI.Segment]) -> [PromptFrames.Span] {
            guard role == .video, file != nil, let seconds, let width, let height else { return [] }
            return PromptFrames.spans(seconds: seconds, width: width, height: height, segments: segments)
        }

        /// 给窗口的：还没下下来的没有地址；视频没有小图，有一格格画面。before 是排在它前面的那一样
        func shown(of id: Int64, at n: Int, _ segments: [PromptAPI.Segment], before: Medium?) -> PromptAPI.Medium {
            func address(_ small: Bool) -> String? { file == nil ? nil : ListImage.prompt(id: id, n: n, small: small, version: version)?.string }
            let size = crop.map { ($0.width, $0.height) } ?? width.flatMap { width in height.map { (width, $0) } }
            let small = role == .video ? nil : size.flatMap { size in address(true).map { PromptAPI.Small(src: $0, width: size.0, height: size.1) } }
            let frames = spans(segments).compactMap { span in
                ListImage.frame(id: id, n: n, span, version: version).map {
                    PromptAPI.Frame(at: Double(span.lowerBound + span.upperBound) / 2000, src: $0.string)
                }
            }
            return .init(role: role, file: file, url: url, width: width, height: height, seconds: seconds, src: address(false), small: small,
                         frames: frames.isEmpty ? nil : frames, sheet: tile == nil && before?.tile != nil && before?.url == url ? true : nil)
        }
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

    /// 新圈的在前；写了 only 只要那几条。在废纸篓里的提示词也给，写着什么时候放进去的；收藏在废纸篓里的照样在：提示词自己一份
    func list(only ids: [Int64]? = nil) throws -> [PromptAPI.Prompt] {
        let pictures = try mediaByPrompt(ids), steps = try steps(ids)
        return try database.rows("""
            SELECT id, kind, category_id, title, line, text, translation, model, refs, slots, segments, heard, folder, item_id, source, author, handle, url,
              published_at, made_at, starred_at IS NOT NULL, trashed_at, edited, collection, chinese
            FROM prompts \(Self.only("id", ids)) ORDER BY made_at DESC, item_id DESC, position, id
            """, Self.bound(ids)).compactMap { row in
            guard let id = row[0].integer, let kind = row[1].text.flatMap(PromptAPI.Kind.init), let category = row[2].integer, let text = row[5].text,
                  let folder = row[12].text, let made = row[19].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            let segments: [PromptAPI.Segment] = Self.decoded(row[10]), edited: [Part] = Self.decoded(row[22]), chinese = Self.chinese(row[24])
            let media = pictures[id] ?? []
            return PromptAPI.Prompt(
                id: id, kind: kind, category: category, filed: edited.contains(.category) ? true : nil,
                title: row[3].text ?? "", line: row[4].text, text: text, foreign: PromptSheet.isForeign(text) ? true : nil,
                chinese: chinese, translation: row[6].text == chinese?.text ? nil : row[6].text, model: row[7].text,
                references: Int(row[8].integer ?? 0), slots: Self.decoded(row[9]), segments: segments,
                media: media.indices.map { media[$0].shown(of: id, at: $0 + 1, segments, before: $0 > 0 ? media[$0 - 1] : nil) },
                item: row[13].integer, source: row[14].text ?? "", author: row[15].text ?? "", handle: row[16].text, url: row[17].text ?? "",
                published: row[18].text.flatMap(CoreDatabase.date(from:)), saved: made, starred: row[20].integer == 1,
                heard: row[11].text.flatMap(PromptAPI.Heard.init), folder: folder, collection: row[23].text,
                steps: steps[id], trashed: row[21].text.flatMap(CoreDatabase.date(from:)))
        }
    }

    /// 自带的都带着给模型看的说明（「其他」除外），用户建的没有
    func categories() throws -> [PromptAPI.Category] {
        try database.rows("SELECT id, kind, name, rest, note FROM prompt_categories ORDER BY kind, rest, position, id").compactMap { row in
            guard let id = row[0].integer, let kind = row[1].text.flatMap(PromptAPI.Kind.init), let name = row[2].text else { return nil }
            let rest = row[3].integer == 1
            return .init(id: id, kind: kind, name: name, rest: rest ? true : nil, own: rest || row[4].text != nil ? nil : true)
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
    /// 废纸篓里的这几条，不写是全部；后放进去的在前
    func trashed(only ids: [Int64]?) throws -> [Row] {
        let only = ids == nil ? "" : " AND id IN (SELECT value FROM json_each(?))"
        return try rows("WHERE trashed_at IS NOT NULL\(only) ORDER BY trashed_at DESC, id DESC", Self.bound(ids))
    }

    private func rows(_ filter: String, _ values: [SQLite.Value]) throws -> [Row] {
        let columns = "id, item_id, folder, text, edited, starred_at IS NOT NULL, trashed_at IS NOT NULL, kind"
        return try database.rows("SELECT \(columns) FROM prompts \(filter)", values).compactMap { row in
            guard let id = row[0].integer, let folder = row[2].text, let text = row[3].text,
                  let kind = row[7].text.flatMap(PromptAPI.Kind.init) else { return nil }
            return Row(id: id, kind: kind, item: row[1].integer, folder: folder, text: text, edited: Set(Self.decoded(row[4]) as [Part]),
                       starred: row[5].integer == 1, trashed: row[6].integer == 1)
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
            .optional(try one.chinese.map(Self.encoded)), .text(try Self.encoded(entry.said)),
        ]
        try database.execute("""
            INSERT INTO prompts (kind, category_id, title, line, text, translation, model, refs, slots, segments, heard, folder, item_id, position, source,
              source_id, author, handle, url, published_at, made_at, made_by, chinese, said)
            VALUES (\(Array(repeating: "?", count: values.count).joined(separator: ", ")))
            """, values)
        let id = try database.rows("SELECT last_insert_rowid()")[0][0].integer ?? 0
        try setMedia(entry.media, of: id)
        return id
    }

    /// 重来时原来就有的那条：编号、星、文件夹、圈出来的时间不动，用户改过的不盖，别的换成这一回的。字没变的译文留着。回换下来了哪几样
    func update(_ row: Row, _ entry: Entry, by model: String) throws -> [Medium] {
        let one = entry.finding
        try database.execute("""
            UPDATE prompts SET translation = COALESCE(?1, CASE WHEN text = ?2 THEN translation END), text = ?2, line = ?3, model = ?4, refs = ?5, slots = ?6,
              segments = ?7, heard = ?8, position = ?9, made_by = ?10, chinese = ?11
            WHERE id = ?12
            """, [.optional(one.translation), .text(one.text), .optional(one.line), .optional(one.model), .integer(Int64(one.references)),
                  .text(try Self.encoded(one.slots)), .text(try Self.encoded(one.segments)), .optional(one.heard?.rawValue), .integer(Int64(entry.position)),
                  .text(model), .optional(try (one.chinese ?? chinese(kept: row, for: one)).map(Self.encoded)), .integer(row.id)])
        if !row.edited.contains(.title) { try database.execute("UPDATE prompts SET title = ? WHERE id = ?", [.text(one.title), .integer(row.id)]) }
        if !row.edited.contains(.category) {
            try database.execute("UPDATE prompts SET kind = ?, category_id = ? WHERE id = ?",
                                 [.text(one.kind.rawValue), .integer(try category(one.kind, one.category)), .integer(row.id)])
        }
        // 模型这回说的和上回一样，图先不动，等着重新配；用户自己挑过的一直不动
        let same = try said(of: row.id) == entry.said
        try database.execute("UPDATE prompts SET said = ? WHERE id = ?", [.text(try Self.encoded(entry.said)), .integer(row.id)])
        return same || row.edited.contains(.picture) ? [] : try change(entry.media, of: row.id) ?? []
    }

    /// 翻好的那份中文还能不能用：字没变的能；这回标的可替换处、时间段不一样的，在中文里重新对一遍
    private func chinese(kept row: Row, for one: PromptFinding) throws -> PromptAPI.Chinese? {
        guard row.text == one.text, let had = try database.rows("SELECT chinese, slots, segments FROM prompts WHERE id = ?", [.integer(row.id)]).first,
              let chinese = Self.chinese(had[0]) else { return nil }
        // 哪一段在演什么不管：中文那份只要位置对得上
        func places(_ segments: [PromptAPI.Segment]) -> [[Double]] { segments.map { [$0.start, $0.end, Double($0.at), Double($0.length)] } }
        let same = Self.decoded(had[1]) == one.slots && places(Self.decoded(had[2])) == places(one.segments)
        return same ? chinese : .init(written: chinese.text, slots: one.slots, segments: one.segments)
    }

    /// 翻好了
    func setChinese(_ chinese: PromptAPI.Chinese, of id: Int64) throws {
        try database.execute("UPDATE prompts SET chinese = ? WHERE id = ?", [.text(try Self.encoded(chinese)), .integer(id)])
    }

    func remove(_ id: Int64) throws { try database.execute("DELETE FROM prompts WHERE id = ?", [.integer(id)]) }

    /// 从这几条收藏里圈出来的
    func ids(of items: [Int64]) throws -> [Int64] {
        try database.rows("SELECT id FROM prompts \(Self.only("item_id", items)) ORDER BY id", Self.bound(items)).compactMap { $0[0].integer }
    }

    /// 只要这几个的那半句；nil 是全部。编号装成一份带进去：清空废纸篓一次可能几万条，一个号一个问号装不下
    static func only(_ column: String, _ ids: [Int64]?) -> String { ids == nil ? "" : "WHERE \(column) IN (SELECT value FROM json_each(?))" }
    static func bound(_ ids: [Int64]?) -> [SQLite.Value] { ids.map { [.text("[\($0.map(String.init).joined(separator: ","))]")] } ?? [] }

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
            ON CONFLICT (item_id) DO UPDATE SET rank = MIN(rank, excluded.rank), media_until = NULL, progress = NULL, matched = NULL,
              state = CASE WHEN 'queued' IN (state, excluded.state) THEN 'queued' ELSE state END
            """, [.integer(item), .integer(other)])
    }

    // MARK: - 图和视频

    func media(of id: Int64) throws -> [Medium] {
        try mediaByPrompt([id])[id] ?? []
    }

    /// 第几样（从 1 数）要哪几格画面
    func frames(of id: Int64, _ n: Int) throws -> [PromptFrames.Span] {
        let media = try media(of: id)
        guard media.indices.contains(n - 1), let row = try database.rows("SELECT segments FROM prompts WHERE id = ?", [.integer(id)]).first else { return [] }
        return media[n - 1].spans(Self.decoded(row[0]))
    }

    private func mediaByPrompt(_ ids: [Int64]?) throws -> [Int64: [Medium]] {
        try database.rows("""
            SELECT role, url, file, width, height, milliseconds, crop, prompt_id, tile FROM prompt_media \(Self.only("prompt_id", ids))
            ORDER BY prompt_id, position
            """, Self.bound(ids)).reduce(into: [:]) { found, row in
                if let id = row[7].integer, let medium = Self.medium(row) { found[id, default: []].append(medium) }
            }
    }

    private static func medium(_ row: [SQLite.Value]) -> Medium? {
        guard let role = row[0].text.flatMap(PromptAPI.Medium.Role.init), let url = row[1].text else { return nil }
        return Medium(role: role, url: url, file: row[2].text, width: row[3].integer.map(Int.init), height: row[4].integer.map(Int.init),
                      seconds: row[5].integer.map { Double($0) / 1000 }, crop: row[6].text.flatMap(WhiteMargin.Crop.init),
                      tile: row[8].text.flatMap(PictureTiles.Tile.init))
    }

    func setMedia(_ media: [Medium], of id: Int64) throws {
        try database.execute("DELETE FROM prompt_media WHERE prompt_id = ?", [.integer(id)])
        for (position, one) in media.enumerated() {
            try database.execute("""
                INSERT INTO prompt_media (prompt_id, position, role, url, file, width, height, milliseconds, crop, tile) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, [.integer(id), .integer(Int64(position)), .text(one.role.rawValue), .text(one.url), .optional(one.file),
                      .optional(one.width), .optional(one.height), .optional(one.milliseconds), .optional(one.crop?.text), .optional(one.tile?.text)])
        }
    }

    /// 换成这几样，已经拷进来的同一样照用；回原来是哪几样。和现在一样的什么都不做，回 nil
    func change(_ media: [Medium], of id: Int64) throws -> [Medium]? {
        let was = try self.media(of: id)
        guard was.map(\.key) != media.map(\.key) || was.map(\.role) != media.map(\.role) else { return nil }
        // 第 74 步以前存的：换掉以前先把模型说的另记下来
        try database.execute("UPDATE prompts SET said = ? WHERE id = ? AND said IS NULL",
                             [.text(try Self.encoded(was.map { Said(role: $0.role, url: $0.url) })), .integer(id)])
        let had = Dictionary(was.filter { $0.file != nil }.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        try setMedia(media.map { one in
            guard var kept = had[one.key] else { return one }
            kept.role = one.role
            return kept
        }, of: id)
        return was
    }

    /// 整理时模型说的那几样。第 74 步以前存的没有另记，那时放着的就是模型说的
    func said(of id: Int64) throws -> [Said] {
        guard let row = try database.rows("SELECT said FROM prompts WHERE id = ?", [.integer(id)]).first else { return [] }
        return try row[0].text == nil ? media(of: id).map { Said(role: $0.role, url: $0.url) } : Self.decoded(row[0])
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
            UPDATE prompt_media SET file = ?, width = ?, height = ?, milliseconds = ?, crop = ?
            WHERE prompt_id = ? AND url = ? AND tile IS ? AND role = ? AND file IS NULL
            """, [.optional(medium.file), .optional(medium.width), .optional(medium.height), .optional(medium.milliseconds), .optional(medium.crop?.text),
                  .integer(id), .text(medium.url), .optional(medium.tile?.text), .text(medium.role.rawValue)])
    }

    // MARK: - JSON

    static func encoded<Value: Encodable>(_ value: Value) throws -> String { String(decoding: try JSONEncoder().encode(value), as: UTF8.self) }

    private static func chinese(_ value: SQLite.Value) -> PromptAPI.Chinese? {
        value.text.flatMap { try? JSONDecoder().decode(PromptAPI.Chinese.self, from: Data($0.utf8)) }
    }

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
