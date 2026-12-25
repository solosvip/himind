import Foundation
@testable import Agent

// 本机的假画图接口（GitHub这条线第 09 张的检查）：照 OpenAI 兼容的写法回，不调真接口、不花钱。
//   POST /v1/images/generations   密钥对了才画；怎么回照 way：当场给图、给一个网址、先给任务号
//   GET  /v1/tasks/<任务号>       前 pending 回说还在画，之后照 way 里写的结果回
//   GET  /pic.png                 画好的那张
// 记下每一单要的什么（尺寸、模型、提示词、画得多细），检查拿来对：下了几单就是花了几回钱。
final class FakeDrawServer: @unchecked Sendable {
    static let key = "made-up-draw-key"

    enum Way: Sendable {
        /// 图直接写在回话里
        case bytes
        /// 给一个网址
        case link
        /// 先给任务号，画好了给网址（网址写成一串）
        case task
        /// 先给任务号，最后说没画成
        case taskFails(String)
        /// 回这个状态和这句话
        case refuses(Int, String)
        /// 回 200，可里面没有图
        case empty
        /// 图的位置放着一张网页
        case notPicture
    }

    struct Order: Sendable, Equatable {
        var model: String?
        var size: String?
        var quality: String?
        var prompt: String?
    }

    private let lock = NSLock()
    private var server: HTTPServer?
    private var orderLog: [Order] = []
    private var refusedSizes = 0
    private var pollCount = 0
    private var carried: [String?] = []

    var way = Way.bytes
    /// 认哪几种尺寸；nil 是都认
    var sizes: Set<String>?
    /// 头几单说太频繁，不收
    var crowds = 0
    /// 头几回来问都说还在画
    var pending = 2
    /// 头几回来问先回 502
    var stumbles = 0
    /// 画好了，可图取不到
    var pictureGone = false
    /// 问画到哪了时说没有这个任务
    var forgets = false
    var picture = FakeImageServer.solid((30, 40, 220), 1536, 768, .png)!

    static func start() throws -> FakeDrawServer {
        let fake = FakeDrawServer()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1 << 20) { [fake] request in fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    func stop() { server?.stop() }
    private var root: String { "http://127.0.0.1:\(server?.port ?? 0)" }
    var base: String { root + "/v1" }
    /// 真下了的单（尺寸不认的不算，没画）
    var orders: [Order] { lock.withLock { orderLog } }
    var refusals: Int { lock.withLock { refusedSizes } }
    var polls: Int { lock.withLock { pollCount } }
    /// 来取图时带没带密钥
    var pictureKeys: [String?] { lock.withLock { carried } }

    private func answer(_ request: Request) -> Response {
        let authorization = request.head.headers["authorization"]
        if request.path == "/pic.png" {
            lock.withLock { carried.append(authorization) }
            if pictureGone { return Self.no(503, "Busy") }
            return Response(status: 200, headers: [("Content-Type", "image/png")], body: picture)
        }
        guard authorization == "Bearer \(Self.key)" else {
            return Self.no(401, "Incorrect API key provided: \(authorization?.replacingOccurrences(of: "Bearer ", with: "") ?? "")")
        }
        if request.path == "/v1/tasks/task-7" { return forgets ? Self.no(404, "No such task") : progress() }
        guard request.method == "POST", request.path == "/v1/images/generations",
              let body = try? JSONValue.parse(request.body) else { return Self.no(404, "Not Found") }
        let size = body["size"].string
        if let sizes, !sizes.contains(size ?? "") {
            lock.withLock { refusedSizes += 1 }
            return Self.no(400, "Invalid size '\(size ?? "")'")
        }
        if case .refuses(let status, let said) = way { return Self.no(status, said) }
        let crowded = lock.withLock { () -> Bool in
            guard crowds > 0 else { return false }
            crowds -= 1
            return true
        }
        if crowded { return Self.no(429, "Rate limit reached") }
        lock.withLock { orderLog.append(.init(model: body["model"].string, size: size, quality: body["quality"].string, prompt: body["prompt"].string)) }
        switch way {
        case .bytes: return Self.data(["b64_json": .string(picture.base64EncodedString())])
        case .notPicture: return Self.data(["b64_json": .string(Data("<html>请先登录</html>".utf8).base64EncodedString())])
        case .link: return Self.data(["url": .string(root + "/pic.png")])
        case .task, .taskFails: return Self.data(["status": .string("submitted"), "task_id": .string("task-7")])
        case .empty, .refuses: return .json(.object(["created": .int(1)]))
        }
    }

    private func progress() -> Response {
        let count = lock.withLock { () -> Int in
            pollCount += 1
            return pollCount
        }
        if count <= stumbles { return Self.no(502, "Bad Gateway") }
        guard count > stumbles + pending else {
            return .json(.object(["code": .int(200), "data": .object(["status": .string("processing"), "progress": .int(40)])]))
        }
        if case .taskFails(let why) = way {
            return .json(.object(["data": .object(["status": .string("failed"), "error": .object(["message": .string(why)])])]))
        }
        let images = JSONValue.array([.object(["url": .array([.string(root + "/pic.png")])])])
        return .json(.object(["data": .object(["status": .string("completed"), "result": .object(["images": images])])]))
    }

    private static func data(_ one: [String: JSONValue]) -> Response { .json(.object(["created": .int(1), "data": .array([.object(one)])])) }
    private static func no(_ status: Int, _ said: String) -> Response { .json(.object(["error": .object(["message": .string(said)])]), status: status) }
}
