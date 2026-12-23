import Foundation
import Network

// 本地接口：只听本机 127.0.0.1 的小 HTTP 服务。一个连接收一个请求、回一段 JSON，回完就断开。
// 网页里的脚本也能往 127.0.0.1 发请求，所以带了 Origin（说明是从某个网页发来的）一律拒绝，只认命令行、插件和自己的界面。

public struct Request: Sendable {
    public let method: String
    public let path: String
    public let query: [String: String]
    public let headers: [String: String]
    public let body: Data
}

public struct Response: Sendable {
    public var status = 200
    public var body: Data

    public init(status: Int = 200, body: Data) { self.status = status; self.body = body }

    public static func json<T: Encodable>(_ value: T, status: Int = 200) -> Response {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return Response(status: status, body: (try? encoder.encode(value)) ?? Data("{}".utf8))
    }

    public static func error(_ message: String, status: Int) -> Response { .json(["error": message], status: status) }
}

public final class LocalServer: @unchecked Sendable {   // 路由只在 start() 之前写，之后只读
    public typealias Handler = @Sendable (Request) async -> Response

    private let listener: NWListener
    private var routes: [String: Handler] = [:]
    private let queue = DispatchQueue(label: "本地接口")
    private let allowedOrigins: Set<String>

    public init(port: UInt16, allowedOrigins: Set<String> = []) throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port)!)
        params.allowLocalEndpointReuse = true
        listener = try NWListener(using: params)
        self.allowedOrigins = allowedOrigins
    }

    public func route(_ method: String, _ path: String, _ handler: @escaping Handler) { routes["\(method) \(path)"] = handler }

    public func start() {
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        listener.start(queue: queue)
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { [weak self] data, _, done, error in
            guard let self else { return connection.cancel() }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let request = Self.parse(buffer) {
                Task { self.send(await self.handle(request), on: connection) }
            } else if done || error != nil || buffer.count > 8 << 20 {
                connection.cancel()
            } else {
                self.receive(connection, buffer: buffer)
            }
        }
    }

    private func handle(_ request: Request) async -> Response {
        if let origin = request.headers["origin"], !allowedOrigins.contains(origin) {
            return .error("不接受网页发来的请求：\(origin)", status: 403)
        }
        guard let handler = routes["\(request.method) \(request.path)"] else { return .error("没有这个接口", status: 404) }
        return await handler(request)
    }

    private func send(_ response: Response, on connection: NWConnection) {
        let reason = [200: "OK", 202: "Accepted", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 409: "Conflict", 500: "Internal Server Error"][response.status] ?? "OK"
        var head = "HTTP/1.1 \(response.status) \(reason)\r\n"
        head += "Content-Type: application/json; charset=utf-8\r\nContent-Length: \(response.body.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + response.body, completion: .contentProcessed { _ in connection.cancel() })
    }

    /// 头收全、正文也按 Content-Length 收全了才算一个完整请求；还差就返回 nil 接着收
    public static func parse(_ data: Data) -> Request? {
        guard let headEnd = data.range(of: Data("\r\n\r\n".utf8)),
              let headText = String(data: data[data.startIndex..<headEnd.lowerBound], encoding: .utf8) else { return nil }
        var lines = headText.components(separatedBy: "\r\n")
        let first = lines.removeFirst().split(separator: " ")
        guard first.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        guard data.distance(from: headEnd.upperBound, to: data.endIndex) >= length else { return nil }
        let body = data[headEnd.upperBound..<data.index(headEnd.upperBound, offsetBy: length)]
        let target = URLComponents(string: String(first[1]))
        var query: [String: String] = [:]
        for item in target?.queryItems ?? [] { query[item.name] = item.value ?? "" }
        return Request(method: String(first[0]), path: target?.path ?? String(first[1]), query: query, headers: headers, body: Data(body))
    }
}
