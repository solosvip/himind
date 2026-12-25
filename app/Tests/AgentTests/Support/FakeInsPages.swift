import Foundation
@testable import Agent

/// 本机的假 Instagram 网站（Instagram这条线第 08 张）：没登录时打得开的帖子页，照 2026-12-25 真网站的回话写，绝不连真的 Instagram：
///   /p/<编号>/   网页里好几段 <script type="application/json">，帖子和评论写在里面、外面套着好多层
/// 不说自己是在「打开一页」的（没有 Sec-Fetch-Mode: navigate）、没有这一条的、要登录才看得到的，都回 200 的「出错了」那一页。
final class FakeInsPages: @unchecked Sendable {
    private let lock = NSLock()
    private var pages: [String: String] = [:]
    private var next: [Response] = []
    private var paths: [String] = []
    private var broken = false
    private var server: HTTPServer?

    static func start() throws -> FakeInsPages {
        let fake = FakeInsPages()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    func stop() { server?.stop() }

    var endpoints: PublicPages.Endpoints {
        let port = server?.port ?? 0
        return PublicPages.Endpoints(ask: { [weak self] url in
            // 断网：指到没人听的端口上
            URL(string: "http://127.0.0.1:\(self?.offline == true ? 9 : port)\(url.path)")!
        })
    }

    /// 问过哪几个地址，照先后
    var asked: [String] { lock.withLock { paths } }
    var offline: Bool {
        get { lock.withLock { broken } }
        set { lock.withLock { broken = newValue } }
    }

    /// 放上一条：raw 是 { media, comments }（FakeIns.Taken 编的）；code 是另起的编号
    func put(_ raw: JSONValue, code: String = FakeIns.code) {
        guard case .object(var media) = raw["media"] else { return }
        media["code"] = .string(code)
        let edges = (raw["comments"].array ?? []).map { JSONValue.object(["node": $0, "cursor": .string("x")]) }
        let post = JSONValue.object(["xig_polaris_media": .object(["if_not_gated_logged_out": .object(media)])])
        let said = JSONValue.object(["xig_polaris_media": .object(["comments_connection": .object(["edges": .array(edges)])])])
        lock.withLock { pages[code] = Self.page([.object(["config": .string("taken_at 不在这一段")]), post, said]) }
    }

    /// 打得开、里面却没有这一条（Instagram 换了写法）
    func empty(_ code: String) { lock.withLock { pages[code] = Self.page([]) } }

    /// 接下来的几回都这么回
    func reply(_ response: Response, times: Int = 1) { lock.withLock { next += Array(repeating: response, count: times) } }

    static let login = Response(status: 302, headers: [("Location", "https://www.instagram.com/accounts/login/?next=/p/x/")])

    private func answer(_ request: Request) -> Response {
        lock.withLock {
            paths.append(request.path)
            if !next.isEmpty { return next.removeFirst() }
            let code = request.path.split(separator: "/").last.map(String.init) ?? ""
            let html = request.head.headers["sec-fetch-mode"] == "navigate" ? pages[code] : nil
            return Response(status: 200, headers: [("Content-Type", "text/html; charset=utf-8")],
                            body: Data((html ?? #"<html><script>{"page_logging":{"name":"httpErrorPage"}}</script></html>"#).utf8))
        }
    }

    private static func page(_ parts: [JSONValue]) -> String {
        let scripts = parts.map { part in
            let wrapped = JSONValue.object(["require": .array([.array([.string("RelayPrefetchedStreamCache"), .object(["__bbox": .object(["data": part])])])])])
            let text = String(decoding: (try? wrapped.encoded()) ?? Data(), as: UTF8.self).replacingOccurrences(of: "</", with: #"<\/"#)
            return #"<script type="application/json"  data-content-len="1" data-sjs>"# + text + "</script>"
        }
        return "<!DOCTYPE html><html><head><title>Instagram</title></head><body>" + scripts.joined(separator: "\n") + "</body></html>"
    }
}
