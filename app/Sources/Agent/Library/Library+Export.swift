import Foundation
import Shared

// 导出整条收藏（媒体下载第 04 张）要的：这条照原始数据现写的 内容.md（图片视频都写本地路径），和它用到的每个文件本地有没有、原网站在哪。
// 只读不写：导出由 Export/Exporter 照它拷、下，资料库里这条一个字节不改。
extension Library {
    struct ExportPlan: Sendable {
        struct File: Sendable {
            /// 图片/、视频/ 里的文件名（1.webp、2.mp4）
            let name: String
            let kind: Contents.File.Kind
            /// 资料库里存好的那份；没存好、文件不在了是 nil
            let local: URL?
            /// 原网站的地址：视频另挑过一档的是那一档
            let remote: String
            /// 下的时候原网站已经说没有了（404、410）：不再去要，直接算拿不到
            let gone: Bool
            /// 不下进资料库的 YouTube 视频（YouTube这条线第 09 张）：remote 是视频页，用 YouTube 工具现下（YouTubeVideoFile）
            var online = false
            /// 现下的那个视频是竖着的：挑几 p 照宽算（第 10 张）
            var portrait = false
        }

        /// 哪一条收藏（公众号的视频没存好时要照它去文章页现取，第 23 张）
        let item: Int64
        /// 资料库里这条的文件夹名（最后一截），导出的文件夹照它起名
        let name: String
        /// 照原始数据现写的 内容.md：图片视频都写本地路径（图片/1.webp、视频/2.mp4）
        let text: String
        let files: [File]
        /// 电脑上的文件收进来的那一份原件（内容.md 链着它，导出时和它放在一起）；别的来源是 nil
        var original: URL?
    }

    /// 没有这条（彻底删了）、只存了链接还没内容、原始数据不在了：说清楚为什么导不了
    func exportPlan(_ id: Int64) throws -> ExportPlan {
        guard let item = try database.detailItem(id) else { throw Rejection(status: 404, message: "第 \(id) 条收藏不存在") }
        guard !item.needsCompletion else { throw Rejection(status: 409, message: "第 \(id) 条仅保存了链接，尚未获取内容") }
        guard let source = self.source(item.source) else { throw Rejection(status: 400, message: "不支持的来源 \(item.source)") }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { throw Rejection(status: 409, message: "第 \(id) 条的原始数据已不在文件夹中") }
        let contents = try source.adapter.contents(raw, saved: item.savedAt, timeZone: timeZone, annotations: Annotations.read(in: folder))
        let records = Dictionary(try database.downloads.files(of: id).map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        // 列表那张原版截图不是这一条的内容，不导
        var files = contents.files.filter { !CoverShot.isShot($0.url) }.map { file -> ExportPlan.File in
            let record = records[file.name]
            let stored = Self.mediaFile(file.name, kind: file.kind, in: folder)
            var local = record?.state == .done && FileManager.default.fileExists(atPath: stored.path) ? stored : nil
            if local == nil { local = ProjectCover.file(file.url, in: folder) }  // 另外换上的封面还没排到：原图就在文件夹里
            return ExportPlan.File(name: file.name, kind: file.kind, local: local, remote: record?.download ?? file.url, gone: record?.state == .gone)
        }
        var text = contents.text
        // YouTube 的视频导出时才现下：内容.md 里嵌视频页的那一行改指本地的 视频/1.mp4（没下成的 linking 换回视频页）
        if let video = source.adapter.onlineVideo(in: raw) {
            let name = Self.onlineVideoName
            text = text.replacingOccurrences(of: video.embed(video.page), with: video.embed(Contents.File.Kind.video.folder + "/" + name))
            files.append(ExportPlan.File(name: name, kind: .video, local: nil, remote: video.page, gone: false, online: true, portrait: video.portrait))
        }
        return ExportPlan(item: id, name: folder.lastPathComponent, text: text, files: files, original: try localOriginal(id))
    }

    /// 导出时现下的 YouTube 视频叫什么（视频/ 里）
    static let onlineVideoName = "1.mp4"
}
