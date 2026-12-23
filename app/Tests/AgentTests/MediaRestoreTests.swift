import Foundation
import Shared
import Testing
@testable import Agent

// 视频详情里「从备份恢复」要的（待定第 163 张）：抖音视频下好了在 himind 里删了、只在备份里，详情带着是哪个、哪类、在哪个备份位置
// （和推文详情、图文详情同一份 ItemDetail.Backup）。防：只在备份里的抖音视频在详情里放不出来、没处恢复。
@Suite struct MediaRestoreTests {
    private func detail(_ agent: TestAgent, _ id: Int64) async throws -> MediaDetail.Video {
        try WindowAPI.decoder.decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=\(id)").data)
    }

    @Test("下好的抖音视频删了、只在备份里：详情改说没下、放原网站那个地址，带着是 视频/2.mp4、哪类、在哪个备份位置；都在本机时不带")
    func backup() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let agent = try await DouyinDownloadTests.start(server)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.douyin.id]))
        let id = try await DouyinDownloadTests.save(agent, server)
        let before = try await detail(agent, id)
        #expect(before.state == .done && before.backup == nil, "都在本机：\(before)")

        try agent.sql("""
            INSERT INTO backup_destinations (id, kind, name, location, added_at) VALUES ('t7', 'folder', 'T7', '/Volumes/没插上的T7', '2026-11-01T00:00:00Z')
            """)
        #expect(try await agent.send("POST", MediaAPI.remove, body: Data("{\"ids\": [\(id)]}".utf8), origin: nil).status == 200)
        try agent.sql("INSERT INTO backup_places (difference, destination, time) SELECT id, 't7', '2026-12-01T00:00:00Z' FROM backup_differences")
        let after = try await detail(agent, id)
        #expect(after.file == "2.mp4" && after.state == .remote && after.play == server.url(DouyinDownloadTests.clip), "\(after)")
        let found = try #require(after.backup)
        #expect(found.folder == DouyinCollectTests.folder && found.kinds == [.only] && found.places == ["t7"] && !found.restoring, "\(found)")
        #expect(found.videos == ["2.mp4"], "\(found)")
    }
}
