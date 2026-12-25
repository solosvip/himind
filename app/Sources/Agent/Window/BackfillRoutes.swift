import Foundation
import Shared

// 补下载、删掉已下载的接口（Shared 的 BackfillAPI，媒体下载第 02 张）：网页经外框转过来，外框是本机程序、不带 Origin。
// 带 Origin 的一律不收。要补多少、开始补、量已下好的、删掉已下好的，正文都是 {"images": [来源编号], "videos": [来源编号]}（哪些来源的图片、哪些来源的视频，勾选名单里能下那一样的）；
// 开始补还能带 "tools": true（要用的下载工具还没下过时先回 412，和 MediaRoutes 一样）；删掉已下好的还能带 "singles": true（单独下载的一起删）；暂停、接着的正文 {"paused": true|false}。
struct BackfillRoutes: Sendable {
    let library: Library
    let slow: SlowDownloads
    let downloads: Downloads
    /// 删掉已下好的以后「已用空间」要重数
    let storage: StorageMeter

    func handle(_ request: Request) async -> Response {
        guard request.origin == nil else { return .rejected("这个接口只给 himind 窗口用", status: 403) }
        do {
            switch (request.method, request.path) {
            case ("GET", BackfillAPI.state): return .encoded(try await state())
            case ("POST", BackfillAPI.plan): return .encoded(try await library.backfillPlan(try Self.choice(request.body)))
            case ("POST", BackfillAPI.start):
                let choice = try Self.choice(request.body)
                try await MediaRoutes.allow(try await library.biliVideosLeft(choice), agreed: try MediaRoutes.agreed(request.body), downloads, library)
                try await library.startBackfill(choice)
                await slow.kick()
                return .encoded(try await state())
            case ("POST", BackfillAPI.pause):
                guard case .bool(let paused)? = try RequestBody.fieldsOrEmpty(request.body)["paused"] else { throw Rejection.badRequest("paused 要写成 true 或者 false") }
                try await library.pauseBackfill(paused)
                // 暂停的只是补下载：停下来以后，单独下载的接着下
                if paused { await slow.stop() }
                await slow.kick()
                return .encoded(try await state())
            case ("POST", BackfillAPI.local):
                // 把文件一个个量一遍，大的资料库要一会儿：不在资料库的 actor 里量，免得这段时间里收件都排着队等
                let choice = try Self.choice(request.body)
                let files = try await library.downloadedFiles(choice, singles: false)
                let singles = try await library.singleDownloads(choice), singleFiles = singles == 0 ? [] : try await library.downloadedFiles(choice, singles: true)
                return .encoded(await Task.detached(priority: .utility) {
                    var local = Library.measure(files)
                    if singles > 0 { local.singles = .init(bytes: Library.measure(singleFiles).bytes, files: singles) }
                    return local
                }.value)
            case ("POST", BackfillAPI.remove):
                let singles: Bool = switch try RequestBody.fieldsOrEmpty(request.body)["singles"] {
                case nil: false
                case .bool(let singles)?: singles
                default: throw Rejection.badRequest("singles 要写成 true 或者 false，或者不写")
                }
                let freed = try await library.removeDownloaded(try Self.choice(request.body), singles: singles)
                await storage.invalidate()
                return .encoded(freed)
            case (_, let path) where BackfillAPI.paths.contains(path):
                return .rejected("\(path) 不收 \(request.method)", status: 405)
            default: return .rejected("没有这个接口：\(request.path)", status: 404)
            }
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            AgentLog.write("\(request.method) \(request.path) 出错：\(error)")
            return .rejected("补下载时出错，详细信息已记录在后台日志中", status: 500)
        }
    }

    private func state() async throws -> BackfillAPI.State {
        try await library.backfillState(restingUntil: await slow.restingUntil())
    }

    /// 正文里挑的那几样：来源要是勾选名单里认得、能下那一样的
    private static func choice(_ body: Data) throws(Rejection) -> SettingsAPI.MediaChoice {
        let fields = try RequestBody.fieldsOrEmpty(body)
        guard let images = MediaIDs.read(fields["images"]), let videos = MediaIDs.read(fields["videos"]) else {
            throw .badRequest("images、videos 要写成来源编号（文字）的数组")
        }
        let choice = SettingsAPI.MediaChoice(images: images, videos: videos)
        if let id = Library.notDownloadable(choice) { throw .badRequest("暂不支持下载的来源：\(id)") }
        return choice
    }
}

/// 正文里的一串来源编号（补下载、设置「下载媒体」都用）：不是文字的数组是 nil
enum MediaIDs {
    static func read(_ value: JSONValue?) -> [String]? {
        guard case .array(let values)? = value else { return nil }
        let ids = values.compactMap(\.string)
        return ids.count == values.count ? ids : nil
    }
}
