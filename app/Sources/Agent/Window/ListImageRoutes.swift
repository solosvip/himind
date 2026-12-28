import Foundation
import Shared

/// 窗口的三种图片（列表的缩略图、头像，详情里的原尺寸图片），只接受外框的原生请求；正文和资料库绝对路径都不在这里。
/// 公众号原版里的视频（wxvideo）：存好在资料库里的按段给本机那份（第 23 张，断网也能放），没存的交给 WechatVideos 去微信现取（第 20 张）。
/// 提示词的图、视频和墙上的小图（prompt）在 PromptPictures，视频的一格格画面（frame）在 PromptFrames。
struct ListImageRoutes: Sendable {
    let library: Library
    let wechatVideos: WechatVideos

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        guard request.method == "GET" else { return .rejected("这个接口只收 GET", status: 405) }
        guard request.path.hasPrefix(ListImage.prefix + "/"), request.query.keys.allSatisfy({ $0 == "v" }),
              let address = ListImage(path: String(request.path.dropFirst(ListImage.prefix.count)), version: request.query["v"]) else {
            return .rejected("没有这张列表图片", status: 404)
        }
        if case .wechatVideo(let item, let video) = address.target {
            let range = request.head.headers["range"]
            guard let stored = try? await library.storedWechatVideo(item: item, video: video), let file = try? FileHandle(forReadingFrom: stored) else {
                return await wechatVideos.stream(item: item, video: video, range: range)
            }
            defer { try? file.close() }
            do { return try Self.slice(file, range: range ?? "bytes=0-", address: address) } catch {
                AgentLog.write("存好的公众号视频没读成：\(error)")
                return .rejected("没读成这段视频", status: 500)
            }
        }
        let range = request.head.headers["range"]
        if case .local(let item) = address.target { return await original(range, address) { try await library.openLocalFile(item) } }
        if case .prompt(let id, let n, let small) = address.target {
            return await original(range, address) { try await PromptPictures.open(id, n, small: small, version: address.version, library: library) }
        }
        if case .frame(let id, let n, let span) = address.target {
            return await original(range, address) { try await PromptFrames.open(id, n, span, version: address.version, library: library) }
        }
        do {
            var opened = try await library.openListImage(address)
            // 电脑上的图片的小图：缓存里没有就现做一张再开
            if opened == nil, case .thumb(let item, let name) = address.target, await LocalThumbnails.make(item: item, name: name, library: library) {
                opened = try await library.openListImage(address)
            }
            guard let file = opened else { return .rejected("没有这张列表图片", status: 404) }
            defer { try? file.close() }
            if let range, address.contentType.hasPrefix("video/") { return try Self.slice(file, range: range, address: address) }
            let data = try file.readToEnd() ?? Data()
            return Response(status: 200, headers: [("Content-Type", address.contentType), ("Cache-Control", address.cacheControl)], body: data)
        } catch {
            AgentLog.write("列表图片没读成：\(error)")
            return .rejected("没有这张列表图片", status: 404)
        }
    }

    /// 电脑上的文件那一条的原文件、提示词的图和视频：类型照后缀认，视频按段回
    private func original(_ range: String?, _ address: ListImage, _ open: () async throws -> (file: FileHandle, type: String)?) async -> Response {
        do {
            guard let found = try await open() else { return .rejected("没有这个文件", status: 404) }
            defer { try? found.file.close() }
            if let range, found.type.hasPrefix("video/") { return try Self.slice(found.file, range: range, address: address, type: found.type) }
            let data = try found.file.readToEnd() ?? Data()
            return Response(status: 200, headers: [("Content-Type", found.type), ("Cache-Control", address.cacheControl)], body: data)
        } catch {
            AgentLog.write("本机文件没读成：\(error)")
            return .rejected("没读成这个文件", status: 500)
        }
    }

    /// 一次最多回多少：视频几十上百 MB，窗口里的播放器要「从这里到结尾」时只给这么多，它会接着要（媒体下载第 03 张）
    static let largestSlice = 8 << 20

    /// 视频、动图按段要：只读要的那一段回 206（读不懂的 Range 回整份）；开头在文件外面回 416
    private static func slice(_ file: FileHandle, range: String, address: ListImage, type: String? = nil) throws -> Response {
        let total = Int(try file.seekToEnd())
        var headers = [("Content-Type", type ?? address.contentType), ("Cache-Control", address.cacheControl), ("Accept-Ranges", "bytes")]
        switch ByteRangeHeader.answer(range, total: total, largest: largestSlice) {
        case .whole:
            try file.seek(toOffset: 0)
            return Response(status: 200, headers: headers, body: try file.readToEnd() ?? Data())
        case .outside:
            return Response(status: 416, headers: headers + [("Content-Range", "bytes */\(total)")])
        case .part(let start, let end):
            try file.seek(toOffset: UInt64(start))
            let body = try file.read(upToCount: end - start + 1) ?? Data()
            headers.append(("Content-Range", "bytes \(start)-\(start + body.count - 1)/\(total)"))
            return Response(status: 206, headers: headers, body: body)
        }
    }
}
