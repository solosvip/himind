import Foundation
import Shared
import Testing
@testable import Agent

// Reddit 的动图帖（Reddit这条线第 08 张）：照推文的动图（X 的 animated_gif），存页面上放的那段 mp4（preview.redd.it 把 gif 转好的）。
// 地址带签名，收下就下，不管设置「下载媒体」Reddit 那一行勾没勾。mp4 从检查自己的假图片服务取（FakeReddit.sources），不连 Reddit。
// 防：动图帖存下来只有标题；跟着设置不下、过些天地址失效就看不了；列表没有缩略图；详情里不动（当成图片）。
@Suite struct RedditGifTests {
    typealias F = FakeReddit

    @Test("动图帖：没勾「下载媒体」也下那段 mp4；内容.md 写「![动图](图片/1.mp4)」；详情、列表的缩略图都是本机那一段（kind clip，左下角写 GIF）")
    func savesClip() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false, sources: F.sources(imageHost: images.url("/")))
        defer { agent.stop() }
        let clip: JSONValue = .object([
            "url": .string(RedditPost.previewHost + "clip.mp4"), "poster": .string(RedditPost.previewHost + "photo/640x360.jpg"),
            "width": .int(640), "height": .int(360),
        ])
        let post = F.post(body: "", extra: ["type": .string("gif"), "clip": clip])
        #expect(try await agent.post("/v1/collect", F.collect(raw: F.raw(post: post))).status == 200)
        await agent.downloaded()
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        #expect(images.requests("/clip.mp4") == 1, "没勾「下载媒体」也下")
        let files = try agent.rows("SELECT name || ' ' || kind || ' ' || state FROM files WHERE item_id = \(id)").compactMap { $0[0].text }
        #expect(files == ["1.mp4 clip done"])
        let text = try agent.contents(RedditCollectTests.folder)
        #expect(text.contains("# A made-up post about small models\n\n![动图](图片/1.mp4)\n"), "\(text)")
        #expect(!text.contains("127.0.0.1"), "内容.md 指本地")

        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=\(id)").data)
        let medium = try #require(detail.root.media.first)
        #expect(detail.root.media.count == 1 && medium.kind == .clip && medium.state == .done && medium.file == "1.mp4")
        #expect(medium.src?.hasPrefix("himind://files/item/\(id)/1.mp4") == true && [medium.width, medium.height] == [640, 360])
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=reddit&limit=10").data)
        let row = try #require(page.items.first)
        #expect(row.media.map(\.kind) == [.clip] && row.media.map { [$0.width, $0.height] } == [[640, 360]])
    }

    @Test("动图帖还没下好：详情先放页面上那段（在线），不画空框")
    func playsRemoteFirst() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        images.hold("/clip.mp4")
        let agent = try await TestAgent.start(downloadMedia: false, sources: F.sources(imageHost: images.url("/")))
        defer {
            images.release("/clip.mp4")
            agent.stop()
        }
        let clip: JSONValue = .object(["url": .string(RedditPost.previewHost + "clip.mp4"), "width": .int(640), "height": .int(360)])
        #expect(try await agent.post("/v1/collect", F.collect(raw: F.raw(post: F.post(body: "", extra: ["type": .string("gif"), "clip": clip])))).status == 200)
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=\(id)").data)
        let medium = try #require(detail.root.media.first)
        #expect(medium.kind == .clip && medium.src == images.url("/clip.mp4") && medium.state != .done)
    }
}
