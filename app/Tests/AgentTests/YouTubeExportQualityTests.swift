import Foundation
import Shared
import Testing
@testable import Agent

// 导出 YouTube 视频时挑几 p（YouTube这条线第 10 张）：1080p 及以下照挑的那档下 H.264 合成；1440p、2160p 先 AV1 后 VP9，下好借 ffmpeg 转 HEVC。
// 用假 yt-dlp、假 ffmpeg（FakeYouTubeTools），不连真的 YouTube、不跑真的 ffmpeg。
// 防：挑了 720p 还下 1080p；竖着的 Shorts 照高算成只剩 720p；1080p 以上下了 Mac 放不了的原样交出去；这台 Mac 没 ffmpeg 时菜单照样列 4K、
// 点了下半天才说转不了；转格式那一步任务条不说话。
@Suite struct YouTubeExportQualityTests {
    typealias F = FakeYouTube

    @Test("挑哪一档：1080p 及以下只要 H.264，横的比高、竖的比宽；1080p 以上先 AV1、再 VP9，先没有 HDR 的；不挑照 1080p（和第 09 张一样）")
    func picture() {
        let low = YouTubeVideoFile.picture(lines: 720, portrait: false)
        #expect(low.hasPrefix("bv[vcodec^=avc1][height<=720][ext=mp4][protocol=https]/") && !low.contains("av01") && !low.contains("vp9"), "\(low)")
        #expect(YouTubeVideoFile.picture(lines: 1080, portrait: true).hasPrefix("bv[vcodec^=avc1][width<=1080]"), "竖的照宽算")
        let sharp = YouTubeVideoFile.picture(lines: 2160, portrait: false).split(separator: "/").map(String.init)
        #expect(sharp.first == "bv[vcodec^=av01][height<=2160][dynamic_range=SDR][protocol=https]" && sharp.count == 5, "\(sharp)")
        #expect(sharp[1].hasPrefix("bv[vcodec^=vp9][height<=2160]") && !sharp.contains { $0.contains("avc1") }, "\(sharp)")
        #expect(YouTubeVideoFile.picture == YouTubeVideoFile.picture(lines: 1080, portrait: false))
    }

    @Test("转到几成：照 ffmpeg 报的「转到第几微秒」对总时长算，别的行不算，超过的算转完")
    func share() {
        #expect(VideoConverter.share("out_time_us=1500000", length: 3) == 0.5)
        #expect(VideoConverter.share("out_time_us=9000000", length: 3) == 1)
        #expect(VideoConverter.share("progress=continue", length: 3) == nil && VideoConverter.share("out_time_us=N/A", length: 3) == nil)
        #expect(VideoConverter.share("out_time_us=-5", length: 3) == nil && VideoConverter.share("out_time_us=100", length: 0) == nil)
    }

