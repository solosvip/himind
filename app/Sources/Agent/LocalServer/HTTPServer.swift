import Foundation
#if os(Linux)
@preconcurrency import Dispatch  // Linux 的 Dispatch 没标哪些能跨线程用
#endif
import Shared

// 本地接口：只听本机（Shared 的 LocalEndpoint.host）的小 HTTP 服务（规格「本地接口」）。收发的规矩照 ServerRules，本地接口的那一套（localAPI）：
// 网页里的脚本也能往本机发请求，浏览器会给它带上 Origin（从哪个网页来的），所以：
//   · 没有 Origin：命令行、外框这些本机程序，收；
//   · Origin 是 chrome-extension://：浏览器插件，收，回话带上允许它读的头（CORS）；
//   · 别的 Origin：网页发来的，一律拒收（浏览器插件/通用/协议.js 的约定）。
// 另外只收发给本机名字（Host 是 127.0.0.1 或 localhost）的请求：别的网站把自己的域名临时指到 127.0.0.1（DNS 重绑定），
// 它网页里发的同源请求不带 Origin，但 Host 是它自己的域名，靠这一条拦下，读不到收藏。
// 请求体超过上限的，头一到就拒收，不先把它收进内存；连上了半天不发完的，到时间就断开。收全交出去了的一直等到有回话：
// 活已经在做，这时断开，对方只当没成，himind 这边却照样做完了（电脑忙时保存一条要半分钟以上，插件说没连上，其实存好了）。
// 回话写出去了，对方半天一点都不收的，也断开。
// 共享给本机其他程序的那个服务（docs/adr/0018）照另一套：只收不带 Origin 的、对方断开就取消那一件。
//
// 用系统的 socket 听，不用 Network 框架的 NWListener：刚停掉的后台（或检查里的假后台）回过话的连接还在
// 系统里留半分钟（TIME_WAIT），NWListener 这时听同一个端口会失败（实测，开了 allowLocalEndpointReuse 也一样），
// 后台重启、升级后就要等半分钟才收得到东西；系统 socket 带上 SO_REUSEADDR 马上能听，有人正在听时照样报错。
final class HTTPServer: Sendable {
    typealias Handler = @Sendable (Request) async -> Response

    struct Failure: Error, CustomStringConvertible {
        let step: String
        let code: Int32
        var portTaken: Bool { code == EADDRINUSE }
        var description: String { "本地接口\(step)失败：\(String(cString: strerror(code)))" }
    }

    static let maxHeadBytes = 64 * 1024
    /// 本机传 16MB 也只要几毫秒；超过这么久还没收完的多半是卡住了，断开，免得一直占着内存
    static let idleSeconds = 30.0
    /// 实际在听的端口（写 0 时是系统挑的）
    let port: UInt16
    private let listening: Int32
    private let handler: Handler
    private let maxBodyBytes: Int
    private let rules: ServerRules
    private let idle: Double
    private let queue = DispatchQueue(label: "himind.本地接口")
    private let accepting: any DispatchSourceRead
    private let closed = DispatchSemaphore(value: 0)

