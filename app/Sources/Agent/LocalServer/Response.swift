import Foundation
import Shared

// 本地接口的一次回话，和它在网线上的写法。
struct Response: Sendable {
    var status: Int
    var headers: [(String, String)] = []
    var body = Data()

    static func json(_ value: JSONValue, status: Int = 200) -> Response {
        // 编不出来只会是数里有「不是数」（NaN）这种，从 JSON 读进来的数据里不会有
        let body = (try? value.encoded()) ?? Data(#"{"status":"rejected","error":"himind 生成响应时出错"}"#.utf8)
        return Response(status: status, headers: [("Content-Type", "application/json; charset=utf-8")], body: body)
    }

    /// 照 Shared 里的格式写（窗口用的接口）
    static func encoded(_ value: some Encodable, using encoder: JSONEncoder = WindowAPI.encoder) -> Response {
        guard let body = try? encoder.encode(value) else { return .rejected("himind 生成响应时出错", status: 500) }
        return Response(status: 200, headers: [("Content-Type", "application/json; charset=utf-8")], body: body)
    }

    /// 插件把 error 原样显示在提示条里，所以 message 写给用户看
    static func rejected(_ message: String, status: Int) -> Response {
        .json(.object(["status": .string(PluginProtocol.Status.rejected.rawValue), "error": .string(message)]), status: status)
    }

    func serialized() -> Data {
        var head = "HTTP/1.1 \(status) \(Self.reasons[status] ?? "Unknown")\r\n"
        for (name, value) in headers { head += "\(name): \(value)\r\n" }
        head += "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        return Data(head.utf8) + body
    }

    private static let reasons = [
        200: "OK", 202: "Accepted", 204: "No Content", 206: "Partial Content", 400: "Bad Request",
        401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed", 409: "Conflict",
        411: "Length Required", 413: "Content Too Large", 416: "Range Not Satisfiable", 431: "Request Header Fields Too Large", 500: "Internal Server Error",
    ]
}
