import Foundation
@testable import Agent

/// 假 GitHub 里仓库文件的那一半（GitHub这条线第 18 张）：接口给的整份文件名单，和一个个文件本身。项目全是编的。
final class FakeGitHubFiles: @unchecked Sendable {
    private let lock = NSLock()
    /// 项目编号 → 文件名单
    private var lists: [String: [(path: String, size: Int)]] = [:]
    /// 「/作者/名字/raw/HEAD/路径」→ 内容
    private var bodies: [String: Data] = [:]
    private var wait: Int?
    private var asks: [String] = []

    /// 问过哪些，照先后：「名单 501」「文件 docs/shot.png」
    var asked: [String] { lock.withLock { asks } }
    /// 接口说次数用完了，过几秒再来；nil 是够用
    var tooFast: Int? {
        get { lock.withLock { wait } }
        set { lock.withLock { wait = newValue } }
    }

    func list(_ id: String, _ files: [(String, Int)]) { lock.withLock { lists[id] = files.map { (path: $0.0, size: $0.1) } } }
    func put(_ project: String, _ path: String, _ body: Data) { lock.withLock { bodies["/\(project)/raw/HEAD/\(path)"] = body } }

    /// 不是问仓库文件的回 nil
    func answer(_ request: Request) -> Response? {
        lock.withLock {
            if let found = request.path.wholeMatch(of: /\/repositories\/(\d+)\/git\/trees\/HEAD/) {
                asks.append("名单 \(found.output.1)")
                if let wait { return Response(status: 429, headers: [("Retry-After", String(wait))]) }
                guard let list = lists[String(found.output.1)] else { return Response(status: 409) }
                let rows = [["path": "docs", "type": "tree"]] + list.map { ["path": $0.path, "type": "blob", "size": $0.size] as [String: Any] }
                return Response(status: 200, headers: [("Content-Type", "application/json")],
                                body: try! JSONSerialization.data(withJSONObject: ["sha": "made-up", "tree": rows, "truncated": false]))
            }
            guard let at = request.path.range(of: "/raw/HEAD/") else { return nil }
            asks.append("文件 \(request.path[at.upperBound...])")
            guard let body = bodies[request.path] else { return Response(status: 404) }
            return Response(status: 200, headers: [("Content-Type", "image/png")], body: body)
        }
    }
}
