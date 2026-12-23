import Foundation

// 导出 YouTube 视频挑 1440p、2160p 时转格式（YouTube这条线第 10 张，2026-12-18 用户在问答台 b9c8 选了「要，列出 1440p、2160p」）：
// 1080p 以上 YouTube 只给 AV1、VP9（2026-12-18 拿公开的 4K 视频核对过），M1、M2 的 Mac 自带的解码器不认这两种，Mac 上双击放不了；
// 借这台 Mac 上已经装好的 ffmpeg（用户自己用 Homebrew 装的，himind 不另下）解开，用 Mac 的硬件压成 HEVC（hvc1，QuickTime 直接放），声音原样拷。
// 找不到 ffmpeg 就没有这两档（菜单不列，MediaAPI.State.converter）。
// 清晰度照 -q:v 65（2026-12-18 在这台 M1 Max 上量：20 秒 4K60 转 12 秒，和原来的相似度约 0.98，文件比 AV1 原片大两成）。
// 进度照 ffmpeg 每回报的「转到第几微秒」（-progress）对总时长算；起步一分钟、之后一分钟没新进度算卡住，停掉说超时。
struct VideoConverter: Sendable {
    /// 按顺序找 ffmpeg 的地方（检查换成假的）
    let candidates: [URL]

    /// 真的：Apple 芯片的 Homebrew、Intel 的 Homebrew、MacPorts
    static let live = VideoConverter(candidates: ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/opt/local/bin/ffmpeg"].map { URL(filePath: $0) })

    static let patience = ProgramRun.Patience(first: .seconds(60), quiet: .seconds(60))
    /// 清晰度：videotoolbox 的固定画质（1～100，越大越清楚、文件越大）
    static let quality = "65"

    /// 这台 Mac 上找得到的 ffmpeg；找不到是 nil
    var program: URL? { candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) } }

    /// video（AV1、VP9）和 sound（AAC）合成 target：画面转 HEVC、声音原样，照 length 截；progress 是 0～1
    func convert(video: URL, sound: URL, length: Double, to target: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let program else { throw Rejection(status: 501, message: "这台 Mac 上没有转视频格式的 ffmpeg，导不了 1080p 以上的 YouTube 视频") }
        let arguments = ["-nostdin", "-hide_banner", "-loglevel", "error", "-y", "-i", video.path, "-i", sound.path,
                         "-map", "0:v:0", "-map", "1:a:0", "-c:v", "hevc_videotoolbox", "-q:v", Self.quality, "-tag:v", "hvc1",
                         "-c:a", "copy", "-t", String(format: "%.3f", length), "-movflags", "+faststart",
                         "-progress", "pipe:1", "-nostats", target.path]
        let said = await ProgramRun.run(program, arguments, environment: ["PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8"],
                                        in: target.deletingLastPathComponent(), patience: Self.patience) { line in
            guard let share = Self.share(line, length: length) else { return .nothing }
            progress(share)
            return .progress
        }
        try Task.checkCancellation()
        if said.stopped != nil { throw Rejection(status: 504, message: "转视频格式超时") }
        guard said.status == 0, FileManager.default.fileExists(atPath: target.path) else {
            let last = said.err.split(whereSeparator: \.isNewline).last.map(String.init) ?? "退出码 \(said.status ?? -1)"
            throw Rejection(status: 502, message: "转视频格式没成：\(last)")
        }
        progress(1)
    }

    /// ffmpeg -progress 的一行「out_time_us=12345678」：转到第几微秒，对总时长算到几成；别的行不算
    static func share(_ line: String, length: Double) -> Double? {
        guard length > 0, line.hasPrefix("out_time_us="), let micro = Double(line.dropFirst("out_time_us=".count)), micro >= 0 else { return nil }
        return min(1, micro / 1_000_000 / length)
    }
}
