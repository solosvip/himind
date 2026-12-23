import Foundation
import Shared

// 自动放分类（Shared 的 FilingAPI，快速决策和技能第 12、13 张）：没问通的那几条，「可能是」的那个不是。网页经外框转过来。带 Origin 的一律不收。
struct FilingRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", FilingAPI.stuck): return .encoded(try await library.stuckFilings())
            case ("POST", FilingAPI.retry): return .encoded(try await library.retryFilings())
            case ("POST", FilingAPI.refuse):
                let fields = try RequestBody.fields(request.body, known: ["id", "category"])
                guard let id = fields["id"]?.int, let category = fields["category"]?.int, id > 0, category > 0 else {
                    return .rejected("id 要收藏的编号，category 要分类的编号", status: 400)
                }
                return .encoded(try await library.refuseFiling(.init(id: id, category: category)))
            case (_, let path) where FilingAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("读取自动分类的状态时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
}
