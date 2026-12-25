import Foundation
import Shared

// 给 GitHub 项目换封面的接口（Shared 的 ProjectCoverAPI，GitHub这条线第 09 张）：网页经外框转过来，外框是本机程序、不带 Origin。带 Origin 的一律不收。
struct CoverRoutes: Sendable {
    typealias API = ProjectCoverAPI
    let desk: CoverDesk
    let painter: CoverPainter
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("POST", API.use):
                let (id, name) = try Self.fields(request.body, "name", says: "要写换成哪一张")
                return .encoded(try await desk.use(name, item: id))
            case ("POST", API.add):
                let (id, path) = try Self.fields(request.body, "path", says: "要写图片的完整路径")
                guard path.hasPrefix("/") else { throw Rejection.badRequest("path 要写图片的完整路径") }
                return .encoded(try await desk.add(path, item: id))
            case ("POST", API.draw): return .encoded(try await painter.draw(try Self.item(request.body)))
            case ("POST", API.batch):
                let body = try RequestBody.fields(request.body, known: ["ids", "order"])
                guard let ids = body["ids"]?.array?.map(\.int), !ids.isEmpty, !ids.contains(nil) else { throw Rejection.badRequest("ids 要写几个项目的编号") }
                return .encoded(try await painter.draw(ids.compactMap(\.self), order: body["order"] == .bool(true)))
            case ("POST", API.cancel):
                try await library.cancelWaitingCovers()
                return .encoded(try await library.redraws())
            case ("POST", API.dismiss):
                let id = try Self.item(request.body)
                try await library.dismissRedraw(id)
                return .encoded(try await library.redraw(of: id))
            case ("GET", API.redraws): return .encoded(try await library.redraws())
            case ("GET", API.prompt): return .encoded(try await library.coverPrompt())
            case ("POST", API.prompt):
                let body = try RequestBody.fields(request.body, known: ["text"])
                guard body["text"] == nil || body["text"]?.string != nil else { throw Rejection.badRequest("text 要写提示词") }
                return .encoded(try await library.setCoverPrompt(body["text"]?.string))
            case (_, let path) where API.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("更换封面时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private static func item(_ body: Data) throws -> Int64 {
        guard let id = try RequestBody.fields(body, known: ["id"])["id"]?.int else { throw Rejection.badRequest("id 要写项目的编号") }
        return id
    }

    private static func fields(_ body: Data, _ key: String, says: String) throws -> (Int64, String) {
        let body = try RequestBody.fields(body, known: ["id", key])
        guard let id = body["id"]?.int else { throw Rejection.badRequest("id 要写项目的编号") }
        guard let value = body[key]?.string, !value.isEmpty else { throw Rejection.badRequest("\(key) \(says)") }
        return (id, value)
    }
}
