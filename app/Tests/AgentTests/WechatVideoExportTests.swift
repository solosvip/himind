import Foundation
import Shared
import Testing
@testable import Agent

// 导出公众号原版里的一个视频（公众号这条线第 23 张第三步，播放器「⋯」、右键的「导出视频」）：只有一档，不看几 p。
// 没下的照记着的地址现取文章页拿新地址再取（微信的地址几个小时就失效）；下好的原样拷本机那份，不去微信；资料库里那条一个字节不改。
// 防：导出拿过期的地址、下好了还去微信取（断网就导不出）、发布者删了的说不清为什么、导出顺手改了资料库。
@Suite struct WechatVideoExportTests {
    typealias W = FakeWechat

    struct Fixture {
        let agent: TestAgent
        let fake: FakeWechatVideoServer
        let out: URL
        let id: Int64

        func stop() {
            agent.stop()
            fake.stop()
            try? FileManager.default.removeItem(at: out)
        }

        func export(_ file: String, name: String = "虚构公众号 2026-12-02 1") async throws -> ExportAPI.State {
            let video = ExportAPI.Video(file: file, lines: 0, name: name)
            _ = try await agent.agent.exporter.start(ExportAPI.Request(ids: [id], format: .video, folder: out.path, video: video))
            await agent.agent.exporter.idle()
            return await agent.agent.exporter.state()
        }

        /// 原版里这段视频在资料库「视频」里叫什么
        func file(_ video: String) throws -> String {
            try #require(try agent.rows("SELECT name FROM files WHERE item_id = \(id) AND url = '\(WechatVideoFile.address(video))'").first?[0].text)
        }

        func records() throws -> String { String(describing: try agent.rows("SELECT name, state, url FROM files WHERE item_id = \(id) ORDER BY name")) }
    }

    /// 存一篇夹着两段视频的公众号文章（wxv_1001 能放，wxv_1002 发布者删了），视频没勾、只记着
    static func fixture() async throws -> Fixture {
        let fake = try FakeWechatVideoServer.start()
        let agent = try await TestAgent.start(wechatEndpoints: fake.endpoints, downloadMedia: false)
        #expect(try await agent.post("/v1/collect", W.collect(raw: W.article(page: W.page(body: W.videoBody)))).body["status"].string == "accepted")
        await agent.downloaded()
        let id = try #require(try agent.rows("SELECT id FROM items").first?[0].integer)
        let out = TestTemp.root.appending(path: "himind-export-wxvideo-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        return Fixture(agent: agent, fake: fake, out: out, id: id)
    }

    @Test("没下的：现取文章页拿新地址、带着来路取下来导出；资料库里那条不改（防：拿存的时候那个过期的地址去取）")
    func exportsRemote() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let before = try fixture.records()
        fixture.fake.expire()
        let state = try await fixture.export(try fixture.file("wxv_1001"))
        let saved = fixture.out.appending(path: "虚构公众号 2026-12-02 1.mp4")
        #expect(state.phase == .done && state.saved == [saved.path] && state.failures.isEmpty, "\(state)")
        #expect(try Data(contentsOf: saved) == FakeWechatVideoServer.video)
        #expect(fixture.fake.pageCount == 1 && fixture.fake.videoRequests.allSatisfy { $0.referer == WechatVideos.referer })
        #expect(try fixture.records() == before, "导出不往资料库里放")
    }

    @Test("下好的：原样拷本机那份，不去微信（微信停了也导得出来）")
    func exportsStored() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let name = try fixture.file("wxv_1001")
        let asked = try await fixture.agent.post(MediaAPI.download, .object(["ids": .array([.int(fixture.id)]), "file": .string(name)]), origin: nil)
        #expect(asked.status == 200, "\(asked.body)")
        await fixture.agent.downloaded()
        fixture.fake.stop()
        let state = try await fixture.export(name)
        #expect(state.phase == .done && state.saved.count == 1 && state.failures.isEmpty, "\(state)")
        #expect(try Data(contentsOf: fixture.out.appending(path: "虚构公众号 2026-12-02 1.mp4")) == FakeWechatVideoServer.video)
    }

    @Test("发布者删了的：说「原视频已不可访问」，文件夹里不留半截；这一篇里没有的视频说没有")
    func failures() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.stop() }
        let gone = try await fixture.export(try fixture.file("wxv_1002"))
        #expect(gone.phase == .done && gone.saved.isEmpty && gone.failures == [Library.videoGone], "\(gone)")
        let missing = try await fixture.export("99.mp4")
        #expect(missing.failures == ["此收藏中没有此视频：99.mp4"], "\(missing)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.out.path).isEmpty)
    }
}
