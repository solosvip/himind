import Foundation

// 窗口、手机发来的请求正文怎么读（待定第 03 张）：正文是一个 JSON 对象，读成一项项再挑。各接口共用这一份，说的话一样——
// 「正文不是合法的 JSON」「不认识的一项：…」「… 要写成文字」「… 要写成文字，或者不写」；某一项还有别的要求（是数、是编号、只能是哪几样），各接口自己再查。
enum RequestBody {
    /// 正文读成一项项；known 写了的，有不认识的一项拒收（几项都不认识时说按字母排第一个）
    static func fields(_ body: Data, known: Set<String>? = nil) throws(Rejection) -> [String: JSONValue] {
        guard let value = try? JSONValue.parse(body), case .object(let fields) = value else { throw .badRequest("正文不是合法的 JSON") }
        if let known { try only(fields, known: known) }
        return fields
    }

    /// 只许有 known 里的几项（先读了正文、看了某一项才知道许哪几项时用）
    static func only(_ fields: [String: JSONValue], known: Set<String>) throws(Rejection) {
        if let unknown = fields.keys.sorted().first(where: { !known.contains($0) }) { throw .badRequest("不认识的一项：\(unknown)") }
    }

    /// 正文可以不写（当成什么都没写）；写了就照 fields
    static func fieldsOrEmpty(_ body: Data, known: Set<String>? = nil) throws(Rejection) -> [String: JSONValue] {
        body.isEmpty ? [:] : try fields(body, known: known)
    }

    /// 这一项要写成文字
    static func text(_ fields: [String: JSONValue], _ name: String) throws(Rejection) -> String {
        guard case .string(let text)? = fields[name] else { throw .badRequest("\(name) 要写成文字") }
        return text
    }

    /// 这一项写成文字，或者不写（写 null 也算不写）
    static func optionalText(_ fields: [String: JSONValue], _ name: String) throws(Rejection) -> String? {
        switch fields[name] {
        case nil, .null?: return nil
        case .string(let text)?: return text
        default: throw .badRequest("\(name) 要写成文字，或者不写")
        }
    }
}
