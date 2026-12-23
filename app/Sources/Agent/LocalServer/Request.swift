import Foundation

// 本地接口收到的一次请求（HTTP/1.1，一个连接只收一个请求，回完就断开）。
struct Request: Sendable {
    var head: RequestHead
    var body: Data

    var method: String { head.method }
    var path: String { head.path }
    var query: [String: String] { head.query }
    var origin: String? { head.headers["origin"] }
}

/// 请求的头：收到空行就能读出来，正文还没收全也行（够判断要不要先拒收）
struct RequestHead: Sendable {
    var method: String
    /// 不带问号后面那段
    var path: String
    /// 问号后面那段，?limit=50&after=3 → ["limit": "50", "after": "3"]
    var query: [String: String] = [:]
    /// 名字一律小写
    var headers: [String: String]
    /// 正文从收到的字节里第几个开始
    var bodyStart: Int

    enum Length: Equatable {
        case none        // 没写：GET 这类没有正文
        case bytes(Int)
        case invalid     // 写了但不是不小于 0 的整数
    }

    var length: Length {
        guard let text = headers["content-length"] else { return .none }
        guard let bytes = Int(text), bytes >= 0 else { return .invalid }
        return .bytes(bytes)
    }

    enum Parsed {
        case incomplete
        case invalid
        case complete(RequestHead)
    }

    static func parse(_ buffer: Data) -> Parsed {
        guard let end = buffer.firstRange(of: Data("\r\n\r\n".utf8)) else { return .incomplete }
        guard let text = String(data: buffer[buffer.startIndex..<end.lowerBound], encoding: .utf8) else { return .invalid }
        var lines = text.components(separatedBy: "\r\n")
        let first = lines.removeFirst().split(separator: " ")
        guard first.count == 3, first[2].hasPrefix("HTTP/1.") else { return .invalid }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { return .invalid }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let target = URLComponents(string: String(first[1]))
        var query: [String: String] = [:]
        for item in target?.queryItems ?? [] { query[item.name] = item.value ?? "" }
        return .complete(RequestHead(method: String(first[0]), path: target?.path ?? "", query: query, headers: headers,
                                     bodyStart: buffer.distance(from: buffer.startIndex, to: end.upperBound)))
    }
}
