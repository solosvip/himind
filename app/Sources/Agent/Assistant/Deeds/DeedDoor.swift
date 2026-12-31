import Foundation
import Shared
import Synchronization

/// 窗口那些路的门：助手替他点的，和他自己点的走同一条，检查、错误的话都一样（docs/adr/0031）。
/// 后台停了就关上：不然停了的后台被它攥着放不掉。
final class DeedDoor: Sendable {
    private let handler = Mutex<HTTPServer.Handler?>(nil)

    /// 原样交回去：本地接口也用这一份
    func open(_ handler: @escaping HTTPServer.Handler) -> HTTPServer.Handler {
        self.handler.withLock { $0 = handler }
        return handler
    }

    func close() { handler.withLock { $0 = nil } }

    /// 叫一回；那条路不收的，把它写给用户看的原话当原因
    func ask(_ call: DeedCall) async throws -> JSONValue {
        guard let handler = handler.withLock({ $0 }) else { throw Rejection(status: 503, message: "himind 正在退出") }
        let head = RequestHead(method: call.method, path: call.path, query: call.query, headers: [:], bodyStart: 0)
        let response = await handler(Request(head: head, body: try call.body?.encoded() ?? Data()))
        let said = (try? JSONValue.parse(response.body)) ?? .null
        guard (200..<300).contains(response.status) else {
            throw Rejection(status: response.status, message: said["error"].string ?? "himind 没有做成（\(response.status)）")
        }
        return said
    }

    func get(_ path: String, _ query: [String: String] = [:]) async throws -> JSONValue { try await ask(.init(.get(path), query: query)) }
}

/// 回话写给模型看：账号、密钥、这台电脑里的位置去掉，时间、大小换成人看的，太长的截掉
enum DeedDigest {
    private static let hidden: Set<String> = ["key", "key_id", "secret", "password", "token", "host", "user", "url", "endpoint", "path", "location", "qr",
                                              "shortcut", "shortcuts", "src", "avatar", "email", "address", "image_ratios", "looked", "undo", "initials",
                                                  "letter"]
    static let longest = 3500, mostListed = 40

    /// has：只要带着这几个字的那几项
    static func text(_ value: JSONValue, _ deed: Deed, has: String?, _ zone: TimeZone) -> String {
        guard let whole = written(value, deed, has: has, zone, top: true) else { return "{}" }
        var text = flat(whole)
        // 装不下的先把长句子缩短：从后面截，最后那几项它就当没有了
        for most in [400, 160, 60] where text.count > longest { text = flat(clipped(whole, to: most)) }
        return text.count > longest ? text.prefix(longest) + "（后面还有 \(text.count - longest) 字没有列）" : text
    }

    private static func written(_ value: JSONValue, _ deed: Deed, has: String?, _ zone: TimeZone, top: Bool = false) -> JSONValue? {
        switch value {
        case .null: return nil
        case .string(let text):
            if text.contains(/^\d{4}-\d\d-\d\dT[\d:.]+Z$/), let time = try? Date(text, strategy: .iso8601) { return .string(LocalTime.minute(time, zone)) }
            return .string(text)
        case .array(let all):
            // 一串编号：它用不上，只说几个
            if !all.isEmpty, all.allSatisfy({ $0.int != nil }) { return .string("\(all.count) 个") }
            var shown = all.compactMap { written(deed.only.isEmpty || !$0.isObject ? $0 : picked($0, deed.only), deed, has: nil, zone) }
            if let has { shown = shown.filter { Self.flat($0).localizedCaseInsensitiveContains(has) } }
            let left = shown.count - mostListed
            return .array(left > 0 ? shown.prefix(mostListed) + [.string("还有 \(left) 个没有列")] : shown)
        case .object(let fields):
            return .object(Dictionary(uniqueKeysWithValues: fields.compactMap { key, one in
                if hidden.contains(key), !deed.keeps.contains(key) { return nil }
                if key.hasSuffix("bytes") || key == "last_added", let bytes = one.int { return (key, .string(size(bytes))) }
                if ["state", "phase"].contains(key), let state = one.string.flatMap({ states[$0] }) { return (key, .string(state)) }
                return written(one, deed, has: has, zone).map { (key, $0) }
            }))
        default: return value
        }
    }

    private static func clipped(_ value: JSONValue, to most: Int) -> JSONValue {
        switch value {
        case .string(let text): .string(text.count > most ? text.prefix(most) + "……（没有列全）" : text)
        case .array(let all): .array(all.map { clipped($0, to: most) })
        case .object(let fields): .object(fields.mapValues { clipped($0, to: most) })
        default: value
        }
    }

    /// 做到哪一步了，写成中文：弱的模型把 waiting 看成「等你点一下」
    private static let states = ["waiting": "排着队，还没轮到", "queued": "排着队，还没轮到", "pending": "排着队，还没轮到", "running": "正在做", "done": "做完了", "failed": "没做成"]

    private static func picked(_ value: JSONValue, _ only: Set<String>) -> JSONValue {
        guard case .object(let fields) = value else { return value }
        return .object(fields.filter { only.contains($0.key) })
    }

    private static func flat(_ value: JSONValue) -> String { (try? value.encoded()).map { String(decoding: $0, as: UTF8.self) } ?? "" }

    private static func size(_ bytes: Int64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var left = Double(bytes), unit = 0
        while left >= 1000, unit < units.count - 1 { (left, unit) = (left / 1000, unit + 1) }
        return (left < 10 && unit > 0 ? String(format: "%.1f", left) : String(Int(left.rounded()))) + " " + units[unit]
    }
}
