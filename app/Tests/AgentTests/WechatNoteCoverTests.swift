import Foundation
import Shared
import Testing
@testable import Agent

// 小绿书列表那张图用第一张图（公众号这条线第 19 张，2026-12-15 用户验收时看出来的）：微信给小绿书的封面是从第一张图里裁的方块，
// 照第一张图的竖格子排就被放大、裁掉一圈。新存的直接用第一张图、方块封面不下；以前存的开后台时照原始数据重写一回（Library+WechatNoteCovers）。
// 防：列表的图还是方块封面；多下一张没人看的方块；以前存的换的时候图对不上号、重新下载、方块封面的文件留着；换过一回又换。
@Suite struct WechatNoteCoverTests {
    typealias W = FakeWechat

    @Test("新存的：列表那张图是第一张图（照它的宽高），方块封面不记、不下；内容.md 里图照先后编号")
    func newSave() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let square = "https://mmbiz.qpic.cn/fake/square-cover.jpg"
        #expect(try await agent.post("/v1/collect", W.collect(raw: W.pictures(cover: square))).body["status"].string == "accepted")
        #expect(try agent.rows("SELECT name, url, listed FROM files ORDER BY name").map { [$0[0].text, $0[1].text, $0[2].integer.map(String.init)] }
                == [["1.webp", W.pictureURLs[0], "1"], ["2.webp", W.pictureURLs[1], "0"]], "防：多记一张方块封面、列表用它")
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=wxnote&limit=10").data)
        let media = try #require(page.items.first?.media.first)
        #expect(media.thumb == W.pictureURLs[0] && [media.width, media.height] == [1080, 1440], "\(media)")
        #expect(try !agent.contents(WechatPictureTests.folder).contains("square-cover"))
    }

    @Test("以前存的（方块封面是 1、图从 2 往后编）：开后台时换成第一张图；存好的图改名不重下，方块封面的文件删掉；缩略图补做；只换一回")
    func redoOld() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let pictures = [server.url("/photo/90x120.jpg"), server.url("/photo/60x80.jpg")]
        let cover = server.url("/photo/80x80.jpg")
        let first = try await TestAgent.start()
        try await first.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.x.id, Source.wechatNote.id]))
        _ = try await first.post("/v1/collect", W.collect(raw: W.pictures([W.picture(pictures[0], 90, 120), W.picture(pictures[1], 60, 80)], cover: cover)))
        await first.downloaded()
        let id = try #require(try first.rows("SELECT id FROM items").first?[0].integer)
        let library = first.library
        first.stop(keepLibrary: true)

        // 摆成 v0.4.535 以前的样子：方块封面是 1.webp（列表用它、有缩略图），两张图是 2.webp、3.webp，还没换过
        let folder = library.appending(path: WechatPictureTests.folder).appending(path: "图片")
        let stored = try Data(contentsOf: folder.appending(path: "1.webp"))
        try FileManager.default.moveItem(at: folder.appending(path: "2.webp"), to: folder.appending(path: "3.webp"))
        try FileManager.default.moveItem(at: folder.appending(path: "1.webp"), to: folder.appending(path: "2.webp"))
        try Data("方块封面".utf8).write(to: folder.appending(path: "1.webp"))
        let database = try SQLite(path: library.appending(path: "数据库").appending(path: CoreDatabase.fileName).path)
        try database.execute("UPDATE files SET name = '3.webp', listed = 0, thumbnail = 0 WHERE item_id = ? AND name = '2.webp'", [.integer(id)])
        try database.execute("UPDATE files SET name = '2.webp', listed = 0, thumbnail = 0 WHERE item_id = ? AND name = '1.webp'", [.integer(id)])
        try database.execute("""
            INSERT INTO files (item_id, name, url, kind, listed, thumbnail, state, updated_at)
            VALUES (?, '1.webp', ?, 'image', 1, 1, 'done', '2026-12-01T00:00:00Z')
            """, [.integer(id), .text(cover)])
        try database.execute("DELETE FROM settings WHERE key = 'wechat_note_covers'")

        let agent = try await TestAgent.start(library: library)
        defer { agent.stop() }
        try await PhoneInboxTests.waitUntil { try !agent.rows("SELECT 1 FROM settings WHERE key = 'wechat_note_covers'").isEmpty }
        // 换好以后才去补做缩略图：等它做出来（这时问「下完没有」，还没开始做也会当成没活）
        try await PhoneInboxTests.waitUntil { try !agent.rows("SELECT 1 FROM files WHERE url = '\(pictures[0])' AND thumbnail = 1").isEmpty }
        await agent.downloaded()
        #expect(try agent.rows("SELECT name, url, state FROM files ORDER BY name").map { $0.map(\.text) }
                == [["1.webp", pictures[0], "done"], ["2.webp", pictures[1], "done"]], "防：方块封面还记着、图对不上号")
        #expect(try agent.rows("SELECT listed, thumbnail FROM files WHERE name = '1.webp'").map { [$0[0].integer, $0[1].integer] } == [[1, 1]],
                "第一张图是列表那张、缩略图补做了")
        #expect(try Data(contentsOf: folder.appending(path: "1.webp")) == stored, "防：存好的图重新下载，或者方块封面占着 1.webp")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["1.webp", "2.webp"], "方块封面的文件删掉了")
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=wxnote&limit=10").data)
        #expect(page.items.first?.media.first.map { [$0.width, $0.height] } == [90, 120])
        #expect(try agent.contents(WechatPictureTests.folder).contains("![](图片/1.webp)"))
    }
}
