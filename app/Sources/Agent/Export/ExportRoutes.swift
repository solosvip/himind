import Foundation
import Shared

// 导出整条收藏的接口（Shared 的 ExportAPI，媒体下载第 04 张）：网页经外框转过来，外框是本机程序、不带 Origin。带 Origin 的一律不收。
struct ExportRoutes: Sendable {
    let exporter: Exporter

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", ExportAPI.state): return .encoded(await exporter.state())
            case ("POST", ExportAPI.start):
                guard let body = try? WindowAPI.decoder.decode(ExportAPI.Request.self, from: request.body) else {
                    throw Rejection.badRequest("正文要写 ids（要导出的收藏）、format（media、markdown、html）、folder（导到哪个文件夹的完整路径）")
                }
                return .encoded(try await exporter.start(body))
            case ("POST", ExportAPI.cancel): return .encoded(try await exporter.cancel())
            case (_, let path) where ExportAPI.paths.contains(path):
                return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("导出时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
}
