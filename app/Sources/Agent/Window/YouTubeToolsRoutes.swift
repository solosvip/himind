import Foundation
import Shared

// YouTube 工具的接口（YouTube这条线第 08 张，Shared 的 YouTubeToolsAPI）：设置里那一行问下好没有、在下到几成、各是哪一版；
// 点「下载」「检查更新」开始了就回，进度再问。只收不带 Origin 的（窗口经外框转过来）。
struct YouTubeToolsRoutes: Sendable {
    let tools: YouTubeTools

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        switch request.method {
        case "GET": return .encoded(await tools.status())
        case "POST":
            do {
                let fields = try RequestBody.fields(request.body, known: ["action"])
                guard let raw = fields["action"]?.string, let action = YouTubeToolsAPI.Action(rawValue: raw) else {
                    throw Rejection.badRequest("action 只能写 \(YouTubeToolsAPI.Action.allCases.map(\.rawValue).joined(separator: " 或 "))")
                }
                switch action {
                case .download: await tools.startDownload()
                case .update: await tools.startUpdate()
                }
                return .encoded(await tools.status())
            } catch let rejection as Rejection {
                return .rejected(rejection.message, status: rejection.status)
            } catch {
                return .rejected("\(error)", status: 400)
            }
        default: return .rejected("\(request.path) 不收 \(request.method)", status: 405)
        }
    }
}
