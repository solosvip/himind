import Foundation

// 平台给的原始数据原样存（.原始数据.json），结构不由 himind 定，所以用一个能装任何 JSON 的类型；
// 能在后台的各部分之间安全传递（Sendable），读几个字段用下标，例如 tweet["legacy"]["full_text"].string。
enum JSONValue: Sendable, Equatable, Codable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Int64.self) { self = .int(value) }  // 整数先按整数读，不丢精度
        else if let value = try? container.decode(Double.self) { self = .double(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    static func parse(_ data: Data) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: data) }

    /// 键排好序、斜杠不转义：同样的内容写出来一字不差。编不出来就报错，不写个空的顶上（写进原始数据就把推文全冲掉了）
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    subscript(key: String) -> JSONValue {
        if case .object(let fields) = self { return fields[key] ?? .null }
        return .null
    }

    var string: String? { if case .string(let value) = self { value } else { nil } }
    var array: [JSONValue]? { if case .array(let value) = self { value } else { nil } }
    var int: Int64? { if case .int(let value) = self { value } else { nil } }
    /// 数（整数也算）
    var number: Double? {
        switch self {
        case .int(let value): Double(value)
        case .double(let value): value
        default: nil
        }
    }
    var isObject: Bool { if case .object = self { true } else { false } }

    /// 同一份数据后来又收到一份：新的字段盖掉旧的，新的里没有的字段留着旧的（和插件 推文数据.js 的 merge 一样）。
    /// 首页只带长文的开头，长文页才带全文；先存了全文、再从首页重新抓取，全文不会被冲掉。
    func merged(with newer: JSONValue) -> JSONValue {
        guard case .object(var result) = self, case .object(let incoming) = newer else { return newer }
        for (key, value) in incoming {
            result[key] = result[key].map { $0.merged(with: value) } ?? value
        }
        return .object(result)
    }
}
