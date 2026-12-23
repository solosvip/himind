import Foundation
import Shared

// 单独下载、单独删除的接口（Shared 的 MediaAPI，下载与导出第 02 张）：网页经外框转过来，外框是本机程序、不带 Origin，带 Origin 的一律不收。
// 正文都是 {"ids": [收藏编号], "file": "文件名"}，file 可以不写；写 file 时只能写一条收藏。
struct MediaRoutes: Sendable {
    let library: Library
    let downloads: Downloads
    let slow: SlowDownloads
    /// 删掉以后「已用空间」要重数
    let storage: StorageMeter
    /// 导出时现下的 YouTube 视频能不能挑 1080p 以上：这台 Mac 上找不找得到 ffmpeg（YouTube这条线第 10 张）
    var converter = VideoConverter.live

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.method == "POST" else { return .rejected("\(request.path) 只收 POST", status: 405) }
        do {
            let target = try Self.target(request.body)
            switch request.path {
            case MediaAPI.state: return .encoded(withConverter(try await library.mediaState(target)))
            case MediaAPI.download:
                let state = try await library.downloadMedia(target)
                await downloads.kick()
                await slow.kick()
                return .encoded(withConverter(state))
            case MediaAPI.remove:
                let removed = try await library.removeMedia(target)
                await storage.invalidate()
                return .encoded(removed)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("下载或删除时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    /// 有导出时才现下的 YouTube 视频才说能不能转格式
    private func withConverter(_ state: MediaAPI.State) -> MediaAPI.State {
        var state = state
        if state.videos.exportOnly > 0 { state.converter = converter.program != nil }
        return state
    }

    private static func target(_ body: Data) throws(Rejection) -> MediaAPI.Target {
        let fields = try RequestBody.fields(body, known: ["ids", "file"])
        let message = "ids 要 1～\(MediaAPI.maxIds) 个收藏的编号"
        guard case .array(let list)? = fields["ids"], (1...MediaAPI.maxIds).contains(list.count) else { throw .badRequest(message) }
        var ids: [Int64] = []
        for one in list {
            guard let number = one.int, number > 0 else { throw .badRequest(message) }
            if !ids.contains(number) { ids.append(number) }
        }
        let file = try RequestBody.optionalText(fields, "file")
        guard file == nil || ids.count == 1 else { throw .badRequest("写 file 时只能写一条收藏") }
        return MediaAPI.Target(ids: ids, file: file)
    }
}
