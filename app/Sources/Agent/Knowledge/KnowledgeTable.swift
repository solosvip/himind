import CryptoKit
import Foundation

/// 要记一笔、能退回的几张表（建在 KnowledgeTables）。改它们只能经 KnowledgeTurn，别处不许直接写（KnowledgeTurnTests 守着）。
enum KnowledgeTable: String, CaseIterable, Sendable {
    typealias Row = [String: SQLite.Value]

    case entries = "kb_entries"
    case sayings = "kb_sayings"
    case nodes = "kb_nodes"
    case claims = "kb_claims"
    /// 哪条说法放在哪一页的哪一面：一条能放好几页，一页上只放一处
    case places = "kb_places"
    /// 哪条收藏的哪句原话撑着哪条说法
    case sources = "kb_sources"
    /// 一样东西别的叫法
    case aliases = "kb_aliases"
    case paragraphs = "kb_paragraphs"
    case gaps = "kb_gaps"
    case related = "kb_related"
    case waiting = "kb_waiting"
    case dropped = "kb_dropped"
    /// 拆解方向不在库里，一份一个 MD（DirectionFiles）；改它也算一回，照样能退
    case directions

    var keys: [String] {
        switch self {
        case .related: ["a", "b"]
        case .dropped: ["topic", "entry"]
        default: ["id"]
        }
    }

    var columns: [String] {
        switch self {
        case .entries:
            ["id", "item", "direction", "position", "title", "summary", "stake", "fields", "body", "media", "quotes", "direction_version", "model",
             "made_at", "updated_at", "starred", "mine", "aside_at", "removed_at", "verdict", "verdict_why", "status", "status_at", "status_url"]
        case .sayings: ["id", "entry", "position", "text", "kind", "origin", "who", "quotes", "state", "waiting", "why"]
        case .nodes:
            ["id", "kind", "parent", "position", "name", "line", "takes", "excludes", "starred", "mine", "created_at", "updated_at", "gone_at", "gone_to",
             "what", "wants", "maybe", "maybe_why", "shots"]
        case .claims:
            ["id", "text", "kind", "mark", "why", "checked", "holds", "since", "until", "dated", "state", "became", "because", "whole", "mine",
             "updated_at", "gone_at", "turned_by", "own"]
        case .places: ["id", "claim", "facet", "position", "label", "short", "event", "unused", "mine", "gone_at"]
        case .sources:
            ["id", "claim", "item", "saying", "position", "text", "quotes", "origin", "who", "speaker", "day", "relation", "fault", "note", "at"]
        case .aliases: ["id", "topic", "name", "key", "item", "said", "gone_at"]
        case .paragraphs: ["id", "topic", "facet", "position", "text", "mine", "stale", "updated_at", "gone_at"]
        case .gaps: ["id", "topic", "position", "text", "why", "filled_at"]
        case .related: ["a", "b", "why", "hand"]
        case .waiting: ["id", "kind", "name", "why", "near", "takes", "excludes", "trunk", "added_at", "done_at", "declined"]
        case .dropped: ["topic", "entry", "at"]
        case .directions: DirectionFiles.columns
        }
    }

    /// 跟着别的事变的几栏：后来动过不算「又改过」，退回时不拦着，也不报
    var quiet: Set<String> {
        switch self {
        case .entries: ["item", "position", "quotes", "updated_at", "verdict", "verdict_why"]
        case .sayings: ["position", "quotes"]
        // shots 跟着收藏走：两条收藏并成一条时换号
        case .nodes: ["position", "updated_at", "shots"]
        // turned_by 跟着收藏走：两条收藏并成一条时换号
        case .claims: ["updated_at", "turned_by"]
        case .places: ["position", "unused"]
        // 从条目来的那句，字和原话跟着条目走
        case .sources: Self.remarks.union(["position", "item", "text", "quotes", "origin", "who"])
        case .paragraphs: ["position", "stale", "updated_at"]
        case .gaps: ["position"]
        case .directions: ["position"]
        case .waiting: ["added_at"]
        case .related, .dropped, .aliases: []
        }
    }

    /// kb_sources 里原来那句差在哪：别的收藏来了、又查一回，会跟着变
    static let remarks: Set<String> = ["fault", "note"]

    /// 有 mine 一栏：用户改的单独放
    var ownable: Bool { columns.contains("mine") }

    /// 它装在哪几行里（栏名、那张表）：有一行退不掉、留着，它也留着
    var containers: [(column: String, table: KnowledgeTable)] {
        switch self {
        case .sayings: [("entry", .entries)]
        case .nodes: [("parent", .nodes)]
        case .places: [("claim", .claims), ("facet", .nodes)]
        case .sources: [("claim", .claims)]
        case .paragraphs, .gaps, .aliases: [("topic", .nodes)]
        case .claims, .entries, .related, .waiting, .dropped, .directions: []
        }
    }

    /// 指着树上哪一处的几栏：退回去时那一处可能已经不在了
    var places: [String] {
        switch self {
        case .nodes: ["parent"]
        case .places: ["facet"]
        case .paragraphs: ["topic", "facet"]
        case .gaps, .dropped, .aliases: ["topic"]
        case .related: ["a", "b"]
        default: []
        }
    }
}

// MARK: - 一行的几种样子

