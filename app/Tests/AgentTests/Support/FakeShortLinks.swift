import Foundation
@testable import Agent

// 假的短链接服务（小红书这条线、抖音这条线第 05 张的检查）：问记过的路径（小红书 /a/<一串>、抖音 /<一串>，末尾的斜杠 URL.path 不带）回一个跳转，
// Location 是 jumps 里记的那个长链接；没记的回 404。
// 问过哪几个记在 asked 里（防：长链接也去问、同一条问好几回）。借后台自己的本地服务器来听（只认本机）。
final class FakeShortLinks: @unchecked Sendable {
    private let lock = NSLock()
    private var jumps: [String: String] = [:]
    private var paths: [String] = []
    private var server: HTTPServer?

    static func start() throws -> FakeShortLinks {
        let fake = FakeShortLinks()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    /// 后台问短链接时换成问这里（路径照原样）
    var endpoints: ShortLinks.Endpoints {
        let port = server?.port ?? 0
        return ShortLinks.Endpoints(ask: { URL(string: "http://127.0.0.1:\(port)\($0.path)")! })
    }

    func jump(_ path: String, to target: String) { lock.withLock { jumps[path] = target } }

    var asked: [String] { lock.withLock { paths } }

    func stop() { server?.stop() }

    private func answer(_ request: Request) -> Response {
        lock.withLock {
            paths.append(request.path)
            guard let target = jumps[request.path] else { return Response(status: 404) }
            return Response(status: 302, headers: [("Location", target)])
        }
    }
}
