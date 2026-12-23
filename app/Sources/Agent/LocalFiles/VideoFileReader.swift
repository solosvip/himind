import AVFoundation
import Foundation

/// 视频读出时长、画面宽高、苹果系统放不放得了。mkv、avi 这些系统打不开容器的不算错：照收，写明放不了
struct VideoFileReader: LocalFileReader {
    static let cannotPlay = "系统不支持播放此格式，可用默认程序打开。"

    var extensions: Set<String> { ["mp4", "mov", "m4v", "webm", "mkv", "avi"] }

    func read(_ file: URL) async throws -> LocalFileReading {
        // 连读都读不了（没权限、文件没了）才是真打不开
        try FileHandle(forReadingFrom: file).close()
        var reading = LocalFileReading()
        let asset = AVURLAsset(url: file)
        guard let (duration, playable) = try? await asset.load(.duration, .isPlayable),
              let track = try? await asset.loadTracks(withMediaType: .video).first,
              let (size, transform) = try? await track.load(.naturalSize, .preferredTransform) else {
            reading.plays = false
            reading.trouble = Self.cannotPlay
            return reading
        }
        // 手机竖着拍的：画面是横着存的，转正以后的宽高才是看到的样子
        let shown = size.applying(transform)
        reading.width = Int(abs(shown.width).rounded())
        reading.height = Int(abs(shown.height).rounded())
        if duration.seconds.isFinite, duration.seconds > 0 { reading.seconds = duration.seconds }
        reading.plays = playable
        if !playable { reading.trouble = Self.cannotPlay }
        return reading
    }
}
