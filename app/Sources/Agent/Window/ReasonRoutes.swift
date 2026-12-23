import Foundation
import Shared

// 为什么收的接口（Shared 的 ReasonAPI，快速决策和技能第 14 张）：只收不带 Origin 的，插件碰不到。
// 正文写错了回 400；名字重了、排顺序时原因刚变过、还没同意发出去回 409；没有这个原因了回 404。
struct ReasonRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", ReasonAPI.reasons): return .encoded(try await library.reasons())
            case ("POST", ReasonAPI.reasons):
                return .encoded(try await library.createReason(try Self.name(try RequestBody.fields(request.body, known: ["name"]))))
            case ("POST", ReasonAPI.rename):
                let fields = try RequestBody.fields(request.body, known: ["id", "name"])
                return .encoded(try await library.renameReason(try Self.id(fields["id"], "id 要原因的编号"), to: try Self.name(fields)))
            case ("POST", ReasonAPI.remove):
                let fields = try RequestBody.fields(request.body, known: ["id"])
                return .encoded(try await library.removeReason(try Self.id(fields["id"], "id 要原因的编号")))
            case ("POST", ReasonAPI.order):
                let message = "ids 要全部原因的编号，照新的顺序"
                guard case .array(let list)? = try RequestBody.fields(request.body, known: ["ids"])["ids"] else { throw Rejection.badRequest(message) }
                return .encoded(try await library.orderReasons(try list.map { try Self.id($0, message) }))
            case ("POST", ReasonAPI.mark):
                let fields = try RequestBody.fields(request.body, known: ["id", "reason", "add"])
                return .encoded(try await library.markReason(ReasonAPI.Marking(
                    id: try Self.id(fields["id"], "id 要收藏的编号"), reason: try Self.id(fields["reason"], "reason 要原因的编号"),
                    add: try Self.bool(fields["add"], "add 要写 true（记上）或 false（去掉）"))))
            case ("POST", ReasonAPI.filling):
                let fields = try RequestBody.fields(request.body, known: ["on", "agree"])
                let agree = try fields["agree"].map { try Self.bool($0, "agree 要写 true 或 false") } ?? false
                return .encoded(try await library.fillReasons(ReasonAPI.Filling(on: try Self.bool(fields["on"], "on 要写 true 或 false"), agree: agree)))
            case (_, let path) where ReasonAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch let problem as ReasonRecords.Problem {
            return .rejected(problem.message, status: problem.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("修改收藏原因时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private static func id(_ value: JSONValue?, _ message: String) throws -> Int64 {
        guard let id = value?.int, id > 0 else { throw Rejection.badRequest(message) }
        return id
    }

    private static func bool(_ value: JSONValue?, _ message: String) throws -> Bool {
        guard case .bool(let flag)? = value else { throw Rejection.badRequest(message) }
        return flag
    }

    private static func name(_ fields: [String: JSONValue]) throws -> String {
        guard case .string(let name)? = fields["name"] else { throw Rejection.badRequest("name 要原因的名称") }
        return name
    }
}
