import Foundation
@testable import Agent

// 假的网站（沉淀查证的检查）：记过的路径回记着的那一页，别的回 404；打开过哪几页记在 asked 里。借后台自己的本地服务器来听（只认本机）。
final class FakeWebsite: @unchecked Sendable {
    private let lock = NSLock()
    private let pages: [String: Response]
    private var paths: [String] = []
    private var server: HTTPServer?

    private init(_ pages: [String: Response]) { self.pages = pages }

    static func start(_ pages: [String: Response]) throws -> FakeWebsite {
        let fake = FakeWebsite(pages)
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in fake.answer(request.path) }
        server.start()
        fake.server = server
        return fake
    }

    /// 打开公开的网址时换成打开这里（路径照原样；Linux 上 .path 会吃掉末尾的斜杠，「/html/」就成了「/html」）
    var web: WebQuotes {
        let port = server?.port ?? 0
        return WebQuotes(network: Downloads.offlineNetwork) { URL(string: "http://127.0.0.1:\(port)\($0.path(percentEncoded: true))")! }
    }

    var asked: [String] { lock.withLock { paths } }

    func stop() { server?.stop() }

    private func answer(_ path: String) -> Response {
        lock.withLock { paths.append(path) }
        return pages[path] ?? Response(status: 404, body: Data("没有这一页".utf8))
    }

    static func html(_ body: String) -> Response {
        Response(status: 200, headers: [("Content-Type", "text/html; charset=utf-8")], body: Data("<html><body>\(body)</body></html>".utf8))
    }

    static func jump(_ to: String) -> Response { Response(status: 302, headers: [("Location", to)]) }
}
