import Foundation

/// 它交来的一个 JSON，一格一格取。格子写成别的样子（一个字符串当一串、数字当字）的照样认
struct KeepFields: Sendable {
    let raw: JSONValue

    init(_ raw: JSONValue) { self.raw = raw }

    init?(reply: String) {
        guard let open = reply.firstIndex(of: "{"), let close = reply.lastIndex(of: "}"), open < close,
              let raw = MendedJSON.parse(String(reply[open...close])), raw.isObject else { return nil }
        self.raw = raw
    }

    /// 换行、连着的空格并成一个；most 是最多留多少字
    func text(_ key: String, most: Int = .max) -> String { Self.line(raw[key], most) }
    /// 换行照留
    func whole(_ key: String) -> String { (raw[key].string ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    func rows(_ key: String) -> [KeepFields] { (raw[key].array ?? (raw[key].isObject ? [raw[key]] : [])).filter(\.isObject).map(KeepFields.init) }

    func flag(_ key: String) -> Bool {
        switch raw[key] {
        case .bool(let value): value
        case .string(let value): ["是", "true", "对"].contains(value)
        default: false
        }
    }

    func number(_ key: String) -> Int? { Self.number(raw[key]) }
    func numbers(_ key: String) -> [Int] { (raw[key].array ?? [raw[key]]).compactMap(Self.number) }

    private static func number(_ value: JSONValue) -> Int? {
        value.int.map(Int.init) ?? value.string.flatMap { $0.firstMatch(of: /[0-9]+/).flatMap { Int($0.output) } }
    }

    private static func line(_ value: JSONValue, _ most: Int) -> String {
        let text = value.string ?? value.int.map(String.init) ?? "", line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.count > most ? line.prefix(most - 1) + "…" : line  // 省略号例外：太长的截短
    }
}
