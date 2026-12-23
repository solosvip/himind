import AVFoundation
import Foundation
import Shared
import Testing
@testable import Agent

// 导出 YouTube 视频（YouTube这条线第 09 张）：视频不下进资料库，导出时用 YouTube 工具（假 yt-dlp，FakeYouTubeTools）现下画面和声音、合成一个 mp4。
// 不连真的 GitHub、YouTube，不碰真的 Chrome；封面在测试里拿不到（只连本机），算拿不到的那一个。
// 防：统计不算它（菜单里没有「视频」）、算成能「下载」的；工具没下好、没答应就下；画面照文件头上错的时长合（后半段没画面）；
// 资料库里多了视频；「导出 ▸ 视频」时视频没了、要登录，导出一个只有封面的文件夹、不说为什么；MD 里视频那一行不指本地的那份。
@Suite struct YouTubeExportTests {
    typealias F = FakeYouTube

    struct Fixture {
        let tools: FakeYouTubeTools
        let agent: TestAgent
        let out: URL

        func stop() {
            agent.stop()
            tools.stop()
            try? FileManager.default.removeItem(at: out)
        }

        func export(_ format: ExportAPI.Format, tools agreed: Bool? = true) async throws -> TestAgent.Reply {
            let request = ExportAPI.Request(ids: [1], format: format, folder: out.path, tools: agreed)
            return try await agent.send("POST", ExportAPI.start, body: try JSONEncoder().encode(request), origin: nil)
        }

        func finished(_ format: ExportAPI.Format) async throws -> ExportAPI.State {
            let started = try await export(format)
            #expect(started.status == 200, "\(started.body)")
            await agent.agent.exporter.idle()
            return await agent.agent.exporter.state()
        }

        /// 资料库里这条的文件夹叫什么
        func folder() throws -> String { try agent.rows("SELECT folder FROM items WHERE id = 1")[0][0].text ?? "" }

