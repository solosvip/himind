import Foundation
import Shared

/// 会动的网页的源代码（网页这条线第 09 张）：
/// POST /v1/live?item=<收藏编号>：插件交来一整份（LivePack），收下就回，试放在后面慢慢做。只收插件发来的。
/// GET /v1/live/<收藏编号>?at=<网站和路径>：窗口里放的时候一样样来要。只给外框的原生请求（不带 Origin）。
struct LivePageRoutes: Sendable {
    let library: Library
    let pages: LivePages

    func handle(_ request: Request) async -> Response {
        do {
            return request.path == LiveAddress.prefix ? try await take(request) : try await give(request)
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("源代码没收成、没读成：\(error)")
            return .rejected("读写网页的源代码时出错，请稍后重试（详细信息已记录在后台日志中）", status: 500)
        }
    }

    private func take(_ request: Request) async throws -> Response {
        guard request.origin?.hasPrefix("chrome-extension://") == true else { return .rejected("只收浏览器插件发来的请求", status: 403) }
        guard request.method == "POST" else { return .rejected("这个接口只收 POST", status: 405) }
        guard let item = request.query["item"].flatMap(Int64.init), item > 0 else { return .rejected("没说是哪一条的源代码", status: 400) }
        let body = request.body
        let pack: LivePack
        do { pack = try await Task.detached(priority: .userInitiated) { try LivePack(body) }.value } catch {
            AgentLog.write("源代码拆不开（\(body.count) 字节）：\(error)")
            return .rejected("himind 无法读取此网页的源代码", status: 400)
        }
        try await library.keepLive(pack, item: item)
        await pages.add(item)
        return .json(.object(["status": .string("ok")]))
    }

    private func give(_ request: Request) async throws -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.method == "GET" else { return .rejected("这个接口只收 GET", status: 405) }
        guard let item = Int64(request.path.dropFirst(LiveAddress.prefix.count + 1)), let place = request.query["at"],
              let shelf = try await library.liveShelf(item: item),
              let found = try await Task.detached(operation: { try shelf.open(place, item: item) }).value else {
            return .rejected("源代码里没有这一样", status: 404)
        }
        return Response(status: 200, headers: [("Content-Type", found.type), ("Cache-Control", "no-store")], body: found.body)
    }
}
