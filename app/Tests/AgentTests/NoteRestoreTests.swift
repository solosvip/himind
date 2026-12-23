import Foundation
import Shared
import Testing
@testable import Agent

// 图文详情里「从备份恢复」要的（待定第 163 张）：每张图在 图片/ 里叫什么、下没下，这一条只在备份里的那几张（和推文详情同一份 ItemDetail.Backup）。
// 防：图文详情里只在备份里的图打不开、没处恢复；替换图该写「原图已不可访问」写成了「本机文件已丢失」。
@Suite struct NoteRestoreTests {
    typealias F = FakeXhs

    private func note(_ agent: TestAgent, _ id: Int64) async throws -> NoteAPI.Reply {
        try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
    }

    @Test("下好的图删了、只在备份里：每张图改说没下，详情带着是哪几张、哪类、在哪个备份位置")
    func backup() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await XhsImageTests.start(images)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.xhs.id]))
        let id = try await XhsImageTests.save(agent)
        let before = try await note(agent, id)
        #expect(before.images.map { "\($0.file ?? "-") \($0.state.rawValue)" } == ["1.webp done", "2.webp done"])
        #expect(before.backup == nil, "都在本机")

        try agent.sql("""
            INSERT INTO backup_destinations (id, kind, name, location, added_at) VALUES ('t7', 'folder', 'T7', '/Volumes/没插上的T7', '2026-11-01T00:00:00Z')
            """)
        #expect(try await agent.send("POST", MediaAPI.remove, body: Data("{\"ids\": [\(id)]}".utf8), origin: nil).status == 200)
        try agent.sql("INSERT INTO backup_places (difference, destination, time) SELECT id, 't7', '2026-12-01T00:00:00Z' FROM backup_differences")
        let after = try await note(agent, id)
        #expect(after.images.map { "\($0.file ?? "-") \($0.state.rawValue)" } == ["1.webp remote", "2.webp remote"])
        let found = try #require(after.backup)
        #expect(found.folder == XhsCollectTests.folder && found.kinds == [.only] && found.places == ["t7"] && !found.restoring, "\(found)")
        #expect(found.images == ["1.webp", "2.webp"] && found.videos.isEmpty, "\(found)")
    }

    @Test("一张图照原图地址找资料库记的文件：下好的给本机地址；没记的（刚收下）不写文件名、当不下载；同一个地址记了两个名字取排前面的")
    func lookup() {
        var lookup = DetailLookup()
        lookup.files = [
            "2.webp": .init(state: .done, error: nil, src: "himind://files/item/7/2.webp?v=1", url: "https://example.com/b"),
            "3.webp": .init(state: .remote, error: nil, src: nil, url: "https://example.com/c"),
            "1.webp": .init(state: .remote, error: nil, src: nil, url: "https://example.com/c"),
        ]
        #expect(lookup.noteImage(url: "https://example.com/b", width: 4, height: 3)
            == NoteAPI.Image(src: "himind://files/item/7/2.webp?v=1", width: 4, height: 3, file: "2.webp", state: .done))
        #expect(lookup.noteImage(url: "https://example.com/c", width: 4, height: 3)
            == NoteAPI.Image(src: "https://example.com/c", width: 4, height: 3, file: "1.webp", state: .remote))
        #expect(lookup.noteImage(url: "https://example.com/a", width: 4, height: 3)
            == NoteAPI.Image(src: "https://example.com/a", width: 4, height: 3, file: nil, state: .remote))
    }
}
