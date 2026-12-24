import Foundation
import Shared

// 「找」的接口（Shared 的 KnowledgeAPI.find，样例 app/Tests/Samples/knowledge/find.json）。带 Origin 的一律不收。
struct KnowledgeFindRoutes: Sendable {
    let finder: KnowledgeFinder
    /// 问话最长这么多个字
    static let longest = 500

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.method == "GET" else { return .rejected("\(request.path) 不收 \(request.method)", status: 405) }
        let q = String((request.query["q"] ?? "").prefix(Self.longest))
        do {
            // words=1 只按字找
            return .encoded(try await finder.search(q, wait: request.query["wait"] == "1", plain: request.query["words"] == "1"))
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("知识库出错了，详细信息已记录在后台日志中", status: 500)
        }
    }
}
