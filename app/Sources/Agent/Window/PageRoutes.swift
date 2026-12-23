import Foundation
import Shared

/// 窗口里装原版的框要的（Shared 的 PageFile）：/v1/pages/<收藏编号> 是原版.html（公众号这条线第 03 张），
/// /v1/pages/<收藏编号>/<名字> 是普通网页的原版要的样式、图、字体、页内的框（网页这条线第 03 张，正在补下的等它下完）。
/// 只给外框的原生请求（不带 Origin）；公众号原版里的图走列表图片那条路（ListImageRoutes）。
struct PageRoutes: Sendable {
    let library: Library
    let parts: PageParts

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.method == "GET" else { return .rejected("这个接口只收 GET", status: 405) }
        guard request.query.isEmpty, let (item, name) = PageFile.wanted(requestPath: request.path) else { return .rejected("没有这篇原版", status: 404) }
        do {
            if let name {
                guard let part = try await parts.part(name, item: item) else { return .rejected("原版里没有这一样", status: 404) }
                return Response(status: 200, headers: [("Content-Type", PagePack.type(name, part)), ("Cache-Control", "no-store")], body: part)
            }
            guard let page = try await library.originalPage(item: item) else { return .rejected("没有这篇原版", status: 404) }
            return Response(status: 200, headers: [("Content-Type", "text/html; charset=utf-8"), ("Cache-Control", "no-store")], body: page)
        } catch {
            AgentLog.write("原版没读成：\(error)")
            return .rejected("没有这篇原版", status: 404)
        }
    }
}
