import AVFoundation
import Foundation
import Shared

// 导出 YouTube 视频时现下一份（YouTube这条线第 09 张，2026-12-18 用户在问答台 861e 选的「导出时才下」）：不进资料库，资料库一个字节不改。
// 要几 p（第 10 张，「导出 ▸ 视频 ▸」下一级挑的，不写照 1080）：1080p 及以下画面挑 H.264 那档（Mac 上直接能放、mp4 原样装得下；VP9、AV1 跳过），
// 声音挑 AAC 那档（140），用 YouTube 工具各下一份（YouTubeDownload，画面占进度九成、声音一成），再原样合成一个 mp4（DashVideo.mux：不重新压、几秒就好）。
// 1440p、2160p YouTube 只给 AV1、VP9：先挑 AV1（同样清楚文件更小），没有再挑 VP9，都挑没有 HDR 的；下好由 VideoConverter 借 ffmpeg 转成 HEVC
// （任务条分两步说：先说下到几成，再说转到几成）。
// 「几 p」照短的那条边算（YouTube 竖着的 Shorts 1080×1920 也叫 1080p）：横的比高、竖的比宽；没有这么清楚的挑不超过它里最清楚的那档。
// YouTube 给的这两份文件头上的时长是错的（2026-12-18 实测 19 秒的写成 38 秒，照它合出来后半段没画面）：声音那份先原样重装一遍盒子
// （YouTubeAudio.rebox）拿到真的时长，画面照它截。只有画面声音合在一起那档的（老视频）也照这样：画面取它的，声音另下。
// 下的都在 target 旁边一个藏起来的文件夹里，合好了才挪到 target；没成、取消了都删掉。
struct YouTubeVideoFile: Sendable {
    let download: YouTubeDownload
    /// 1080p 以上转格式（检查换成假的 ffmpeg）
    var converter = VideoConverter.live

    /// 不写几 p 时照这个（第 09 张起一直是它）
    static let standard = 1080
    /// 画面那一档：H.264、最高 1080p（导出时不挑几 p 的那一档）
    static let picture = picture(lines: standard, portrait: false)

    /// 画面那一档：1080p 及以下 H.264，先挑直接下的（https），再挑别的，都没有挑画面声音合在一起的 H.264；
    /// 1080p 以上先 AV1 后 VP9、先没有 HDR 的，都先挑直接下的
    static func picture(lines: Int, portrait: Bool) -> String {
        let size = portrait ? "[width<=\(lines)]" : "[height<=\(lines)]"
        guard lines > standard else {
            return "bv[vcodec^=avc1]\(size)[ext=mp4][protocol=https]/bv[vcodec^=avc1]\(size)[ext=mp4]/b[vcodec^=avc1]\(size)[ext=mp4]/b[vcodec^=avc1][ext=mp4]"
        }
        let sdr = "[dynamic_range=SDR]"
        return ["bv[vcodec^=av01]\(size)\(sdr)[protocol=https]", "bv[vcodec^=vp9]\(size)\(sdr)[protocol=https]", "bv[vcodec^=vp09]\(size)\(sdr)",
                "bv[vcodec^=av01]\(size)", "bv\(size)"].joined(separator: "/")
    }

    /// 下好合成到 target；lines 是要几 p（nil 照 1080），portrait 是竖着的视频（几 p 照宽算）；step 是先下工具、下视频、转格式各到几成
    func fetch(_ page: String, lines: Int? = nil, portrait: Bool = false, to target: URL,
               step: @escaping @Sendable (ExportAPI.Step) -> Void) async throws {
        let lines = lines ?? Self.standard
        let sharp = lines > Self.standard
        if sharp, converter.program == nil { throw Rejection(status: 501, message: "这台 Mac 上没有转视频格式的 ffmpeg，导不了 1080p 以上的 YouTube 视频") }
        let work = target.deletingLastPathComponent().appending(path: ".himind-YouTube-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let picture = work.appending(path: "画面.mp4"), raw = work.appending(path: "声音原样.m4a"), sound = work.appending(path: "声音.m4a")
        let parts: [YouTubeDownload.Part] = [.init(format: Self.picture(lines: lines, portrait: portrait), file: picture, weight: 0.9),
                                             .init(format: YouTubeAudio.format, file: raw, weight: 0.1)]
        try await download.fetch(page, parts, what: "视频", toolsProgress: { step(.init(what: .tools, progress: $0)) },
                                 progress: { step(.init(what: .video, progress: $0)) })
        try await YouTubeAudio.rebox(raw, to: sound)
        let length = try await AVURLAsset(url: sound).load(.duration)
        let merged = work.appending(path: "合成.mp4")
        if sharp {
            step(.init(what: .convert, progress: 0))
            try await converter.convert(video: picture, sound: sound, length: length.seconds, to: merged) { step(.init(what: .convert, progress: $0)) }
        } else {
            do {
                try await DashVideo.mux(video: picture, audio: sound, to: merged, length: length)
            } catch {
                throw Rejection(status: 502, message: "下好的 YouTube 视频合成不了：\(error)")
            }
        }
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: merged, to: target)
    }
}
