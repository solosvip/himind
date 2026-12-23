import Foundation
import Shared

/// 插件存好正文以后接着交这一页的原版（网页这条线第 03 张）：POST /v1/page?item=<收件回的编号>&width=…&height=…，正文就是 Chrome 打的那个包。
/// 打不成包、太大没交的，带 problem 不带正文：记下为什么，详情里照它说。只收插件发来的。
/// 拆包不占资料库：拆好了才进去写，这中间收件、取列表照常。
struct PagePackRoutes: Sendable {
    let library: Library
    let parts: PageParts

    func handle(_ request: Request) async -> Response {
        guard request.origin?.hasPrefix("chrome-extension://") == true else { return .rejected("只收浏览器插件发来的请求", status: 403) }
        guard request.method == "POST" else { return .rejected("这个接口只收 POST", status: 405) }
        guard let item = request.query["item"].flatMap(Int64.init), item > 0 else { return .rejected("没说是哪一条的原版", status: 400) }
        do {
            if let said = request.query["problem"] {
                guard let problem = PagePack.Problem(rawValue: said) else { return .rejected("不认识的一项：\(said)", status: 400) }
                try await library.notePageProblem(problem, item: item)
                return Self.done
            }
            guard let screen = Self.screen(request.query) else { return .rejected("没说网页当时多宽多高", status: 400) }
            let body = request.body
            let pack: PagePack
            do { pack = try await Task.detached(priority: .userInitiated) { try PagePack(body, screen: screen) }.value } catch {
                AgentLog.write("原版拆不开（\(body.count) 字节）：\(error)")
                try await library.notePageProblem(.unreadable, item: item)
                return .rejected("himind 无法读取此网页的原版", status: 400)
            }
            try await library.storePage(pack, item: item)
            await parts.fill(item)
            return Self.done
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("原版没存成：\(error)")
            return .rejected("保存原版时出错，请稍后重试（详细信息已记录在后台日志中）", status: 500)
        }
    }

    private static let done = Response.json(.object(["status": .string("ok")]))

    /// 存的那一刻网页那一块多宽多高：写错的、大得不像屏幕的不认
    private static func screen(_ query: [String: String]) -> PageStyle.Screen? {
        guard let width = query["width"].flatMap(Double.init), let height = query["height"].flatMap(Double.init),
              (1...20000).contains(width), (1...20000).contains(height) else { return nil }
        return PageStyle.Screen(width: width, height: height)
    }
}
