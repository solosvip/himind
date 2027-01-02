import Foundation
import Shared

// 图里的字（Shared 的 PictureAPI，图片文字第 01 张）：一条收藏里各张图认到哪了，叫后台认几张。网页经外框转过来。带 Origin 的一律不收。
struct PictureRoutes: Sendable {
    let library: Library

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", PictureAPI.pictures):
                guard let id = request.query["id"].flatMap(Int64.init), id > 0 else { return .rejected("id 要收藏的编号", status: 400) }
                return .encoded(try await library.pictures(of: id))
            case ("POST", PictureAPI.read):
                let fields = try RequestBody.fields(request.body, known: ["id", "files"]), files = (fields["files"]?.array ?? []).compactMap(\.string)
                guard let id = fields["id"]?.int, id > 0, !files.isEmpty else { return .rejected("id 要收藏的编号，files 要图片的文件名", status: 400) }
                return .encoded(try await library.readPictures(.init(id: id, files: files)))
            case (_, let path) where PictureAPI.paths.contains(path): return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("读取图片文字时出错，详细信息已记录在后台日志中", status: 500)
        }
    }
}
