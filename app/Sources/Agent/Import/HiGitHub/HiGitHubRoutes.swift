import Foundation
import Shared

// 从 HiGitHub 导入的接口（Shared 的 HiGitHubAPI，GitHub这条线第 06 张）：网页经外框转过来，外框是本机程序、不带 Origin。带 Origin 的一律不收。
struct HiGitHubRoutes: Sendable {
    typealias API = HiGitHubAPI
    let importer: HiGitHubImporter

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", API.state): return .encoded(try await importer.state())
            case ("POST", API.look): return .encoded(try await importer.look(path: try Self.path(request.body, known: ["path"])))
            case ("POST", API.start):
                guard case .bool(let archived)? = try RequestBody.fields(request.body, known: ["path", "archived"])["archived"] else {
                    throw Rejection.badRequest("archived 要写 true 或 false")
                }
                return .encoded(try await importer.start(path: try Self.path(request.body, known: ["path", "archived"]), archived: archived))
            case ("POST", API.readmes):
                let action = try RequestBody.fields(request.body, known: ["action"])["action"]?.string.flatMap(API.Readmes.Action.init(rawValue:))
                guard let action else { throw Rejection.badRequest("action 要写 pause、resume、retry 里的一个") }
                return .encoded(try await importer.readmes(action))
            case (_, let path) where API.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("从 HiGitHub 导入时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private static func path(_ body: Data, known: Set<String>) throws -> String {
        guard let path = try RequestBody.fields(body, known: known)["path"]?.string, path.hasPrefix("/") else {
            throw Rejection.badRequest("path 要写导出文件的完整路径")
        }
        return path
    }
}
