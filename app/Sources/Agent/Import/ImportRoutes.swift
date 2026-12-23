import Foundation
import Shared

// 导入旧推文数据库的接口（Shared 的 ImportAPI，第 1 段第 35 张工单）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收。开始的正文 {"path": "<旧库文件的完整路径>"}，暂停、接着的正文 {"paused": true|false}。
struct ImportRoutes: Sendable {
    let importer: OldTweetImporter

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", ImportAPI.state): return .encoded(try await importer.state())
            case ("POST", ImportAPI.start):
                guard case .string(let path)? = try RequestBody.fieldsOrEmpty(request.body)["path"], path.hasPrefix("/") else {
                    throw Rejection.badRequest("path 要写旧推文数据库文件的完整路径")
                }
                return .encoded(try await importer.start(path: path))
            case ("POST", ImportAPI.pause):
                guard case .bool(let paused)? = try RequestBody.fieldsOrEmpty(request.body)["paused"] else { throw Rejection.badRequest("paused 要写成 true 或者 false") }
                return .encoded(try await importer.setPaused(paused))
            case (_, let path) where ImportAPI.paths.contains(path):
                return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("导入旧推文时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

}
