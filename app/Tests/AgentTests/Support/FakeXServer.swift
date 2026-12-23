import Foundation
@testable import Agent

// 免费接口的本地替身：复用后台的 HTTPServer，只听系统挑的空端口；没摆好的地址一律 404。
// 检查的 network 仍只许连本机，拼错接口地址也不会把测试内容发出去。
final class FakeXServer: @unchecked Sendable {
    private let lock = NSLock()
    private var replies: [String: (Int, JSONValue)] = [:]
    private var history: [RequestHead] = []
    private var held: Set<String> = []
    private var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]
    private var server: HTTPServer?

    static func start() throws -> FakeXServer {
        let fake = FakeXServer()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in await fake.answer(request) }
        fake.server = server
        server.start()
        return fake
    }

    var endpoints: XLinkClient.Endpoints {
        let base = URL(string: "http://127.0.0.1:\(server!.port)")!
        return .init(fx: base)
    }

    func stop() {
        for path in lock.withLock({ Array(held) }) { release(path) }
        server?.stop()
    }
    var requests: [RequestHead] { lock.withLock { history } }

    func hold(_ path: String) { lock.withLock { _ = held.insert(path) } }

    func release(_ path: String) {
        let pending = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            held.remove(path)
            return waiting.removeValue(forKey: path) ?? []
        }
        for continuation in pending { continuation.resume() }
    }

    func reply(_ path: String, cursor: String? = nil, _ body: JSONValue, status: Int = 200) {
        lock.withLock { replies[path + (cursor.map { "?cursor=" + $0 } ?? "")] = (status, body) }
    }

    private func answer(_ request: Request) async -> Response {
        let (status, body) = lock.withLock {
            history.append(request.head)
            let key = request.path + (request.query["cursor"].map { "?cursor=" + $0 } ?? "")
            return replies[key] ?? (404, .object([:]))
        }
        // 回话先取好，检查可以在等网络期间让插件交来较新的内容，再放行这份旧回话。
        await withCheckedContinuation { continuation in
            let wait = lock.withLock { () -> Bool in
                guard held.contains(request.path) else { return false }
                waiting[request.path, default: []].append(continuation)
                return true
            }
            if !wait { continuation.resume() }
        }
        return Response.json(body, status: status)
    }

    // 照 FxEmbed 官方 OpenAPI 的 SocialConversation / APITwitterStatus 编造，无用户内容。
    static func tweet(_ id: String, handle: String = "tester", text: String = "手机收来的推文", replyTo: String? = nil) -> JSONValue {
        .object([
            "type": .string("status"), "id": .string(id), "text": .string(text),
            "created_at": .string(FakeTweets.createdAt), "created_timestamp": .int(1_792_656_000),
            "author": .object(["id": .string("u-\(handle)"), "screen_name": .string(handle), "name": .string(handle)]),
            "likes": .int(3), "reposts": .int(2), "replies": .int(4),
            "replying_to": replyTo.map { .object(["screen_name": .string("tester"), "status": .string($0)]) } ?? .null,
        ])
    }

    static func conversation(_ thread: [JSONValue], replies: [JSONValue] = [], cursor: String? = nil) -> JSONValue {
        .object([
            "code": .int(200), "status": thread.first ?? .null, "thread": .array(thread), "replies": .array(replies),
            "cursor": cursor.map { .object(["bottom": .string($0)]) } ?? .null,
        ])
    }
}
