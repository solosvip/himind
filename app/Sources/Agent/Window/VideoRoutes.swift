import Foundation
import Shared

// 详情里视频上的下载按钮（Shared 的 VideoAPI，媒体下载第 03 张）：网页经外框转过来，外框是本机程序、不带 Origin，带 Origin 的一律不收。
// 挑一档就排进马上下（不看「下载媒体」开关），回这个视频现在的样子。
struct VideoRoutes: Sendable {
    let library: Library
    let downloads: Downloads

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.method == "POST" else { return .rejected("\(request.path) 只收 POST", status: 405) }
        guard let asked = try? JSONDecoder().decode(VideoAPI.Request.self, from: request.body) else {
            return .rejected("正文要写成 {\"id\": 收藏编号, \"file\": \"视频的文件名\", \"lines\": 几p}", status: 400)
        }
        do {
            let video = try await library.downloadVideo(item: asked.id, file: asked.file, lines: asked.lines)
            await downloads.kick()
            return .encoded(video)
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("下载视频时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
}
