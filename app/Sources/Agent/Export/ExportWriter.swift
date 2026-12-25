import Foundation
import Shared

// 导出一条收藏（媒体下载第 04 张）：照资料库给的 ExportPlan，在选的文件夹里建这条的文件夹——本地存好的拷过去，没有的从原网站下
// （图片照资料库的画质转成 WebP，动图、视频原样），拿不到的数一下、MD 和 HTML 里写原地址。资料库里一个字节不碰。
// 先写进旁边一个藏起来的文件夹，全写完才改成正式的名字：取消、出错时删掉它，选的文件夹里不留半截。
// 导出一个视频的一档（下载与导出第 04 张）也在这里：存好的正是这一档的原样拷，不是的从 X 取；同样先写成藏起来的文件，写完才改名。
// YouTube 的视频（YouTube这条线第 09 张）用 YouTube 工具现下（YouTubeVideoFile），不经「慢慢下」的队伍（一条最多一个、一条条导）；
// 没下成的：只导图片视频的（菜单「导出 ▸ 视频」）这条算没导成、说清原因，MD、HTML 的照别的文件算拿不到、留视频页的地址。
struct ExportWriter: Sendable {
    private let fetcher: MediaFetcher
    private let youtube: YouTubeVideoFile?
    var bili: BiliVideoFile? { fetcher.bili }

    init(fetcher: MediaFetcher, youtube: YouTubeVideoFile? = nil) {
        self.fetcher = fetcher
        self.youtube = youtube
    }

    struct Written: Sendable {
        /// 这条导成的文件夹；电脑上拖进来的导原件时是那个文件
        let folder: URL
        /// 拿不到的图片视频几个
        let missing: Int
    }

    /// 从网上要一个文件前先过它：给的是网站和要的那一下（回拿没拿到）。一条时直接要（now）；几条一起导时由 Exporter 交给慢慢下的队伍排（HostTurns）
    typealias Gate = @Sendable (_ host: String, _ fetch: @Sendable () async -> Bool) async throws -> Bool
    static let now: Gate = { _, fetch in await fetch() }