    /// 马上开始占住端口：port 写 0 由系统挑一个空着的（检查用）；同一个端口已经有人在听时报错（portTaken）。
    /// 调 start() 才开始接连接；rules 不写是本地接口的规矩；idle 是连上以后多久还没收全就断开（检查写短的）
    init(port: UInt16, maxBodyBytes: Int, rules: ServerRules = .localAPI, idle: Double = idleSeconds, handler: @escaping Handler) throws {
        let listening = socket(AF_INET, SOCK_STREAM, 0)
        guard listening >= 0 else { throw Failure(step: "建 socket", code: errno) }
        do {
            var on: Int32 = 1
            setsockopt(listening, SOL_SOCKET, SO_REUSEADDR, &on, socklen_t(MemoryLayout<Int32>.size))
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = port.bigEndian
            address.sin_addr.s_addr = inet_addr(LocalEndpoint.host)
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            try Self.check("占端口", withUnsafeMutablePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(listening, $0, length) }
            })
            try Self.check("听", listen(listening, 64))
            try Self.check("读端口", withUnsafeMutablePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(listening, $0, &length) }
            })
            _ = fcntl(listening, F_SETFL, O_NONBLOCK)
        } catch {
            close(listening)
            throw error
        }
        self.listening = listening
        self.port = UInt16(bigEndian: UInt16(truncatingIfNeeded: Self.boundPort(listening)))
        self.handler = handler
        self.maxBodyBytes = maxBodyBytes
        self.rules = rules
        self.idle = idle
        accepting = DispatchSource.makeReadSource(fileDescriptor: listening, queue: queue)
    }

    func start() {
        accepting.setEventHandler { [weak self] in self?.acceptAll() }
        accepting.setCancelHandler { [listening, closed] in
            close(listening)
            closed.signal()
        }
        accepting.resume()
    }

    /// 停止听；返回时端口已经放开，马上能再开一个（检查里关了又开）
    func stop() {
        accepting.cancel()
        _ = closed.wait(timeout: .now() + 2)
    }

    private func acceptAll() {
        while true {
            let client = accept(listening, nil, nil)
            guard client >= 0 else { return }  // 没有等着的了（EAGAIN），或者这一个没接成，等下一次
            serve(client)
        }
    }

    private func serve(_ client: Int32) {
        var on: Int32 = 1
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))  // 对方先断开时不让整个后台被系统杀掉
        let exchange = Exchange(DispatchIO(type: .stream, fileDescriptor: client, queue: queue) { _ in close(client) })
        exchange.io.setLimit(lowWater: 1)
        // 到点还没收全的断开；收全交出去了就不断（交出去时 task 已经有了）
        queue.asyncAfter(deadline: .now() + idle) { if exchange.task == nil { exchange.finish() } }
        exchange.io.read(offset: 0, length: .max, queue: queue) { [weak self] done, data, _ in
            guard let self else { return }
            guard !exchange.answered else {
                // 交出去以后对方断开了（读到头）：照规矩取消还在做的那一件
                if done, self.rules.cancelsOnHangUp, !exchange.sent { exchange.task?.cancel() }
                return
            }
            data?.enumerateBytes { bytes, _, _ in exchange.buffer.append(bytes.baseAddress!, count: bytes.count) }
            received(exchange)
            if done && !exchange.answered { exchange.finish() }  // 没发完就断开了
        }
    }

    private func received(_ exchange: Exchange) {
        if exchange.head == nil {
            switch RequestHead.parse(exchange.buffer) {
            case .incomplete where exchange.buffer.count > Self.maxHeadBytes:
                return send(rules.reject("请求头太大", 431), on: exchange, origin: nil)
            case .incomplete: return
            case .invalid: return send(rules.reject("看不懂这个请求", 400), on: exchange, origin: nil)
            case .complete(let head):
                if let early = rules.early(head, maxBodyBytes) { return send(early, on: exchange, origin: head.headers["origin"]) }
                exchange.head = head
            }
        }
        guard let head = exchange.head, case let length = head.length.bytes, exchange.buffer.count - head.bodyStart >= length else { return }
        exchange.answered = true  // 正文收全了，后面再来的不管
        let start = exchange.buffer.startIndex + head.bodyStart
        let request = Request(head: head, body: Data(exchange.buffer[start..<start + length]))
        exchange.task = Task { [handler, queue] in
            let response = await handler(request)
            queue.async { self.send(response, on: exchange, origin: request.origin) }
        }
    }

    /// 照规矩补上头再回话（插件的 CORS）；写完就断开。只在本地接口那条队列上调
    private func send(_ response: Response, on exchange: Exchange, origin: String?) {
        exchange.answered = true
        exchange.sent = true
        let bytes = rules.decorate(response, origin).serialized().withUnsafeBytes { DispatchData(bytes: $0) }
        exchange.io.write(offset: 0, data: bytes, queue: queue) { done, _, _ in
            exchange.taken += 1
            if done { exchange.finish() }
        }
        Self.watch(exchange, on: queue, every: idle)
    }

    /// 回话写出去以后，对方连着 idle 那么久一点都没收走，断开：不然这条连接和这份回话一直占着。收得慢、一直在收的不算
    /// 不挂在服务器身上：这个闹钟要是攥着服务器，停掉的后台连着它那十几个联网会话，都要等满 idle 才放得掉
    private static func watch(_ exchange: Exchange, on queue: DispatchQueue, every idle: Double) {
        let before = exchange.taken
        queue.asyncAfter(deadline: .now() + idle) { [weak exchange] in
            guard let exchange else { return }
            if exchange.taken == before { exchange.finish() } else { watch(exchange, on: queue, every: idle) }
        }
    }

    /// Host 头写的是本机：127.0.0.1、localhost，后面可以带端口
    static func isLocalName(_ host: String?) -> Bool {
        guard let host, let name = host.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).first else { return false }
        return name == LocalEndpoint.host || name.lowercased() == "localhost"
    }

    private static func check(_ step: String, _ result: Int32) throws {
        if result != 0 { throw Failure(step: step, code: errno) }
    }

    private static func boundPort(_ listening: Int32) -> in_port_t {
        var address = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(listening, $0, &length) }
        }
        return address.sin_port
    }
}

private extension RequestHead.Length {
    /// 头一到就把写错的拒收了，走到这里的没写长度就是 0
    var bytes: Int { if case .bytes(let bytes) = self { bytes } else { 0 } }
}

/// 一个连接上收到的东西。只在本地接口那条队列上读写，所以不用加锁
private final class Exchange: @unchecked Sendable {
    let io: DispatchIO
    var buffer = Data()
    var head: RequestHead?
    /// 已经回话（或者要回话）了，后面再收到的都不管
    var answered = false
    /// 回话已经开始写出去了（这之后读到头是自己断开的，不算对方断开）
    var sent = false
    /// 对方收走过几回（回话是一段一段写出去的，对方不收就写不动）
    var taken = 0
    /// 收全以后交给处理的那一件
    var task: Task<Void, Never>?
    private var finished = false

    init(_ io: DispatchIO) { self.io = io }

    /// 断开连接（只断一次）
    func finish() {
        guard !finished else { return }
        finished = true
        io.close(flags: .stop)
    }
}
