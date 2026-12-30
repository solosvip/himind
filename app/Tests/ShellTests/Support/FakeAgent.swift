import Foundation
import Shared
import Synchronization

// 外框检查用的假后台：不开端口，URLSession 的请求在进程里就被它接走（URLProtocol）。
// 每个假后台占一个编出来的端口号，并行的检查各找各的。能演：列表、推送（检查里一条条喂）、窗口读的图、导出现在怎样、后台没开。
final class FakeAgent: Sendable {
    private static let nextPort = Atomic<Int>(41000)
    let port: UInt16

    private struct State {
        var down = false
        var requests: [URLRequest] = []
        var items = Data(#"{"items":[]}"#.utf8)
        var library = Data(#"{"path":"/"}"#.utf8)
        /// 各条收藏的 内容.md 在哪（ContentPaths，「在访达中显示」一条收藏问的）
        var contentPaths: [Int64: String] = [:]
        /// 各条提示词、各份报告的 MD 在哪（PromptAPI.place、ReportAPI.place）
        var places: [Int64: String] = [:]
        var files: [String: Data] = [:]
        /// 存只记了原地址的图时后台回什么（OriginalAPI，待定第 42 张）；问过哪些地址
        var original = (404, Data(#"{"error":"收藏中没有此图片"}"#.utf8))
        var originalsAsked: [String] = []
        var exports = Data(#"{"phase":"idle","total":0,"done":0,"missing":0,"saved":[],"failures":[]}"#.utf8)
        var events: [WindowAPI.Events] = []
        /// 电脑上的文件（LocalFilesAPI）：能收什么（没设回 404）、收的时候回什么（不设照收、编号从 1 排）、叫收过哪几个
        var kinds: Data?
        var addReply: (@Sendable (LocalFilesAPI.Add) -> (Int, Data))?
        var adds: [LocalFilesAPI.Add] = []
        /// 问原件在哪时回这个
        var originalFile = (404, Data())
        /// 这些路径过这么久才回（模型慢）
        var slow: [String: Duration] = [:]
        var status = (200, Data(#"{"build":"development","today":0}"#.utf8))
        var waiting: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    init() {
        port = UInt16(Self.nextPort.add(1, ordering: .relaxed).newValue)
        FakeAgentProtocol.agents.withLock { $0[Int(port)] = self }
    }

    var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeAgentProtocol.self]
        return configuration
    }

    /// 后台关了 / 又开了
    func setDown(_ down: Bool) {
        let woken = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.down = down
            defer { state.waiting = [] }
            return state.waiting
        }
        woken.forEach { $0.resume() }
    }

    func setItems(_ json: String) { state.withLock { $0.items = Data(json.utf8) } }
    func setPlace(_ id: Int64, _ path: String) { state.withLock { $0.places[id] = path } }
    func setStatus(_ code: Int, _ json: String) { state.withLock { $0.status = (code, Data(json.utf8)) } }

    /// 资料库在哪（设置页「在访达中显示」问的）
    func setLibrary(_ json: String) { state.withLock { $0.library = Data(json.utf8) } }
    /// 这一条的 内容.md 在哪；nil 是没有（只存了链接、后台说不在）
    func setContentPath(_ item: Int64, _ path: String?) { state.withLock { $0.contentPaths[item] = path } }

    /// 窗口能读的图（/v1/files/…，看大图里存图片要的原图）
    func setFile(_ path: String, _ data: Data) { state.withLock { $0.files[path] = data } }
    /// 存只记了原地址的图时后台回这个（状态码、正文）
    func setOriginal(_ status: Int, _ body: Data) { state.withLock { $0.original = (status, body) } }
    var originalsAsked: [String] { state.withLock { $0.originalsAsked } }
    /// 导出现在怎样（ExportAPI.State 的 JSON）
    func setExports(_ json: String) { state.withLock { $0.exports = Data(json.utf8) } }

    /// 这个路径过这么久才回
    func setSlow(_ path: String, _ wait: Duration) { state.withLock { $0.slow[path] = wait } }

    /// 下一回推送回这个（等着的马上拿到）
    func push(_ events: WindowAPI.Events) {
        let woken = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.events.append(events)
            defer { state.waiting = [] }
            return state.waiting
        }
        woken.forEach { $0.resume() }
    }

    var requests: [URLRequest] { state.withLock { $0.requests } }

    func setKinds(_ kinds: LocalFilesAPI.Kinds) { state.withLock { $0.kinds = try? JSONEncoder().encode(kinds) } }
    func setAddReply(_ reply: @escaping @Sendable (LocalFilesAPI.Add) -> (Int, Data)) { state.withLock { $0.addReply = reply } }
    var adds: [LocalFilesAPI.Add] { state.withLock { $0.adds } }
    func setOriginalFile(_ status: Int, _ body: String) { state.withLock { $0.originalFile = (status, Data(body.utf8)) } }

    /// 请求的正文（URLSession 交给 URLProtocol 时常常换成了流）
    private static func body(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }

    func answer(_ request: URLRequest) async -> (Int, Data)? {
        guard !state.withLock({ $0.down }) else { return nil }
        state.withLock { $0.requests.append(request) }
        if let path = request.url?.path, let wait = state.withLock({ $0.slow[path] }) {
            try? await Task.sleep(for: wait)
            if [TranslateAPI.path, PromptAPI.translate].contains(path) { return (200, Data("{}".utf8)) }
        }
        switch request.url?.path {
        case AgentStatus.path: return state.withLock { $0.status }
        case WindowAPI.items: return (200, state.withLock { $0.items })
        case SettingsAPI.library: return (200, state.withLock { $0.library })
        case ContentPaths.path:
            let ids = (URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "ids" }?.value ?? "")
                .split(separator: ",").compactMap { Int64($0) }
            let paths = state.withLock { state in ids.compactMap { id in state.contentPaths[id].map { ContentPaths.Entry(id: id, path: $0) } } }
            return (200, (try? WindowAPI.encoder.encode(ContentPaths.Paths(paths: paths))) ?? Data())
        case PromptAPI.place, ReportAPI.place:
            let id = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value.flatMap { Int64($0) }
            let place = state.withLock { state in id.flatMap { state.places[$0] } }
            return place.map { (200, (try? WindowAPI.encoder.encode(FilePlace(path: $0))) ?? Data()) } ?? (404, Data(#"{"error":"找不到"}"#.utf8))
        case ExportAPI.state: return (200, state.withLock { $0.exports })
        case LocalFilesAPI.kinds: return state.withLock { $0.kinds }.map { (200, $0) } ?? (404, Data())
        case LocalFilesAPI.add:
            guard let add = Self.body(of: request).flatMap({ try? JSONDecoder().decode(LocalFilesAPI.Add.self, from: $0) }) else { return (400, Data()) }
            let (reply, number) = state.withLock { state in
                state.adds.append(add)
                return (state.addReply, state.adds.count)
            }
            let added = LocalFilesAPI.Added(id: Int64(number), source: "video", existed: false)
            return reply?(add) ?? (200, (try? JSONEncoder().encode(added)) ?? Data())
        case LocalFilesAPI.original:
            return state.withLock { $0.originalFile }
        case OriginalAPI.path:
            let asked = Self.body(of: request).flatMap { try? JSONDecoder().decode(OriginalAPI.Request.self, from: $0) }
            return state.withLock { state in
                state.originalsAsked.append(asked?.src ?? "")
                return state.original
            }
        case WindowAPI.events:
            while true {
                let next = state.withLock { state -> (WindowAPI.Events?, Bool) in
                    (state.events.isEmpty ? nil : state.events.removeFirst(), state.down)
                }
                if next.1 { return nil }
                if let events = next.0 { return (200, (try? WindowAPI.encoder.encode(events)) ?? Data()) }
                await withCheckedContinuation { continuation in
                    let ready = state.withLock { state -> Bool in
                        if !state.events.isEmpty || state.down { return true }
                        state.waiting.append(continuation)
                        return false
                    }
                    if ready { continuation.resume() }
                }
            }
        case let path? where path.hasPrefix(ListImage.prefix):
            return state.withLock { $0.files[path] }.map { (200, $0) } ?? (404, Data())
        default: return (404, Data(#"{"error":"没有这个接口"}"#.utf8))
        }
    }
}

final class FakeAgentProtocol: URLProtocol, @unchecked Sendable {
    static let agents = Mutex<[Int: FakeAgent]>([:])
    private var answering: Task<Void, Never>?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let request = self.request
        let agent = Self.agents.withLock { $0[request.url?.port ?? 0] }
        nonisolated(unsafe) let loading = self  // URLProtocol 的回调在哪个线程调都行
        answering = Task {
            guard let agent, let (status, body) = await agent.answer(request) else { return loading.fail() }
            loading.reply(status, body)
        }
    }

    override func stopLoading() { answering?.cancel() }

    private func fail() { client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost)) }

    private func reply(_ status: Int, _ body: Data) {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                                                    headerFields: ["Content-Type": "application/json"]) else { return fail() }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}
