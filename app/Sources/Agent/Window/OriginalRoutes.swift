import Foundation
import Shared

// 看大图里存只记了原地址的图和动图（Shared 的 OriginalAPI，待定第 42 张）：网页经外框转过来，外框是本机程序、不带 Origin，带 Origin 的一律不收。
// 只下核心库里记着的地址（MediaFetcher 和下载、导出用的同一个：同样认得原网站说没有了、拿到的不是图），下到临时文件里转好回过来，
// 资料库一个字节不动。原网站说没有了、连不上都回「原图已无法访问」。
struct OriginalRoutes: Sendable {
    let library: Library
    let fetcher: MediaFetcher

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.method == "POST" else { return .rejected("\(request.path) 只收 POST", status: 405) }
        guard let asked = try? JSONDecoder().decode(OriginalAPI.Request.self, from: request.body) else {
            return .rejected("正文要写成 {\"src\": \"原网站的地址\"}", status: 400)
        }
        let target = Scratch.path("原图")
        defer { try? FileManager.default.removeItem(at: target) }
        do {
            guard let original = try await library.original(at: asked.src) else { return .rejected("收藏中没有此图片", status: 404) }
            if original.state == .gone { return .rejected(OriginalAPI.unavailable, status: 410) }
            try await fetcher.fetch(asked.src, kind: original.kind, quality: try await library.imageQuality(), to: target)
            let type = original.kind == .clip ? "video/mp4" : "image/webp"
            return Response(status: 200, headers: [("Content-Type", type)], body: try Data(contentsOf: target))
        } catch let failure as MediaFetcher.Failure {
            AgentLog.write("存只记了地址的那张没下成：\(failure)")
            return .rejected(OriginalAPI.unavailable, status: failure.kind == .gone ? 410 : 502)
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("下载原图时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
}
