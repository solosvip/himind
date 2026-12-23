import Foundation

// 电脑上收进来的视频，苹果系统放不了的格式（mkv、avi 的一部分）也读不出声音：这台 Mac 上装了 ffmpeg 就借它只把声音取出来再切段。
// 没装、ffmpeg 也取不出（文件本来就没声音）照系统读不出时的原因说。
// 拖进来的「视频」可能是改了后缀的播放列表：只许 ffmpeg 读本机文件（-protocol_whitelist 要写在 -i 前面），不照里面写的网址联网。
extension VideoConverter {
    /// video 的声音切成几段写进 folder
    func chunks(_ video: URL, every chunk: Double, into folder: URL) async throws -> [AudioChunks.Chunk] {
        do {
            return try await AudioChunks.split(video, every: chunk, into: folder)
        } catch let failure as AudioChunks.Failure {
            guard let program else { throw failure }
            let sound = folder.appending(path: "声音.m4a")
            let said = await ProgramRun.run(program, ["-nostdin", "-hide_banner", "-loglevel", "error", "-y", "-protocol_whitelist", "file",
                                                      "-i", video.path, "-vn", "-ac", "1", "-c:a", "aac", "-b:a", "64k", sound.path],
                                            environment: ["PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8"], in: folder,
                                            patience: Self.soundPatience) { _ in .nothing }
            try Task.checkCancellation()
            guard said.stopped == nil, said.status == 0, FileManager.default.fileExists(atPath: sound.path) else { throw failure }
            return try await AudioChunks.split(sound, every: chunk, into: folder)
        }
    }

    /// 只取声音很快（一小时的视频几十秒）；ffmpeg 出错时才说话，所以等的是整件事
    static let soundPatience = ProgramRun.Patience(first: .seconds(600), quiet: .seconds(600))
}
