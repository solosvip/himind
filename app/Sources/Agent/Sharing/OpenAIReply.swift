import Foundation
import Shared

// 共享给本机其他程序的那个服务回话照 OpenAI 的样子写（docs/adr/0018），别的程序用现成的 OpenAI 开发库就能读：
// 错是 {"error": {"message": 中文说明, "type": 哪一类, "code": 具体是什么}}，开发库照 message 报出来。
enum OpenAIReply {
    struct Failure: Error {
        let status: Int
        let message: String
        let type: String
        let code: String?

        static func badRequest(_ message: String, code: String? = "invalid_request") -> Failure {
            Failure(status: 400, message: message, type: "invalid_request_error", code: code)
        }

        static let badKey = Failure(status: 401, message: "钥匙不对：在 himind 的设置「给其他 AI 用」里给这个程序添一把钥匙，填进它的 API key",
                                    type: "authentication_error", code: "invalid_api_key")
        /// 模型下好了才用得上、关着的用不了：照实说为什么（ready 不会走到这里）
        static func unavailable(_ id: String, _ availability: SharedAvailability) -> Failure {
            switch availability {
            case .ready, .off:
                Failure(status: 404, message: "\(id) 在 himind 里关着：在 himind 的设置「模型」里打开", type: "not_found_error", code: "model_off")
            case .notDownloaded:
                Failure(status: 404, message: "\(id) 还没下载：在 himind 的设置「模型」里下载", type: "not_found_error", code: "model_not_downloaded")
            case .downloading:
                Failure(status: 404, message: "\(id) 还没下载完：在 himind 的设置「模型」里看进度", type: "not_found_error", code: "model_not_downloaded")
            }
        }

        static let sharingOff = Failure(status: 403, message: "himind 没有允许其他程序使用本地模型：在 himind 的设置「给其他 AI 用」里打开",
                                        type: "permission_error", code: "sharing_off")
        static let readingOff = Failure(status: 403, message: "himind 没有允许其他 AI 查阅：在 himind 的设置「给其他 AI 用」里打开",
                                        type: "permission_error", code: "reading_off")
    }

    static func error(_ failure: Failure) -> Response {
        let error: [String: JSONValue] = ["message": .string(failure.message), "type": .string(failure.type),
                                          "code": failure.code.map(JSONValue.string) ?? .null]
        return .json(.object(["error": .object(error)]), status: failure.status)
    }

    static func error(_ message: String, status: Int) -> Response {
        let type = status == 413 ? "invalid_request_error" : status >= 500 ? "server_error" : "invalid_request_error"
        return error(Failure(status: status, message: message, type: type, code: nil))
    }

    /// 照 OpenAI 的写法编（字段名小写加下划线）
    static func encoded(_ value: some Encodable) -> Response {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        guard let body = try? encoder.encode(value) else { return error("himind 生成响应时出错", status: 500) }
        return Response(status: 200, headers: [("Content-Type", "application/json; charset=utf-8")], body: body)
    }
}
