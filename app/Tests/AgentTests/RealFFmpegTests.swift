import Foundation
import Testing
@testable import Agent

// 拿真的 ffmpeg 试（电脑上的视频取声音那一步）：别处的检查用的都是假的 ffmpeg，只看交给它的参数对不对。
// GitHub 的机器上没有 ffmpeg，装一回要半分钟，按需跑：手动开「按需检查」选「真ffmpeg」。取声音、量长短靠 Mac 自己的功能，所以只在 Mac 上。
// 条件只认环境变量，不看「这台装没装」：那样写，没装的机器全都悄悄跳过，没有一台真的跑（2026-12-23 查出来的）。
@Suite(.enabled(if: ProcessInfo.processInfo.environment["HIMIND_REAL_FFMPEG"] == "1", "按需跑，见文件开头"))
struct RealFFmpegTests {
    #if os(macOS)
    @Test("真的 ffmpeg：改名成 .avi、写着网址的播放列表取不出声音，一个请求也不发；正常的 mkv 照样取得出")
    func ffmpegLocalOnly() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let folder = TestTemp.root.appending(path: "himind-ffmpeg-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let list = folder.appending(path: "假视频.avi")
        let lines = ["#EXTM3U", "#EXT-X-TARGETDURATION:10", "#EXT-X-MEDIA-SEQUENCE:0", "#EXTINF:10.0,", server.url("/seg.ts"), "#EXT-X-ENDLIST"]
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: list)
        // 输出文件夹先建好：不建的话 ffmpeg 根本起不来，下面两条就什么也没验到
        let first = folder.appending(path: "一")
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        await #expect(throws: AudioChunks.Failure.self) { try await VideoConverter.live.chunks(list, every: 600, into: first) }
        #expect(server.requests("/seg.ts") == 0, "防：拖进来一个假视频，这台电脑就照它写的网址联网")

        // 文件名带冒号也当本机文件读
        let video = folder.appending(path: "会议:第一场.mkv")
        let program = try #require(VideoConverter.live.program)
        let made = await ProgramRun.run(program, ["-nostdin", "-loglevel", "error", "-f", "lavfi", "-i", "sine=duration=2", "-f", "lavfi",
                                                  "-i", "color=black:s=64x64:d=2", "-shortest", video.path],
                                        environment: ["PATH": "/usr/bin:/bin"], in: folder, patience: VideoConverter.soundPatience) { _ in .nothing }
        #expect(made.status == 0)
        let out = folder.appending(path: "二")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let chunks = try await VideoConverter.live.chunks(video, every: 600, into: out)
        #expect(chunks.count == 1 && (chunks.first?.duration ?? 0) > 1)
    }
    #endif
}
