import Foundation
import Shared
import Testing
@testable import Agent

// 抖音的视频照设置「下载媒体」下到资料库（抖音这条线第 03 张）：勾着的存的时候下，没勾的只记只带视频编号的地址、详情里在线放；
// 单独下载、删除已下载的、导出、补下载和推文、公众号、小红书的视频一样。视频、封面从检查自己的假服务取（FakeDouyin.sources），不连抖音。
// 防：勾了不下、没勾偷偷下；下好了详情还放网上那份、写着没下（菜单还让下）；删了的文件还在；导出下好的又去抖音取；补下载数不到抖音的视频。
@Suite struct DouyinDownloadTests {
    typealias F = FakeDouyin
    static let folder = DouyinCollectTests.folder
    static var clip: String { "/vid/1080x1920/" + F.videoUri }

    static func start(_ server: FakeImageServer) async throws -> TestAgent {
        try await TestAgent.start(downloadMedia: false, sources: F.sources(playHost: server.url("/vid/1080x1920/")))
    }

    /// 存一条（封面照下，检查里取不到抖音的封面，没下成；只看视频）
    static func save(_ agent: TestAgent, _ server: FakeImageServer) async throws -> Int64 {
        #expect(try await agent.post("/v1/collect", F.collect()).body["status"].string == "accepted")
        await agent.downloaded()
        return try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    @Test("勾着抖音的视频：存的时候下到资料库 视频/2.mp4（下的是只带视频编号的那个地址），内容.md 写本地路径；详情里放本机那一份、写着下好了")
    func downloads() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await Self.start(server)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.douyin.id]))
        let id = try await Self.save(agent, server)
        #expect(server.requests(Self.clip) == 1)
        #expect(try video(agent, id) == "done")
        #expect(try Data(contentsOf: path(agent, "视频/2.mp4")) == FakeImageServer.fakeVideo(Self.clip))
        let text = try agent.contents(Self.folder)
        #expect(text.contains("\n![视频](视频/2.mp4)\n") && !text.contains("127.0.0.1"), "\(text)")
        let media = try await detail(agent, id)
        #expect(media.play.hasPrefix("himind://files/item/\(id)/2.mp4") && media.file == "2.mp4" && media.state == .done, "\(media)")
    }

    @Test("没勾：只记地址、不去取，详情里放抖音那个地址；单独下载、删除已下载的；导出没下的照地址现取，下好的拷本机那份、不再去取；资料库导出前后不变")
    func onDemand() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await Self.start(server)
        defer { agent.stop() }
        let id = try await Self.save(agent, server)
        let remote = server.url(Self.clip)
        #expect(server.requests(Self.clip) == 0, "没勾不去取")
        #expect(try video(agent, id) == "remote")
        #expect(try agent.contents(Self.folder).contains("![视频](\(remote))"))
        var media = try await detail(agent, id)
        #expect(media.play == remote && media.file == "2.mp4" && media.state == .remote, "\(media)")

        let out = TestTemp.root.appending(path: "himind-export-douyin-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }
        var state = try await export(agent, id, to: out, name: "没下的")
        #expect(state.phase == .done && state.failures.isEmpty, "\(state)")
        #expect(try Data(contentsOf: out.appending(path: "没下的.mp4")) == FakeImageServer.fakeVideo(Self.clip))
        #expect(server.requests(Self.clip) == 1)
        #expect(try video(agent, id) == "remote", "导出不写资料库")

        // 播放器「⋯」、右键里单独下这一个
        #expect(try await post(agent, MediaAPI.download, id).status == 200)
        await agent.downloaded()
        #expect(try video(agent, id) == "done")
        #expect(server.requests(Self.clip) == 2)
        media = try await detail(agent, id)
        #expect(media.play.hasPrefix("himind://files/item/\(id)/2.mp4") && media.state == .done, "\(media)")
        state = try await export(agent, id, to: out, name: "下好的")
        #expect(state.phase == .done && server.requests(Self.clip) == 2, "下好的拷本机那份，不再去取：\(state)")
        #expect(try Data(contentsOf: out.appending(path: "下好的.mp4")) == FakeImageServer.fakeVideo(Self.clip))

        let removed = try WindowAPI.decoder.decode(Undoable<MediaAPI.Removed>.self, from: try await post(agent, MediaAPI.remove, id).data)
        #expect(removed.value.files == 1 && removed.value.bytes > 0)
        #expect(try video(agent, id) == "remote")
        #expect(!FileManager.default.fileExists(atPath: path(agent, "视频/2.mp4").path))
        #expect(try agent.contents(Self.folder).contains("![视频](\(remote))"), "内容.md 指回抖音的地址")
        media = try await detail(agent, id)
        #expect(media.play == remote && media.state == .remote, "\(media)")
    }

    @Test("勾上抖音的视频时问补不补：已经存了的那条没下的视频算进去；补完下到资料库")
    func backfill() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await Self.start(server)
        defer { agent.stop() }
        let id = try await Self.save(agent, server)
        let choice = Data(#"{"images": [], "videos": ["douyin"]}"#.utf8)
        let plan = try WindowAPI.decoder.decode(BackfillAPI.Plan.self, from: try await agent.send("POST", BackfillAPI.plan, body: choice, origin: nil).data)
        #expect(plan.videos == 1, "\(plan)")
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.douyin.id]))
        #expect(try await agent.send("POST", BackfillAPI.start, body: choice, origin: nil).status == 200)
        await agent.backfilled()
        #expect(try video(agent, id) == "done")
        #expect(server.requests(Self.clip) == 1)
    }

    // MARK: - 小工具

    /// 视频那个文件（视频/2.mp4）下没下
    private func video(_ agent: TestAgent, _ item: Int64) throws -> String? {
        try agent.rows("SELECT state FROM files WHERE item_id = \(item) AND name = '2.mp4'").first?.first?.text
    }

    private func path(_ agent: TestAgent, _ name: String) -> URL {
        agent.library.appending(path: Self.folder).appending(path: name)
    }

    private func detail(_ agent: TestAgent, _ id: Int64) async throws -> MediaDetail.Video {
        try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=\(id)").data)
    }

    private func export(_ agent: TestAgent, _ id: Int64, to out: URL, name: String) async throws -> ExportAPI.State {
        let video = ExportAPI.Video(file: DouyinContents.video, lines: 0, name: name)
        _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [id], format: .video, folder: out.path, video: video))
        await agent.agent.exporter.idle()
        return await agent.agent.exporter.state()
    }

    private func post(_ agent: TestAgent, _ path: String, _ id: Int64) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data("{\"ids\": [\(id)], \"file\": \"2.mp4\"}".utf8), origin: nil)
    }
}
