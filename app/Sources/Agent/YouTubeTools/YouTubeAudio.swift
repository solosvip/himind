import AVFoundation
import Foundation

// 没有字幕的 YouTube 视频转文字时，临时下这条的声音（YouTube这条线第 08 张）：用 YouTube 工具里的 yt-dlp（YouTubeDownload：借登录、
// 看新版、说清原因都在那里）下声音那一档 m4a（140，没有就挑最好的 m4a），不下画面。
// 不靠 ffmpeg：YouTube 给的这种声音文件头上的时长是错的（实测 20 分钟的读成 40 分钟），用系统的 AVFoundation 原样重新装一遍盒子
// （不重新编码，一秒以内），时长就对了，再交给 AudioChunks 切段。下的都在转写的临时文件夹里，转完、没转成都删掉。
struct YouTubeAudio: Sendable {
    let tools: YouTubeTools
    /// 借哪个浏览器的登录（真的是 chrome；检查里也写 chrome，假 yt-dlp 只记下参数，不碰真的 Chrome）
    let browser: String

    /// 声音那一档（导出视频时也下它，YouTubeVideoFile）
    static let format = "140/bestaudio[ext=m4a]"

    /// 下到 scratch 里，回整理好时长的那份声音；onProgress 是先下 YouTube 工具时的进度
    func fetch(_ page: String, into scratch: URL, onProgress: @escaping @Sendable (Double) async -> Void) async throws -> URL {
        let raw = scratch.appending(path: "声音原样.m4a")
        try await YouTubeDownload(tools: tools, browser: browser)
            .fetch(page, [.init(format: Self.format, file: raw, weight: 1)], what: "视频的声音", toolsProgress: onProgress)
        let clean = scratch.appending(path: "声音.m4a")
        try await Self.rebox(raw, to: clean)
        try? FileManager.default.removeItem(at: raw)
        return clean
    }

    /// 原样重新装一遍盒子（AVAssetExportSession 的 Passthrough）：声音一点不动，盒子头上的时长按实际的写
    static func rebox(_ source: URL, to dest: URL) async throws {
        try? FileManager.default.removeItem(at: dest)
        let asset = AVURLAsset(url: source)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw Rejection(status: 502, message: "下好的 YouTube 声音打不开")
        }
        do {
            try await export.export(to: dest, as: .m4a)
        } catch {
            throw Rejection(status: 502, message: "下好的 YouTube 声音整理不了：\(error.localizedDescription)")
        }
    }
}
