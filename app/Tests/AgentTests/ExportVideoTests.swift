import Foundation
import Shared
import Testing
@testable import Agent

// 导出一个视频的一档（下载与导出第 04 张，视频上右键、播放器「⋯」的「导出视频 ▸」）：存一条带视频的推文（开着下载，存好的是 720p），
// 导存好的那档看是不是原样拷、不去 X 要；导别的档看是不是从 X 取的那一档；资料库里那条（文件、下载记录）一个字节不改。
// 另看重名加「 2」、X 那边没有了、取消、写不进的文件夹、接口拦什么。
@Suite struct ExportVideoTests {
    static let gonePath = "/gone/1920x1080/a.mp4"

    struct Fixture {
        let images: FakeImageServer
        let agent: TestAgent
        let out: URL
        let id: Int64
        let folder: URL

        func stop() {
            agent.stop()
            images.stop()
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: out.path)
            try? FileManager.default.removeItem(at: out)
        }

        func export(_ lines: Int, name: String = "@tester 2026-10-22") async throws -> ExportAPI.State {
            let video = ExportAPI.Video(file: "2.mp4", lines: lines, name: name)
            _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [id], format: .video, folder: out.path, video: video))
            await agent.agent.exporter.idle()
            return await agent.agent.exporter.state()
        }

        /// 资料库里这条：文件夹里每个文件的内容，和下载记录
        func snapshot() throws -> [String: Data] {
            var files: [String: Data] = [:]
            for case let file as URL in FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) ?? .init() where !file.hasDirectoryPath {
                files[file.path] = try Data(contentsOf: file)
            }
            let records = try agent.rows("SELECT name, state, url, variant, pick FROM files WHERE item_id = \(id) ORDER BY name")
            files["下载记录"] = Data(String(describing: records).utf8)
            return files
        }

        func listed() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: out.path).sorted() }
    }

    /// 存一条带视频的推文：180、360、720p 在假服务上，1080p 那档的地址原网站说没有了；开着下载，存好的是 720p
    static func fixture() async throws -> Fixture {
        let images = try FakeImageServer.start()
        let agent = try await TestAgent.start()
        let paths = Array(VideoDownloadTests.paths.dropLast()) + [gonePath]
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [VideoDownloadTests.tweet(images, paths: paths)]))
        await agent.downloaded()
        let row = try #require(try agent.rows("SELECT id, folder FROM items").first)
        let out = TestTemp.root.appending(path: "himind-export-video-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let id = try #require(row[0].integer)
        let folder = agent.library.appending(path: try #require(row[1].text), directoryHint: .isDirectory)
        return Fixture(images: images, agent: agent, out: out, id: id, folder: folder)
    }

    @Test("导存好的那档：原样拷、不去 X 要；导别的档：从 X 取那一档，不放进资料库；资料库里那条一个字节不改")
    func exportsQualities() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let before = try fixture.snapshot()
        let asked = fixture.images.requests("/vid/1280x720/a.mp4")

        let stored = try await fixture.export(720)
        let first = fixture.out.appending(path: "@tester 2026-10-22.mp4")
        #expect(stored.phase == .done && stored.format == .video && stored.total == 1 && stored.done == 1)
        #expect(stored.saved == [first.path] && stored.failures.isEmpty && stored.missing == 0)
        #expect(try Data(contentsOf: first) == Data(contentsOf: fixture.folder.appending(path: "视频/2.mp4")))
        #expect(fixture.images.requests("/vid/1280x720/a.mp4") == asked)

        let other = try await fixture.export(360)
        let second = fixture.out.appending(path: "@tester 2026-10-22 2.mp4")
        #expect(other.phase == .done && other.saved == [second.path])
        #expect(try Data(contentsOf: second) == FakeImageServer.fakeVideo("/vid/640x360/a.mp4"))
        #expect(try fixture.listed() == ["@tester 2026-10-22 2.mp4", "@tester 2026-10-22.mp4"])
        #expect(try fixture.snapshot() == before)
    }

    @Test("X 那边没有了：说「原视频已不可访问」，导出的文件夹里不留半截；没有这一档说没有")
    func failures() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let gone = try await fixture.export(1080)
        #expect(gone.phase == .done && gone.saved.isEmpty && gone.failures == [Library.videoGone])
        let missing = try await fixture.export(2160)
        #expect(missing.failures == ["此视频没有 2160p 清晰度"])
        #expect(try fixture.listed().isEmpty)
    }

    @Test("取消：正从 X 取的那档不要了，导出的文件夹里不留半截；取消以后能再导")
    func cancels() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let held = "/vid/320x180/a.mp4"
        fixture.images.hold(held)
        defer { fixture.images.release(held) }
        let exporter = fixture.agent.agent.exporter
        let video = ExportAPI.Video(file: "2.mp4", lines: 180, name: "取消的")
        _ = try await exporter.start(ExportAPI.Request(ids: [fixture.id], format: .video, folder: fixture.out.path, video: video))
        while fixture.images.requests(held) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        let cancelled = try await exporter.cancel()
        #expect(cancelled.phase == .cancelled && cancelled.saved.isEmpty)
        fixture.images.release(held)
        await exporter.idle()
        #expect(try fixture.listed().isEmpty)
        #expect(try await fixture.export(720).saved == [fixture.out.appending(path: "@tester 2026-10-22.mp4").path])
    }

    @Test("写不进的文件夹：开始时就说没有权限（防：导到一半才失败，或者说不清为什么）")
    func readOnlyFolder() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: fixture.out.path)
        let video = ExportAPI.Video(file: "2.mp4", lines: 720, name: "只读")
        await #expect(throws: Rejection.badRequest(Exporter.noPermission)) {
            try await fixture.agent.agent.exporter.start(ExportAPI.Request(ids: [fixture.id], format: .video, folder: fixture.out.path, video: video))
        }
    }

    @Test("接口：导视频要正好一条、写哪个视频哪一档、名字不能带「/」不能以「.」开头；照接口的写法读得懂")
    func routes() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        func body(_ ids: [Int64], video: JSONValue?) -> JSONValue {
            var fields: [String: JSONValue] = ["ids": .array(ids.map { .int($0) }), "format": .string("video"), "folder": .string(fixture.out.path)]
            fields["video"] = video
            return .object(fields)
        }
        func video(_ name: String) -> JSONValue { .object(["file": .string("2.mp4"), "lines": .int(720), "name": .string(name)]) }
        for wrong in [body([fixture.id, fixture.id], video: video("a")), body([fixture.id], video: nil), body([fixture.id], video: video("a/b")),
                      body([fixture.id], video: video(".藏起来")), body([fixture.id], video: video(""))] {
            #expect(try await fixture.agent.post(ExportAPI.start, wrong, origin: nil).status == 400)
        }
        let started = try await fixture.agent.post(ExportAPI.start, body([fixture.id], video: video("照接口")), origin: nil)
        #expect(started.status == 200 && started.body["phase"].string == "running" && started.body["format"].string == "video")
        await fixture.agent.agent.exporter.idle()
        #expect(try fixture.listed() == ["照接口.mp4"])
    }
}
