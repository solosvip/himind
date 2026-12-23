import Foundation
import Shared

// 作者的接口（Shared 的 AuthorAPI，第 1 段第 14 张工单）：网页经外框转过来，外框是本机程序、不带 Origin。
// 和列表、分类一样，带 Origin 的一律不收：插件只收件、查蓝勾，读不到用户存过谁。
// 参数、正文写错了回 400；这个来源里没有这个作者存的了回 404，原话写清楚。
struct AuthorRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", AuthorAPI.authors): return .encoded(try await library.authors(source: try Self.source(request.query["source"])))
            case ("GET", AuthorAPI.profile):
                let source = try Self.source(request.query["source"]), id = try Self.author(request.query["id"])
                guard let profile = try await library.authorProfile(source: source, id: id) else {
                    return .rejected(ItemAuthors.Problem.missing.message, status: ItemAuthors.Problem.missing.status)
                }
                return .encoded(profile)
            case ("POST", AuthorAPI.pin): return .encoded(try await library.pinAuthor(try Self.pin(request.body)))
            case (_, let path) where AuthorAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch let problem as ItemAuthors.Problem {
            return .rejected(problem.message, status: problem.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("读取作者时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    // MARK: - 读参数、正文（多写了别的、类型不对都拒收）

    private static func source(_ value: String?) throws(Rejection) -> String {
        guard let value, !value.isEmpty else { throw .badRequest("source 要来源的编号，例如 x") }
        return value
    }

    private static func author(_ value: String?) throws(Rejection) -> String {
        guard let value, !value.isEmpty else { throw .badRequest("id 要作者编号") }
        return value
    }

    private static func pin(_ body: Data) throws(Rejection) -> AuthorAPI.Pin {
        let fields = try RequestBody.fields(body, known: ["source", "id", "pinned"])
        guard case .string(let source)? = fields["source"], !source.isEmpty else { throw .badRequest("source 要来源的编号，例如 x") }
        guard case .string(let id)? = fields["id"], !id.isEmpty else { throw .badRequest("id 要作者编号") }
        guard case .bool(let pinned)? = fields["pinned"] else { throw .badRequest("pinned 要写 true（置顶）或 false（取消置顶）") }
        return AuthorAPI.Pin(source: source, id: id, pinned: pinned)
    }
}