    /// 取消时扔 CancellationError（这条的半截删掉）；step 是现下 YouTube 视频（和先下的工具）到几成
    /// lines：现下的 YouTube 视频要几 p（nil 照 1080，YouTube这条线第 10 张）
    func write(_ plan: Library.ExportPlan, as format: ExportAPI.Format, into parent: URL, quality: Int, lines: Int? = nil, gate: @escaping Gate,
               step: @escaping @Sendable (ExportAPI.Step) -> Void = { _ in }) async throws -> Written {
        let fm = FileManager.default
        // 电脑上拖进来的导「视频」「图片」「文件」：就那一份原件，给文件本身、不套文件夹
        if format == .media, plan.files.isEmpty, let original = plan.original { return try Self.copy(original, into: parent) }
        // 藏起来的那个用固定的短名字：不管这条的名字多长都建得出来
        let draft = parent.appending(path: ".himind-导出-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fm.createDirectory(at: draft, withIntermediateDirectories: false)
        do {
            // 原件丢了的拿不到：和原网站没有了的一样，算一个
            var lost = 0
            if let original = plan.original, (try? fm.copyItem(at: original, to: draft.appending(path: original.lastPathComponent))) == nil { lost = 1 }
            var remote: [String: String] = [:]
            var fetching: [String: [(file: Library.ExportPlan.File, target: URL)]] = [:]
            var online: [(file: Library.ExportPlan.File, target: URL)] = []
            for file in plan.files {
                try Task.checkCancellation()
                let target = format == .media ? draft.appending(path: file.name)
                    : draft.appending(path: file.kind.folder, directoryHint: .isDirectory).appending(path: file.name)
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let local = file.local, (try? fm.copyItem(at: local, to: target)) != nil { continue }
                if file.online { online.append((file, target)) }
                else if file.gone { remote[file.name] = file.remote }
                else { fetching[HostTurns.site(of: file.remote), default: []].append((file, target)) }
            }
            // 不同网站同时要，同一网站一个一个来
            var missed = try await withThrowingTaskGroup(of: [Library.ExportPlan.File].self) { group in
                for (host, files) in fetching {
                    group.addTask {
                        var missed: [Library.ExportPlan.File] = []
                        for (file, target) in files {
                            try Task.checkCancellation()
                            if try await !gate(host, { await fetch(file, of: plan.item, to: target, quality: quality) }) { missed.append(file) }
                        }
                        return missed
                    }
                }
                return try await group.reduce(into: []) { $0 += $1 }
            }
            for (file, target) in online {
                do {
                    try await fetchOnline(file, lines: lines, to: target, step: step)
                } catch where !(error is CancellationError) && format != .media {
                    AgentLog.write("导出时没下成 YouTube 视频 \(file.remote)：\(error)")
                    missed.append(file)
                }
            }
            try Task.checkCancellation()
            for file in missed { remote[file.name] = file.remote }
            let text = Library.linking(plan.text, remote: remote)
            switch format {
            case .media, .video: break  // 视频的一档不走这里（writeVideo）
            case .markdown: try Data(text.utf8).write(to: draft.appending(path: plan.name + ".md"))
            case .html: try Data(ExportPage.html(title: plan.name, markdown: text).utf8).write(to: draft.appending(path: plan.name + ".html"))
            }
            // 取消了就不改成正式的名字（防：取消时刚好下完，留下一个不算在「导好的」里的文件夹）
            try Task.checkCancellation()
            return Written(folder: try Self.settle(draft, as: plan.name, in: parent), missing: remote.count + lost)
        } catch {
            try? fm.removeItem(at: draft)
            throw error
        }
    }

    /// 原件照原名拷进 parent，重名的加「 2」「 3」
    private static func copy(_ original: URL, into parent: URL) throws -> Written {
        guard FileManager.default.fileExists(atPath: original.path) else { throw Rejection(status: 410, message: "本机文件已丢失") }
        let ending = original.pathExtension.isEmpty ? "" : "." + original.pathExtension
        let draft = parent.appending(path: ".himind-导出-\(UUID().uuidString)\(ending)", directoryHint: .notDirectory)
        do {
            try FileManager.default.copyItem(at: original, to: draft)
            try Task.checkCancellation()
            return Written(folder: try settle(draft, as: original.deletingPathExtension().lastPathComponent, ending: ending, in: parent), missing: 0)
        } catch {
            try? FileManager.default.removeItem(at: draft)
            throw error
        }
    }

    /// 一个视频的一档导成 parent 里的「name.mp4」，回导成的那个文件。取消时扔 CancellationError；X 那边没有了、连不上扔 MediaFetcher.Failure
    func writeVideo(_ source: Library.VideoExport, named name: String, into parent: URL) async throws -> URL {
        let draft = parent.appending(path: ".himind-导出-\(UUID().uuidString).mp4")
        do {
            if let local = source.local { try FileManager.default.copyItem(at: local, to: draft) }
            else { try await fetcher.fetch(source.remote, kind: .video, quality: 0, to: draft, item: source.item) }
            try Task.checkCancellation()
            return try Self.settle(draft, as: name, ending: ".mp4", in: parent)
        } catch {
            try? FileManager.default.removeItem(at: draft)
            throw error
        }
    }

    /// 改成正式的名字（ending 是文件的后缀，文件夹没有）：重名的加「 2」「 3」……，不覆盖原来就有的
    static func settle(_ draft: URL, as name: String, ending: String = "", in parent: URL) throws -> URL {
        for number in 1...10_000 {
            let base = number == 1 ? name : "\(name) \(number)"
            let target = parent.appending(path: base + ending, directoryHint: ending.isEmpty ? .isDirectory : .notDirectory)
            guard !FileManager.default.fileExists(atPath: target.path) else { continue }
            do {
                try FileManager.default.moveItem(at: draft, to: target)
                return target
            } catch where FileManager.default.fileExists(atPath: target.path) {
                continue  // 刚好有别的同名的写进来了：换下一个名字
            }
        }
        throw Rejection(status: 409, message: "「\(name)」同名的\(ending.isEmpty ? "文件夹" : "文件")过多，请导出到其他文件夹")
    }

    /// YouTube 的视频用 YouTube 工具现下到 target；没下成扔为什么（要登录、视频没了……），取消扔 CancellationError
    private func fetchOnline(_ file: Library.ExportPlan.File, lines: Int?, to target: URL, step: @escaping @Sendable (ExportAPI.Step) -> Void) async throws {
        guard let youtube else { throw Rejection(status: 501, message: "这一版 himind 导不了 YouTube 视频") }
        try await youtube.fetch(file.remote, lines: lines, portrait: file.portrait, to: target, step: step)
    }

    /// 从原网站下到 target：要不到（不在了、网连不上、那边出错）回 false，记成拿不到
    private func fetch(_ file: Library.ExportPlan.File, of item: Int64, to target: URL, quality: Int) async -> Bool {
        do {
            try await fetcher.fetch(file.remote, kind: file.kind, quality: quality, to: target, item: item)
            return true
        } catch {
            if !Task.isCancelled { AgentLog.write("导出时没拿到 \(file.remote)：\(error)") }
            return false
        }
    }
}
