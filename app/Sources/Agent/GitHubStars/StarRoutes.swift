import Foundation
import Shared

// 跟着 GitHub 星标用的接口（Shared 的 GitHubStarsAPI，GitHub这条线第 07 张）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收：插件、网页都看不到用户名、碰不到钥匙。正文多写了别的、类型不对都拒收，原话写清楚哪里不对。
struct StarRoutes: Sendable {
    typealias API = GitHubStarsAPI
    let follower: StarFollower
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", API.stars): return .encoded(try await follower.status())
            case ("GET", API.log): return .encoded(try await library.starLog())
            case ("PUT", API.stars): return .encoded(try await follower.turn(try Self.flag("on", request.body)))
            case ("POST", API.user): return .encoded(try await follower.follow(try Self.text("user", request.body)))
            case ("POST", API.start): return .encoded(try await follower.choose(all: try Self.flag("all", request.body)))
            case ("POST", API.key): return .encoded(try await follower.setKey(try Self.text("key", request.body)))
            case ("POST", API.look), ("POST", API.remove):
                _ = try RequestBody.fieldsOrEmpty(request.body, known: [])
                return .encoded(request.path == API.look ? try await follower.look() : try await follower.forget())
            case (_, let path) where API.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("设置 GitHub 星标时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private static func flag(_ name: String, _ body: Data) throws -> Bool {
        guard case .bool(let value)? = try RequestBody.fields(body, known: [name])[name] else { throw Rejection.badRequest("\(name) 要写 true 或 false") }
        return value
    }

    private static func text(_ name: String, _ body: Data) throws -> String {
        guard case .string(let value)? = try RequestBody.fields(body, known: [name])[name], value.count <= 300 else {
            throw Rejection.badRequest("\(name) 要写成一段字，300 字以内")
        }
        return value
    }
}
