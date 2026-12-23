import Foundation
import Shared

// 公众号原版里点了一段视频（Shared 的 WechatVideoAPI，公众号这条线第 20 张）：网页经外框转过来，外框是本机程序、不带 Origin，带 Origin 的一律不收。
// 之后播放器按段要的走图片那条路（ListImageRoutes 认出 wxvideo 交给 WechatVideos）。
struct WechatVideoRoutes: Sendable {
    let videos: WechatVideos

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.method == "POST" else { return .rejected("\(request.path) 只收 POST", status: 405) }
        guard let asked = try? JSONDecoder().decode(WechatVideoAPI.Request.self, from: request.body) else {
            return .rejected("正文要写成 {\"id\": 收藏编号, \"video\": \"wxv_…\"}", status: 400)
        }
        do {
            return .encoded(try await videos.play(item: asked.id, video: asked.video))
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("取公众号视频时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
}