extension KnowledgeTable {
    /// 用户改的几样摊开成一栏一栏（mine.title）：退回时一样一样退，改了标题又改了摘要的只退一样
    static func flat(_ row: Row) -> Row {
        guard case .text(let json)? = row["mine"] else { return row.filter { $0.key != "mine" } }
        var flat = row
        flat["mine"] = nil
        for (field, text) in mine(json) { flat["mine." + field] = .text(text) }
        return flat
    }

    /// 摊开的收回去；mine 没有内容了是空的
    static func folded(_ flat: Row) -> Row {
        var row = flat.filter { !$0.key.hasPrefix("mine.") }
        let kept = flat.filter { $0.key.hasPrefix("mine.") }.reduce(into: [String: String]()) { $0[String($1.key.dropFirst(5))] = $1.value.text }
        row["mine"] = json(kept).map(SQLite.Value.text) ?? .null
        return row
    }

    static func mine(_ json: String?) -> [String: String] {
        guard let json, let fields = try? JSONDecoder().decode([String: String].self, from: Data(json.utf8)) else { return [:] }
        return fields
    }

    static func json(_ mine: [String: String]) -> String? {
        guard !mine.isEmpty else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(mine)).map { String(decoding: $0, as: UTF8.self) }
    }

    /// 一栏的指纹：短的就是它自己，长的只留一截，记一回不用把整段字再抄一遍
    static func print(_ value: SQLite.Value?) -> String {
        switch value {
        case .integer(let number)?: "i\(number)"
        case .text(let text)? where text.utf8.count <= 24: "t" + text
        case .text(let text)?: "h" + digest(text)
        case .blob(let data)?: "b" + digest(data.base64EncodedString())
        case .null?, nil: "-"
        }
    }

    /// 整行的指纹（quiet 的不算）
    func print(of row: Row) -> String { Self.print(of: row, quiet: quiet) }

    static func print(of row: Row, quiet: Set<String>) -> String {
        let flat = Self.flat(row)
        return Self.digest(flat.keys.filter { !quiet.contains($0) && flat[$0] != .null }.sorted()
            .map { $0 + "=" + Self.print(flat[$0]) }.joined(separator: "\n"))
    }

    static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// 一行从 old 变成 new（没有的是 nil），记进 kb_changes 的那两格：新添的 before 是空，拿掉的 after 是空，改了的只记改了的几栏。没变是 nil
    func change(_ old: Row?, _ new: Row?) throws -> (before: String?, after: String?)? {
        switch (old, new) {
        case (nil, nil): return nil
        case (nil, let new?): return (nil, try Self.encode(["*": .text(print(of: new))]))
        case (let old?, nil): return (try Self.encode(old), nil)
        case (let old?, let new?):
            // 用户那一格摊开，一样一样记
            let old = Self.flat(old), new = Self.flat(new)
            let moved = Set(old.keys).union(new.keys).filter { $0 != DirectionFiles.whole && old[$0] ?? .null != new[$0] ?? .null }
            guard !moved.isEmpty else { return nil }
            return (try Self.encode(moved.reduce(into: [:]) { $0[$1] = old[$1] ?? .null }),
                    try Self.encode(moved.reduce(into: [:]) { $0[$1] = .text(Self.print(new[$1])) }))
        }
    }

    /// 记进 kb_changes 的一行
    static func encode(_ row: Row) throws -> String {
        let fields = row.reduce(into: [String: JSONValue]()) { fields, column in
            switch column.value {
            case .text(let text): fields[column.key] = .string(text)
            case .integer(let number): fields[column.key] = .int(number)
            case .blob, .null: fields[column.key] = .null
            }
        }
        return String(decoding: try JSONValue.object(fields).encoded(), as: UTF8.self)
    }

    static func decode(_ json: String) throws -> Row {
        guard case .object(let fields) = try JSONValue.parse(Data(json.utf8)) else { throw SQLite.Failure(description: "知识库的改动记录读不出来") }
        return fields.reduce(into: [:]) { row, field in
            switch field.value {
            case .string(let text): row[field.key] = .text(text)
            case .int(let number): row[field.key] = .integer(number)
            default: row[field.key] = .null
            }
        }
    }
}

/// 号：一个字母加十个字，随机，生下来就定。字里去掉了容易看混的 i、l、o、u；五十位随机数，几十万个里撞上一回的机会不到万分之一，
/// 真撞上时写不进去（钥匙不许重），整回撤回、再来一次就好
enum KnowledgeID {
    enum Kind: String {
        case direction = "d", entry = "e", saying = "c", node = "n", facet = "f", claim = "s", paragraph = "p", gap = "g", waiting = "w", turn = "r",
             place = "k", source = "q", alias = "a"
    }

    private static let letters = Array("0123456789abcdefghjkmnpqrstvwxyz")

    static func new(_ kind: Kind) -> String {
        kind.rawValue + String((0..<10).map { _ in letters.randomElement()! })
    }

    static func kind(of id: String) -> Kind? { id.first.flatMap { Kind(rawValue: String($0)) } }

    /// 从别处（旧 Mac 带来的 .拆解.json、用户自己写的方向文件）来的号能不能用
    static func isValid(_ id: String, _ kind: Kind) -> Bool {
        id.count == 11 && id.hasPrefix(kind.rawValue) && id.dropFirst().allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber) }
    }
}
