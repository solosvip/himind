import Foundation
import Shared

// 导出整条收藏的那件活（媒体下载第 04 张，接口见 Shared 的 ExportAPI）：一次一批，一条一条导（ExportWriter），进度给窗口问。
// 几条一起导时，从网上要的排进「慢慢下」的队伍（HostTurns，和补下载共用：同一网站一次一个、隔 1～3 秒、每 1000 个歇一会儿）；一条时马上要。
// 取消：等正在导的那条收完尾再回——没写完的删掉，刚好写完的算导好的；导好的都留着。导的时候窗口关了也接着导；后台停了就停（下回不接着导，导好的留着）。
// 导出一个视频的一档（下载与导出第 04 张）也是一批，只有一条：进度、取消、导完说一句和整条的一样，导成的是一个 MP4。
// 导的里面有 YouTube 视频（YouTube这条线第 09 张）、YouTube 工具还没下好、用户没答应先下的，开始前回 412 问一句；
// 现下的时候下到几成记在 steps（下载那边一行行报，不经 actor 排队），问的时候带上。
actor Exporter {
    private let library: Library
    private let writer: ExportWriter
    private let turns: HostTurns
    private let youtube: YouTubeVideoFile?
    private let steps = Steps()
    private var current = ExportAPI.State(phase: .idle)
    private var job: Task<Void, Never>?
    /// 第几批：新开了一批，上一批还在收尾的话它写的不算数
    private var batch = 0

    init(library: Library, fetcher: MediaFetcher, turns: HostTurns, youtube: YouTubeVideoFile? = nil) {
        self.library = library
        writer = ExportWriter(fetcher: fetcher, youtube: youtube)
        self.turns = turns
        self.youtube = youtube
    }

    func state() -> ExportAPI.State {
        var shown = current
        if shown.phase == .running { shown.step = steps.value }
        return shown
    }

    func start(_ request: ExportAPI.Request) async throws -> ExportAPI.State {
        guard current.phase != .running else { throw Self.busy }
        guard !request.ids.isEmpty else { throw Rejection.badRequest("ids 要写要导出的收藏") }
        if request.format != .video, request.tools != true, let youtube, try await library.onlineVideos(request.ids) > 0, await !youtube.download.tools.ready {
            throw Rejection(status: YouTubeToolsAPI.needStatus, message: YouTubeToolsAPI.needForExport)
        }
        try await writer.bili?.allow(try await library.biliVideosLeft(.init(ids: request.ids, file: request.format == .video ? request.video?.file : nil)),
                                     agreed: request.tools == true)
        // 上面等的时候可能已经开始了别的一批
        guard current.phase != .running else { throw Self.busy }
        if request.format == .video {
            guard request.ids.count == 1, let video = request.video else { throw Rejection.badRequest("导出视频时 ids 只写一条，video 写哪个视频、哪一档、导成什么名字") }
            guard !video.name.isEmpty, !video.name.contains("/"), !video.name.hasPrefix(".") else { throw Rejection.badRequest("导出的名字不能是空的、不能有「/」、不能以「.」开头") }
        }
        // 认出真正指着哪（符号链接）：经一个链接也导不进资料库
        let folder = URL(filePath: request.folder, directoryHint: .isDirectory).resolvingSymlinksInPath()
        var isFolder: ObjCBool = false
        guard request.folder.hasPrefix("/"), FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
            throw Rejection.badRequest("导出文件夹不存在：\(request.folder)")
        }
        let root = library.root.resolvingSymlinksInPath().path
        guard folder.path != root, !folder.path.hasPrefix(root + "/") else { throw Rejection.badRequest("无法导出到资料库文件夹内，请选择其他文件夹") }
        guard FileManager.default.isWritableFile(atPath: folder.path) else { throw Rejection.badRequest(Self.noPermission) }
        batch += 1
        current = ExportAPI.State(phase: .running, format: request.format, folder: folder.path, total: request.ids.count)
        let mine = batch
        let turns = turns
        let gate: ExportWriter.Gate
        if request.ids.count == 1 {
            gate = ExportWriter.now
        } else {
            gate = { host, fetch in try await turns.run(host) { () async -> (value: Bool, counted: Bool) in (await fetch(), true) } }
        }
        if request.format == .video, let video = request.video {
            job = Task { await runVideo(request.ids[0], video, into: folder, batch: mine) }
        } else {
            job = Task { await run(request.ids, format: request.format, lines: request.lines, into: folder, gate: gate, batch: mine) }
        }
        return current
    }

    func cancel() async throws -> ExportAPI.State {
        guard current.phase == .running, let running = job else { throw Rejection(status: 409, message: "当前没有正在进行的导出") }
        current.phase = .cancelled
        running.cancel()
        // 等它收完尾再回（防：回的「导好的 N 条」和留在文件夹里的对不上）
        await running.value
        return current
    }

    func stop() {
        job?.cancel()
        job = nil
    }

    /// 检查用：等这一批收完尾（取消的那批删完半截的）
    func idle() async {
        await job?.value
    }

    private func run(_ ids: [Int64], format: ExportAPI.Format, lines: Int?, into folder: URL, gate: @escaping ExportWriter.Gate, batch mine: Int) async {
        for id in ids {
            guard !Task.isCancelled else { break }
            do {
                let plan = try await library.exportPlan(id)
                let quality = try await library.imageQuality()
                let written = try await writer.write(plan, as: format, into: folder, quality: quality, lines: lines, gate: gate) { [steps] in steps.value = $0 }
                steps.value = nil
                guard mine == batch else { return }
                current.saved.append(written.folder.path)
                current.missing += written.missing
            } catch {
                steps.value = nil
                guard mine == batch else { return }
                if Task.isCancelled { break }
                AgentLog.write("导出第 \(id) 条没成：\(error)")
                current.failures.append(Self.reason(error) ?? "第 \(id) 条出错：\(error.localizedDescription)")  // 网页在前面加「导出失败：」
            }
            current.done += 1
        }
        if mine == batch, current.phase == .running { current.phase = .done }
    }

    private func runVideo(_ id: Int64, _ video: ExportAPI.Video, into folder: URL, batch mine: Int) async {
        do {
            let source = try await library.videoExport(item: id, file: video.file, lines: video.lines)
            let file = try await writer.writeVideo(source, named: video.name, into: folder)
            guard mine == batch else { return }
            current.saved.append(file.path)
        } catch {
            guard mine == batch, !Task.isCancelled else { return }
            AgentLog.write("导出第 \(id) 条的视频 \(video.file)（\(video.lines)p）没成：\(error)")
            current.failures.append(Self.reason(error) ?? "导出视频时出错：\(error.localizedDescription)")
        }
        current.done = 1
        if mine == batch, current.phase == .running { current.phase = .done }
    }

    private static let busy = Rejection(status: 409, message: "已有导出正在进行，请等待其完成或取消后再试")

    /// 现下的那一样到几成：下载那边一行行报，从别的线程写进来
    private final class Steps: @unchecked Sendable {
        private let lock = NSLock()
        private var now: ExportAPI.Step?
        var value: ExportAPI.Step? {
            get { lock.withLock { now } }
            set { lock.withLock { now = newValue } }
        }
    }

    /// 导出到的文件夹写不进去（只读的盘、系统不让写的文件夹）：开始时就说；系统隐私权限拦下的写到一半才知道，也这么说
    static let noPermission = "没有权限写入此文件夹，请换一个导出位置"

    /// 没导成的原因写给人看：X 那边没有了说「原视频已不可访问」，写不进文件夹说没有权限；别的（不认识的错）回 nil，由叫的地方写
    private static func reason(_ error: Error) -> String? {
        switch error {
        case let rejection as Rejection: return rejection.message
        case let failure as MediaFetcher.Failure: return failure.kind == .gone ? Library.videoGone : failure.description
        case let cocoa as CocoaError where [.fileWriteNoPermission, .fileReadNoPermission].contains(cocoa.code):
            return noPermission
        case let posix as POSIXError where posix.code == .EACCES || posix.code == .EPERM:
            return noPermission
        default: return nil
        }
    }
}
