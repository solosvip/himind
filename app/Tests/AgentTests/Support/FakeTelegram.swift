import Foundation
@testable import Agent

// 本机的假 Telegram（第 1 段第 26 张工单的检查）：照 Telegram 机器人接口的样子回话，不连真的 Telegram。
//   POST /bot<口令>/getMe            口令是 FakeTelegram.token 才回机器人的名字，别的照真接口那样回 401
//   POST /bot<口令>/deleteWebhook    清掉攒着的消息
//   POST /bot<口令>/getUpdates       有 offset 以后的消息马上回，没有就等一小会儿回空的（照长轮询的样子）
//   POST /bot<口令>/sendMessage      记下机器人回了谁、回了什么
// 检查用 send(from:text:) 当有人给机器人发了一句话。借后台自己的本地服务器来听（只认本机）。
final class FakeTelegram: @unchecked Sendable {
    static let token = "123456789:AAEfakefakefakefakefakefakefakefake"
    static let bot = "himind_test_bot"

    struct Said: Sendable, Equatable {
        var chat: Int64
        var text: String
    }

    private let lock = NSLock()
    private var queue: [JSONValue] = []
    private var nextUpdate: Int64 = 1
    private var replies: [Said] = []
    private var dropped = 0
    private var cut = false
    private var server: HTTPServer?

    static func start() throws -> FakeTelegram {
        let fake = FakeTelegram()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1 << 20) { [fake] request in await fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    var base: URL { URL(string: "http://127.0.0.1:\(server?.port ?? 0)")! }
    var said: [Said] { lock.withLock { replies } }
    /// 贴口令时清掉了几条攒着的
    var cleared: Int { lock.withLock { dropped } }

    /// 写 true 是用户在 BotFather 那边换了口令：旧口令问什么都回 401
    var revoked: Bool {
        get { lock.withLock { cut } }
        set { lock.withLock { cut = newValue } }
    }

    func stop() { server?.stop() }

    /// 有人在私聊里给机器人发了一句话；username 写 nil 是没设用户名的人
    func send(from user: Int64, username: String? = "someone", text: String, entities: [JSONValue] = [], chat: String = "private") {
        lock.withLock {
            var from: [String: JSONValue] = ["id": .int(user), "is_bot": .bool(false), "first_name": .string("小明")]
            if let username { from["username"] = .string(username) }
            queue.append(.object([
                "update_id": .int(nextUpdate),
                "message": .object([
                    "message_id": .int(nextUpdate), "date": .int(1_795_053_600), "text": .string(text), "entities": .array(entities),
                    "from": .object(from), "chat": .object(["id": .int(chat == "private" ? user : -100), "type": .string(chat)]),
                ]),
            ]))
            nextUpdate += 1
        }
    }

    private func answer(_ request: Request) async -> Response {
        let parts = request.path.split(separator: "/").map(String.init)
        guard parts.count == 2, parts[0].hasPrefix("bot") else { return Self.error(404, "Not Found") }
        guard parts[0] == "bot" + Self.token, !revoked else { return Self.error(401, "Unauthorized") }
        let body = (try? JSONValue.parse(request.body)) ?? .object([:])
        switch parts[1] {
        case "getMe":
            return Self.ok(.object(["id": .int(123_456_789), "is_bot": .bool(true), "first_name": .string("himind 测试"), "username": .string(Self.bot)]))
        case "deleteWebhook":
            lock.withLock {
                if body["drop_pending_updates"] == .bool(true) { dropped += queue.count; queue.removeAll() }
            }
            return Self.ok(.bool(true))
        case "getUpdates":
            let offset = body["offset"].int ?? 0
            for _ in 0..<20 {
                let found: [JSONValue] = lock.withLock {
                    queue.removeAll { ($0["update_id"].int ?? 0) < offset }
                    return queue
                }
                if !found.isEmpty { return Self.ok(.array(found)) }
                try? await Task.sleep(for: .milliseconds(25))
            }
            return Self.ok(.array([]))
        case "sendMessage":
            guard let chat = body["chat_id"].int, let text = body["text"].string else { return Self.error(400, "Bad Request: chat_id is empty") }
            lock.withLock { replies.append(Said(chat: chat, text: text)) }
            return Self.ok(.object(["message_id": .int(1)]))
        default:
            return Self.error(404, "Not Found")
        }
    }

    private static func ok(_ result: JSONValue) -> Response { .json(.object(["ok": .bool(true), "result": result])) }

    private static func error(_ code: Int64, _ description: String) -> Response {
        .json(.object(["ok": .bool(false), "error_code": .int(code), "description": .string(description)]), status: Int(code))
    }
}
