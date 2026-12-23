import Foundation
import Shared

// 设置里登录、退出 ChatGPT 用的接口（Shared 的 ChatGPTAPI，本机 AI 工具第 05 张）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收：插件、网页都动不了用户的 ChatGPT 登录。正文写 {}，多写了别的拒收。
struct ChatGPTRoutes: Sendable {
    let account: ChatGPTAccount

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", ChatGPTAPI.state): return .encoded(try await account.state())
            case ("POST", ChatGPTAPI.signIn):
                _ = try RequestBody.fieldsOrEmpty(request.body, known: [])
                return .encoded(try await account.signIn())
            case ("POST", ChatGPTAPI.cancel):
                _ = try RequestBody.fieldsOrEmpty(request.body, known: [])
                return .encoded(await account.cancelSignIn())
            case ("POST", ChatGPTAPI.signOut):
                _ = try RequestBody.fieldsOrEmpty(request.body, known: [])
                return .encoded(try await account.signOut())
            case (_, let path) where ChatGPTAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("ChatGPT 登录出错：\(error)", status: 500)
        }
    }
}