    @Test("「下没下」带上这台 Mac 能不能转格式：有 YouTube 视频才说，找得到 ffmpeg 是 true，拿掉是 false")
    func converter() async throws {
        let fixture = try await YouTubeExportTests.fixture()
        defer { fixture.stop() }
        let ask = { try await fixture.agent.send("POST", MediaAPI.state, body: Data(#"{"ids":[1]}"#.utf8), origin: nil) }
        #expect(try await ask().body["converter"] == .bool(true))
        fixture.tools.ffmpeg(false)
        #expect(try await ask().body["converter"] == .bool(false))
        let cover = try await fixture.agent.send("POST", MediaAPI.state, body: Data(#"{"ids":[1],"file":"\#(YouTubeContents.coverName)"}"#.utf8), origin: nil)
        #expect(cover.status == 200 && cover.body["converter"] == .null, "一条里的一个文件没有现下的视频，不说：\(cover.body)")
    }

    @Test("挑 720p：yt-dlp 照 720p 的 H.264 下，不转格式，导出的文件夹里只有 1.mp4")
    func lower() async throws {
        let fixture = try await YouTubeExportTests.fixture()
        defer { fixture.stop() }
        let state = try await finished(fixture, lines: 720)
        #expect(state.saved.count == 1 && state.failures.isEmpty, "\(state)")
        let ran = fixture.tools.ran()
        #expect(ran.first?.contains("-f \(YouTubeVideoFile.picture(lines: 720, portrait: false)) ") == true, "\(ran)")
        #expect(fixture.tools.converted().isEmpty, "1080p 及以下不转格式")
        let saved = URL(filePath: state.saved[0], directoryHint: .isDirectory)
        #expect(try FileManager.default.contentsOfDirectory(atPath: saved.path) == [Library.onlineVideoName], "防：下的、转的那个藏起来的文件夹留下")
    }

    @Test("挑 2160p：yt-dlp 先要 AV1，下好交给 ffmpeg 转 HEVC（hvc1）、声音原样、照声音的真实时长截，导出的是转好的那份")
    func sharp() async throws {
        let fixture = try await YouTubeExportTests.fixture()
        defer { fixture.stop() }
        let state = try await finished(fixture, lines: 2160)
        #expect(state.saved.count == 1 && state.failures.isEmpty, "\(state)")
        #expect(fixture.tools.ran().first?.contains("-f bv[vcodec^=av01][height<=2160]") == true, "\(fixture.tools.ran())")
        let converted = fixture.tools.converted()
        #expect(converted.count == 1, "\(converted)")
        let args = converted.first ?? ""
        for one in ["-c:v hevc_videotoolbox", "-q:v \(VideoConverter.quality)", "-tag:v hvc1", "-c:a copy", "-map 0:v:0 -map 1:a:0", "-progress pipe:1"] {
            #expect(args.contains(one), "少了 \(one)：\(args)")
        }
        let length = Double(args.components(separatedBy: " -t ").last?.split(separator: " ").first ?? "") ?? 0
        #expect(abs(length - Double(FakeTalk.seconds)) < 0.2, "照声音的真实时长截：\(args)")
        let saved = URL(filePath: state.saved[0], directoryHint: .isDirectory)
        #expect(try FileManager.default.contentsOfDirectory(atPath: saved.path) == [Library.onlineVideoName], "防：下的、转的那个藏起来的文件夹留下")
    }

    @Test("挑 2160p 但这台 Mac 没 ffmpeg：不下、算没导成、说清缺什么，导出的文件夹里什么都不留")
    func noConverter() async throws {
        let fixture = try await YouTubeExportTests.fixture()
        defer { fixture.stop() }
        fixture.tools.ffmpeg(false)
        let state = try await finished(fixture, lines: 2160)
        #expect(state.saved.isEmpty && state.failures == ["这台 Mac 上没有转视频格式的 ffmpeg，导不了 1080p 以上的 YouTube 视频"], "\(state)")
        #expect(fixture.tools.ran().isEmpty, "防：先下半天才说转不了")
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.out.path).isEmpty)
    }

    @Test("转格式那一步任务条有话说：下完以后报 convert，从 0 到 1")
    func steps() async throws {
        let tools = try await FakeYouTubeTools.start()
        defer { tools.stop() }
        let work = TestTemp.root.appending(path: "himind-yt-quality-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let youtube = YouTubeTools(runtimes: work, releases: tools.releases,
                                   download: FileDownload(network: Downloads.offlineNetwork, retryAfter: .milliseconds(10)), now: { Date() })
        let heard = Heard()
        let file = YouTubeVideoFile(download: YouTubeDownload(tools: youtube, browser: "chrome"), converter: tools.converter)
        try await file.fetch(F.url, lines: 1440, to: work.appending(path: "1.mp4")) { heard.add($0) }
        let steps = heard.all
        let convert = steps.filter { $0.what == .convert }.map(\.progress)
        #expect(convert.first == 0 && convert.last == 1 && convert.count >= 3, "\(convert)")
        #expect(steps.lastIndex { $0.what == .video }! < steps.firstIndex { $0.what == .convert }!, "先下完再转：\(steps)")
    }

    private func finished(_ fixture: YouTubeExportTests.Fixture, lines: Int) async throws -> ExportAPI.State {
        let request = ExportAPI.Request(ids: [1], format: .media, folder: fixture.out.path, tools: true, lines: lines)
        let started = try await fixture.agent.send("POST", ExportAPI.start, body: try JSONEncoder().encode(request), origin: nil)
        #expect(started.status == 200, "\(started.body)")
        await fixture.agent.agent.exporter.idle()
        return await fixture.agent.agent.exporter.state()
    }

    private final class Heard: @unchecked Sendable {
        private let lock = NSLock()
        private var steps: [ExportAPI.Step] = []
        func add(_ step: ExportAPI.Step) { lock.withLock { steps.append(step) } }
        var all: [ExportAPI.Step] { lock.withLock { steps } }
    }
}
