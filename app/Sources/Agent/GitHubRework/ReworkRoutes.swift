import Foundation
import Shared

// 重新整理的接口（Shared 的 ProjectReworkAPI，GitHub这条线第 16 张）。带 Origin 的一律不收。
struct ReworkRoutes: Sendable {
    typealias API = ProjectReworkAPI
    let reworker: Reworker
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", API.rework): return .encoded(try await reworker.state())
            case ("POST", API.rework):
                guard let act = try? WindowAPI.decoder.decode(API.Act.self, from: request.body) else {
                    throw Rejection.badRequest("action 要写 start、proceed、pause、finish、retry 里的一个")
                }
                return .encoded(try await reworker.act(act))
            case ("GET", API.samples): return .encoded(try await library.reworkSamples())
            default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("重新整理项目时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
}
