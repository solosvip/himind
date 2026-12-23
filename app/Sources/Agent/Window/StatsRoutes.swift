import Foundation
import Shared

// 设置「统计」的接口（Shared 的 StatsAPI，统计页第 01 张）：只给 himind 窗口（外框转过来、不带 Origin），只读。
struct StatsRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.path == StatsAPI.stats else { return .rejected("没有这个接口：\(request.path)", status: 404) }
        guard request.method == "GET" else { return .rejected("\(request.path) 不收 \(request.method)", status: 405) }
        do {
            return .encoded(try await library.stats())
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("统计时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
}
