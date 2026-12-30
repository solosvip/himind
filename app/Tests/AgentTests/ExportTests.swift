import Foundation
import Shared
import Testing
@testable import Agent

// 导出整条收藏（媒体下载第 04 张，规格 .scratch/媒体下载/spec.md 用户故事 48～57）：存两条推文（假图片服务），
// 第一条开着下载（一张存好、一张原网站说没有了），第二条关着下载（只记地址），三种导法各导一遍，看导出的文件夹里有什么、
// 拿不到的写没写原地址、资料库里的两条一个字节没改。另看重名、几条一起导的速度、取消、接口拦什么。
@Suite struct ExportTests {
    struct Fixture {
        let images: FakeImageServer
        let agent: TestAgent
        let out: URL
        /// 第一条：1.webp 存好了，2.webp 原网站没有了；第二条：1.webp 只记地址
        let ids: [Int64]
        let folders: [String]

        func stop() {
            agent.stop()
            images.stop()
            try? FileManager.default.removeItem(at: out)
        }

        func export(_ ids: [Int64], _ format: ExportAPI.Format) async throws -> ExportAPI.State {
            _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: ids, format: format, folder: out.path))
            await agent.agent.exporter.idle()
            return await agent.agent.exporter.state()
        }

        /// 资料库里这两条的文件夹：路径 → 内容
        func snapshot() throws -> [String: Data] {
            var files: [String: Data] = [:]
            for folder in folders {
                let root = agent.library.appending(path: folder)
                for case let file as URL in FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) ?? .init()
                where !file.hasDirectoryPath {
                    files[file.path] = try Data(contentsOf: file)
                }
            }
            return files
        }
    }

    static func fixture(pace: BackfillPace = .instant, extra: Int = 0) async throws -> Fixture {
        let images = try FakeImageServer.start()
        let agent = try await TestAgent.start(backfillPace: pace)
        let first = ListFixtures.tweet("100", media: [ListFixtures.photo(images.url("/photo/120x80.jpg"), width: 120, height: 80),
                                                     ListFixtures.photo(images.url("/missing.jpg"), width: 50, height: 50)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [first]))
        await agent.downloaded()
        try await agent.agent.library.setMediaDownload(.init(enabled: false, sources: []))
        for index in 0...extra {
            let id = String(200 + index)
            let tweet = ListFixtures.tweet(id, media: [ListFixtures.photo(images.url("/photo/\(90 + index)x60.jpg"), width: 90, height: 60)])
            _ = try await agent.post("/v1/collect", FakeTweets.collect(root: id, [tweet]))
        }
        await agent.downloaded()
        let rows = try agent.rows("SELECT id, folder FROM items ORDER BY id")
        let out = TestTemp.root.appending(path: "himind-export-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        return Fixture(images: images, agent: agent, out: out, ids: rows.compactMap { $0[0].integer }, folders: rows.compactMap { $0[1].text })
    }

    static func isWebP(_ file: URL) -> Bool {
        guard let data = try? Data(contentsOf: file), data.count > 12 else { return false }
        return data.prefix(4) == Data("RIFF".utf8) && data.dropFirst(8).prefix(4) == Data("WEBP".utf8)
    }

    @Test("导出全部媒体：存好的原样拷、只记地址的从原网站下、原网站没有了的不再去要，算一个没拿到；资料库一个字节不改")
    func media() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let before = try fixture.snapshot()
        let missingAsked = fixture.images.requests("/missing.jpg")

        let state = try await fixture.export(fixture.ids, .media)
        #expect(state.phase == .done && state.done == 2 && state.total == 2 && state.missing == 1 && state.failures.isEmpty)
        let names = fixture.folders.map { URL(filePath: $0).lastPathComponent }
        #expect(state.saved == names.map { fixture.out.appending(path: $0).path })
        let first = fixture.out.appending(path: names[0])
        #expect(try FileManager.default.contentsOfDirectory(atPath: first.path) == ["1.webp"])
        #expect(try Data(contentsOf: first.appending(path: "1.webp"))
            == Data(contentsOf: fixture.agent.library.appending(path: fixture.folders[0]).appending(path: "图片/1.webp")))
        let second = fixture.out.appending(path: names[1])
        #expect(try FileManager.default.contentsOfDirectory(atPath: second.path) == ["1.webp"])
        #expect(Self.isWebP(second.appending(path: "1.webp")))
        #expect(fixture.images.requests("/missing.jpg") == missingAsked)
        #expect(try fixture.snapshot() == before)
        // 导出不写资料库：第二条照旧只记地址
        #expect(try fixture.agent.rows("SELECT state FROM files WHERE item_id = \(fixture.ids[1])") == [[.text("remote")]])
    }

    @Test("另存为 MD：一个 MD 加 图片/，拿到的写本地路径，没拿到的写原地址")
    func markdown() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let before = try fixture.snapshot()

        let state = try await fixture.export(fixture.ids, .markdown)
        #expect(state.phase == .done && state.missing == 1)
        let name = URL(filePath: fixture.folders[0]).lastPathComponent
        let folder = fixture.out.appending(path: name)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["\(name).md", "图片"])
        let text = try String(contentsOf: folder.appending(path: "\(name).md"), encoding: .utf8)
        #expect(text.hasPrefix("---\n来源: X\n"))
        #expect(text.contains("![](图片/1.webp)\n![](\(fixture.images.url("/missing.jpg")))"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "图片").path) == ["1.webp"])
        let secondName = URL(filePath: fixture.folders[1]).lastPathComponent
        let second = try String(contentsOf: fixture.out.appending(path: secondName).appending(path: "\(secondName).md"), encoding: .utf8)
        #expect(second.contains("![](图片/1.webp)"))
        #expect(Self.isWebP(fixture.out.appending(path: secondName).appending(path: "图片/1.webp")))
        #expect(try fixture.snapshot() == before)
    }

    @Test("另存为 HTML：一个能直接打开的网页加 图片/，开头是作者和原帖链接，没拿到的图指着原网站")
    func html() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let before = try fixture.snapshot()

        let state = try await fixture.export([fixture.ids[0]], .html)
        #expect(state.phase == .done && state.missing == 1)
        let name = URL(filePath: fixture.folders[0]).lastPathComponent
        let folder = fixture.out.appending(path: name)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["\(name).html", "图片"])
        let page = try String(contentsOf: folder.appending(path: "\(name).html"), encoding: .utf8)
        #expect(page.hasPrefix("<!doctype html>"))
        #expect(page.contains("<title>\(MarkdownHTML.escape(name))</title>"))
        #expect(page.contains("<p class=\"who\">列表样例作者（@tester）</p>"))
        #expect(page.contains("<a href=\"https://x.com/tester/status/100\">在 X 上看原帖</a>"))
        #expect(page.contains("<img src=\"图片/1.webp\""))
        #expect(page.contains("<img src=\"\(fixture.images.url("/missing.jpg"))\""))
        #expect(try fixture.snapshot() == before)
    }

    @Test("视频：存好的那档拷进 视频/，网页里是带封面、能放的视频")
    func video() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [VideoDownloadTests.tweet(images)]))
        await agent.downloaded()
        let out = TestTemp.root.appending(path: "himind-export-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }
        let row = try #require(try agent.rows("SELECT id, folder FROM items").first)

        _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [try #require(row[0].integer)], format: .html, folder: out.path))
        await agent.agent.exporter.idle()
        #expect(await agent.agent.exporter.state().missing == 0)
        let name = URL(filePath: try #require(row[1].text)).lastPathComponent
        let folder = out.appending(path: name)
        #expect(try Data(contentsOf: folder.appending(path: "视频/2.mp4")) == FakeImageServer.fakeVideo("/vid/1280x720/a.mp4"))
        let page = try String(contentsOf: folder.appending(path: "\(name).html"), encoding: .utf8)
        #expect(page.contains("<figure><video src=\"视频/2.mp4\" poster=\"图片/1.webp\" controls preload=\"metadata\"></video></figure>"))
        #expect(page.contains("<a href=\"https://x.com/tester/status/100/video/1\">视频（在 X 上看）</a>"))
    }

    @Test("重名的加「 2」「 3」，原来就有的不动；导完选的文件夹里不留藏起来的半截")
    func numbered() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let name = URL(filePath: fixture.folders[0]).lastPathComponent
        let mine = fixture.out.appending(path: name)
        try FileManager.default.createDirectory(at: mine, withIntermediateDirectories: true)
        try Data("用户自己的".utf8).write(to: mine.appending(path: "笔记.txt"))

        _ = try await fixture.export([fixture.ids[0]], .markdown)
        let state = try await fixture.export([fixture.ids[0]], .markdown)
        #expect(state.saved == [fixture.out.appending(path: "\(name) 3").path])
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.out.path).sorted() == [name, "\(name) 2", "\(name) 3"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: mine.path) == ["笔记.txt"])
        #expect(try String(contentsOf: mine.appending(path: "笔记.txt"), encoding: .utf8) == "用户自己的")
    }

    @Test("名字很长的那条（资料库文件夹名两百多字节）也导得出，导出的文件夹和资料库里的同名（系统的文件名按字符数算，最多 255 个）")
    func longName() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 一个字带一串附加符号：20 个字就有好几百字节，资料库的文件夹名截到 200 字节上下
        let text = String(repeating: "a" + String(repeating: "\u{0301}", count: 9), count: 20)
        let tweet = ListFixtures.tweet("100", media: [ListFixtures.photo(images.url("/photo/120x80.jpg"), width: 120, height: 80)])
            .setting(["legacy", "full_text"], .string(text))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        let row = try #require(try agent.rows("SELECT id, folder FROM items").first)
        let name = URL(filePath: try #require(row[1].text)).lastPathComponent
        #expect(name.utf8.count > 200)
        let out = TestTemp.root.appending(path: "himind-export-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }

        _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [try #require(row[0].integer)], format: .media, folder: out.path))
        await agent.agent.exporter.idle()
        let state = await agent.agent.exporter.state()
        #expect(state.failures.isEmpty && state.saved == [out.appending(path: name).path])
        #expect(FileManager.default.fileExists(atPath: out.appending(path: name).appending(path: "1.webp").path))
    }

    @Test("几条一起导：同一网站第一个不等、之后每个隔 1～3 秒；只导一条不等")
    func paced() async throws {
        let sleeps = Sleeps()
        let pace = BackfillPace(random: BackfillPace.hours, sleep: { host, seconds in sleeps.add(host, seconds) })
        let fixture = try await Self.fixture(pace: pace, extra: 2)
        defer { fixture.stop() }
        let remote = Array(fixture.ids.dropFirst())
        #expect(remote.count == 3)

        _ = try await fixture.export([remote[0]], .media)
        #expect(sleeps.all.isEmpty)
        let state = try await fixture.export(remote, .media)
        #expect(state.phase == .done && state.done == 3 && state.missing == 0)
        let host = String(fixture.images.url("").dropFirst("http://".count))
        #expect(sleeps.all.map(\.seconds) == [3600, 3600] && sleeps.all.allSatisfy { $0.host == host }, "照补下载那样按「主机名带端口」分网站")
    }

    @Test("几条一起导和补下载排同一个队：补下载正下着这个网站的一个，导出等它下完再下（防：两边同时敲同一个网站）")
    func sharesQueueWithBackfill() async throws {
        let fixture = try await Self.fixture(extra: 1)
        defer { fixture.stop() }
        let agent = fixture.agent
        // 补下载要补第二、三条的图，两张都先不回：补下载先下哪张都行，它占着这个网站
        let backfilling = "/photo/90x60.jpg", exporting = "/photo/91x60.jpg"
        fixture.images.hold(backfilling)
        fixture.images.hold(exporting)
        defer { fixture.images.release(backfilling); fixture.images.release(exporting) }
        let settings = try JSONValue.object(["media_download": .object(["enabled": .bool(true), "images": .array([.string("x")]), "videos": .array([.string("x")])])]).encoded()
        #expect(try await agent.send("PUT", SettingsAPI.settings, body: settings, origin: nil).status == 200)
        #expect(try await agent.send("POST", BackfillAPI.start, body: Data(#"{"images": ["x"], "videos": ["x"]}"#.utf8), origin: nil).status == 200)
        let requested = { fixture.images.requests(backfilling) + fixture.images.requests(exporting) }
        for _ in Patience() { guard requested() == 0 else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(requested() == 1, "补下载一次只下一个")
        let before = fixture.images.requests(exporting)

        // 导第一条（本地拷）和第三条（要从同一网站下 91x60）
        _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [fixture.ids[0], fixture.ids[2]], format: .media, folder: fixture.out.path))
        try await Task.sleep(for: .milliseconds(300))
        #expect(fixture.images.requests(exporting) == before, "补下载那一个没下完，导出不去要同一网站的")
        #expect(await agent.agent.exporter.state().done == 1, "第一条（本地拷）导好了，第三条排着")
        fixture.images.release(backfilling)
        fixture.images.release(exporting)
        await agent.agent.exporter.idle()
        let state = await agent.agent.exporter.state()
        // 没拿到的那一个是第一条里原网站说没有了的
        #expect(state.phase == .done && state.saved.count == 2 && state.missing == 1)
        #expect(fixture.images.requests(exporting) > before)
        await agent.backfilled()
    }

    @Test("取消：等正在导的那条收完尾再回——没下完的那条不要了（半截删掉），导好的留着，后面的不导")
    func cancels() async throws {
        let fixture = try await Self.fixture(extra: 1)
        defer { fixture.stop() }
        let remote = Array(fixture.ids.dropFirst())
        let held = "/photo/91x60.jpg"
        fixture.images.hold(held)
        defer { fixture.images.release(held) }

        let exporter = fixture.agent.agent.exporter
        _ = try await exporter.start(ExportAPI.Request(ids: [fixture.ids[0]] + remote, format: .markdown, folder: fixture.out.path))
        while fixture.images.requests(held) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        let cancelled = try await exporter.cancel()
        #expect(cancelled.phase == .cancelled)
        fixture.images.release(held)
        await exporter.idle()

        let state = await exporter.state()
        #expect(state.phase == .cancelled && state.done == 2 && state.saved.count == 2)
        let names = fixture.folders.prefix(2).map { URL(filePath: $0).lastPathComponent }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.out.path).sorted() == names.sorted())
        // 取消以后能再导
        #expect(try await exporter.start(ExportAPI.Request(ids: [remote[1]], format: .media, folder: fixture.out.path)).phase == .running)
        await exporter.idle()
        #expect(await exporter.state().phase == .done)
    }

    @Test("接口：只收窗口来的；文件夹不在、在资料库里面的不收；没在导时取消不收；不在了的那条记成没导成、别的照导")
    func routes() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        func body(_ ids: [Int64], folder: String) -> JSONValue {
            .object(["ids": .array(ids.map { .int($0) }), "format": .string("media"), "folder": .string(folder)])
        }
        #expect(try await fixture.agent.post(ExportAPI.start, body(fixture.ids, folder: fixture.out.path)).status == 403)
        #expect(try await fixture.agent.post(ExportAPI.start, body(fixture.ids, folder: "/没有/这个文件夹"), origin: nil).status == 400)
        #expect(try await fixture.agent.post(ExportAPI.start, body(fixture.ids, folder: fixture.agent.library.appending(path: fixture.folders[0]).path), origin: nil).status == 400)
        #expect(try await fixture.agent.post(ExportAPI.start, .object(["ids": .array([])]), origin: nil).status == 400)
        #expect(try await fixture.agent.post(ExportAPI.cancel, .object([:]), origin: nil).status == 409)
        #expect(try await fixture.agent.get(ExportAPI.state).body["phase"].string == "idle")

        let started = try await fixture.agent.post(ExportAPI.start, body([999, fixture.ids[1]], folder: fixture.out.path), origin: nil)
        #expect(started.status == 200 && started.body["phase"].string == "running")
        await fixture.agent.agent.exporter.idle()
        let state = try WindowAPI.decoder.decode(ExportAPI.State.self, from: try await fixture.agent.get(ExportAPI.state).data)
        #expect(state.phase == .done && state.done == 2 && state.saved.count == 1 && state.failures == ["第 999 条收藏不存在"])
    }

    @Test("导出网页里抄的颜色、字体和 DESIGN.md 的令牌一样（令牌改了这里跟着改）")
    func tokens() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../web/src/styles/tokens.css").standardizedFileURL
        let css = try String(contentsOf: file, encoding: .utf8)
        for token in ExportPage.tokens {
            #expect(css.contains("\n  \(token.name): \(token.value);"), "\(token.name) 在 tokens.css 里不是 \(token.value)")
        }
    }
}

/// 记下慢慢下叫等了几回、等多久（不真等）
private final class Sleeps: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [(host: String, seconds: Double)] = []
    func add(_ host: String, _ seconds: Double) { lock.withLock { list.append((host, seconds)) } }
    var all: [(host: String, seconds: Double)] { lock.withLock { list } }
}