        /// 资料库里这条的文件夹：路径 → 内容
        func snapshot() throws -> [String: Data] {
            var files: [String: Data] = [:]
            let root = agent.library.appending(path: try folder())
            for case let file as URL in FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) ?? .init() where !file.hasDirectoryPath {
                files[file.path] = try Data(contentsOf: file)
            }
            return files
        }
    }

    static func fixture() async throws -> Fixture {
        let tools = try await FakeYouTubeTools.start()
        let agent = try await TestAgent.start(downloadMedia: false, youtubeTools: tools)
        _ = try await agent.post("/v1/collect", F.collect(raw: F.raw(captions: nil)))
        await agent.downloaded()
        let out = TestTemp.root.appending(path: "himind-yt-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        return Fixture(tools: tools, agent: agent, out: out)
    }

    @Test("统计里 YouTube 视频算只能导出的（菜单写「视频」、不出「下载」）；工具没下好、没答应先回 412，不下工具也不导")
    func asksFirst() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let library = fixture.agent.agent.library
        let state = try await library.mediaState(.init(ids: [1]))
        #expect(state.videos == .init(exportOnly: 1) && state.images == .init(), "\(state)")
        #expect(try await library.mediaState(.init(ids: [1], file: YouTubeContents.coverName)).videos.exportOnly == 0, "一条里的一个文件不算")

        let asked = try await fixture.export(.media, tools: nil)
        #expect(asked.status == YouTubeToolsAPI.needStatus && asked.body["error"].string == YouTubeToolsAPI.needForExport, "\(asked.body)")
        #expect(fixture.tools.requests(YouTubeTranscribeTests.api) == 0 && fixture.tools.ran().isEmpty, "防：没答应就下工具")
        #expect(await fixture.agent.agent.exporter.state().phase == .idle)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.out.path).isEmpty)
    }

    @Test("「导出 ▸ 视频」答应了：先下工具，画面、声音各下一档合成一个 mp4（6 秒的画面照 3 秒的声音截），资料库一个字节没改")
    func media() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let before = try fixture.snapshot()

        let state = try await fixture.finished(.media)
        #expect(state.phase == .done && state.saved.count == 1 && state.failures.isEmpty && state.step == nil && state.missing == 1, "\(state)")
        let saved = URL(filePath: state.saved[0], directoryHint: .isDirectory)
        #expect(try FileManager.default.contentsOfDirectory(atPath: saved.path) == [Library.onlineVideoName], "防：下的时候那个藏起来的文件夹留下")
        let asset = AVURLAsset(url: saved.appending(path: Library.onlineVideoName))
        let kinds = try await asset.load(.tracks).map(\.mediaType)
        #expect(kinds.contains(.video) && kinds.contains(.audio), "\(kinds)")
        let seconds = try await asset.load(.duration).seconds
        #expect(abs(seconds - Double(FakeTalk.seconds)) < 0.2, "画面照声音的真实时长截：\(seconds)")

        let ran = fixture.tools.ran()
        #expect(ran.count == 2 && ran[0].contains("-f \(YouTubeVideoFile.picture)") && ran[1].contains("-f \(YouTubeAudio.format)"), "\(ran)")
        #expect(ran.allSatisfy { $0.hasSuffix("-- \(F.url)") && !$0.contains("--cookies-from-browser") })
        #expect(try fixture.snapshot() == before, "防：资料库里这条多了视频")
        #expect(try fixture.agent.rows("SELECT COUNT(*) FROM files WHERE kind = 'video'") == [[.integer(0)]])
    }

    @Test("MD：内容里视频那一行指本地的 视频/1.mp4；视频没了的照别的文件算拿不到，那一行换回视频页")
    func markdown() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let name = try fixture.folder().split(separator: "/").last.map(String.init) ?? ""

        let state = try await fixture.finished(.markdown)
        #expect(state.saved.count == 1 && state.failures.isEmpty, "\(state)")
        let saved = URL(filePath: state.saved[0], directoryHint: .isDirectory)
        #expect(FileManager.default.fileExists(atPath: saved.appending(path: "视频/\(Library.onlineVideoName)").path))
        let text = try String(contentsOf: saved.appending(path: name + ".md"), encoding: .utf8)
        #expect(text.contains("![视频](视频/\(Library.onlineVideoName))") && !text.contains("![视频](\(F.url))"), "\(text)")

        fixture.tools.mode("gone")
        let gone = try await fixture.finished(.markdown)
        #expect(gone.saved.count == 1 && gone.failures.isEmpty && gone.missing == 2, "视频和封面都拿不到：\(gone)")
        let again = try String(contentsOf: URL(filePath: gone.saved[0]).appending(path: name + ".md"), encoding: .utf8)
        #expect(again.contains("![视频](\(F.url))") && !again.contains("](视频/"), "\(again)")
    }

    @Test("「导出 ▸ 视频」时视频没了、要登录借不到：这条算没导成、说清原因，导出的文件夹里什么都不留")
    func mediaFails() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        fixture.tools.mode("gone")
        let gone = try await fixture.finished(.media)
        #expect(gone.saved.isEmpty && gone.failures == [Library.videoGone], "\(gone)")

        fixture.tools.mode("always")
        let login = try await fixture.finished(.media)
        #expect(login.saved.isEmpty && login.failures == ["YouTube 要求登录才能下载：请在 Chrome 里登录 YouTube 后重试"], "\(login)")
        #expect(fixture.tools.ran().last?.contains("--cookies-from-browser chrome") == true, "先不借，说要登录再借 Chrome 的登录")
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.out.path).isEmpty, "防：留下只有封面的文件夹、下到一半的")
    }

    @Test("下到几成：画面占九成、声音一成，照 yt-dlp 报的字节算（一共多少不知道的用估计的）；工具没下好先报下工具的")
    func progress() async throws {
        let tools = try await FakeYouTubeTools.start()
        defer { tools.stop() }
        let work = TestTemp.root.appending(path: "himind-yt-progress-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let youtube = YouTubeTools(runtimes: work, releases: tools.releases,
                                   download: FileDownload(network: Downloads.offlineNetwork, retryAfter: .milliseconds(10)), now: { Date() })
        let heard = Heard()
        try await YouTubeVideoFile(download: YouTubeDownload(tools: youtube, browser: "chrome")).fetch(F.url, to: work.appending(path: "1.mp4")) {
            heard.add($0)
        }
        let steps = heard.all
        let video = steps.filter { $0.what == .video }.map(\.progress)
        let wanted = [0.45, 0.9, 0.9, 0.95, 1, 1]
        #expect(video.count == wanted.count && zip(video, wanted).allSatisfy { abs($0 - $1) < 0.001 }, "\(video)")
        #expect(steps.first?.what == .tools && steps.lastIndex { $0.what == .tools }! < steps.firstIndex { $0.what == .video }!, "\(steps)")
        #expect(FileManager.default.fileExists(atPath: work.appending(path: "1.mp4").path))
        #expect(YouTubeDownload.share("himind 5 NA NA") == nil && YouTubeDownload.share("[download] 50.0%") == nil)
    }

    private final class Heard: @unchecked Sendable {
        private let lock = NSLock()
        private var steps: [ExportAPI.Step] = []
        func add(_ step: ExportAPI.Step) { lock.withLock { steps.append(step) } }
        var all: [ExportAPI.Step] { lock.withLock { steps } }
    }
}
