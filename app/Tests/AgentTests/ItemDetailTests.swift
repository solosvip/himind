import Foundation
import Shared
import Testing
@testable import Agent

// 打开一条时的详情（第 1 段第 10 张工单，Shared 的 ItemDetail）：从本地接口喂收件请求，再像外框那样来要详情和原尺寸图片。
@Suite struct ItemDetailTests {
    typealias T = FakeTweets

    @Test("一整个对话：第一条、推文串、评论按先后，作者自己的评论标出来，回复挂在被回复的下面")
    func conversation() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let quoted = T.tweet("50", handle: "carol", name: "Carol", text: "被引用的那条")
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [
            T.tweet("100", handle: "alice", name: "Alice", text: "第一条").setting(["quoted_status_result", "result"], quoted),
            T.tweet("101", handle: "alice", text: "@alice 推文串第二条", replyTo: "100"),
            T.tweet("102", handle: "bob", text: "@alice 别人的评论", replyTo: "100"),
            T.tweet("103", handle: "alice", text: "@bob 作者回别人", replyTo: "102"),
            T.tweet("104", handle: "alice", text: "@alice 作者在评论区补一句", replyTo: "101").setting(["legacy", "in_reply_to_status_id_str"], .string("999")),
        ]))
        let reply = try await agent.get("/v1/items/detail?id=1")
        #expect(reply.status == 200)
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: reply.data)
        #expect(detail.id == 1 && detail.source == "x" && detail.url == "https://x.com/alice/status/100")
        #expect(detail.root.text == "第一条" && detail.root.authorName == "Alice" && detail.root.authorHandle == "alice")
        #expect(detail.root.quote.map(\.text) == ["被引用的那条"] && detail.root.quote.first?.authorName == "Carol")
        // 回复开头 X 自动加的 @ 去掉（和 内容.md 一样）
        #expect(detail.thread.map(\.text) == ["推文串第二条"])
        // 防：作者在评论区回别人的也算推文串，或者别人的评论标成「作者补充」
        #expect(detail.comments.map(\.post.text) == ["别人的评论", "作者在评论区补一句"])
        #expect(detail.comments.map(\.byAuthor) == [false, true])
        #expect(detail.comments.first?.replies.map(\.post.text) == ["作者回别人"])
        #expect(detail.comments.first?.replies.first?.byAuthor == true)
        #expect(detail.root.publishedAt == ISO8601DateFormatter().date(from: "2026-10-22T08:00:00Z"))
    }

    @Test("图片编号和 内容.md 一样；下好的给窗口能读的地址，原尺寸、动图按视频回；视频是封面加去 X 上看的链接")
    func media() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let quoted = ListFixtures.tweet("50", handle: "carol", media: [ListFixtures.photo(images.url("/photo/300x200.jpg"), width: 300, height: 200)])
        let root = ListFixtures.tweet("100", avatar: images.url("/photo/200x200.jpg"), media: [
            ListFixtures.photo(images.url("/photo/1200x800.jpg"), width: 1200, height: 800),
            ListFixtures.gif(images.url("/clip.mp4"), width: 64, height: 48),
        ]).setting(["quoted_status_result", "result"], quoted)
        let video = T.tweet("101", handle: "tester", text: "@tester 带视频的推文串", replyTo: "100", media: .video)
            .setting(["legacy", "extended_entities", "media"], .array([.object([
                "type": .string("video"), "expanded_url": .string("https://x.com/tester/status/101/video/1"),
                "media_url_https": .string(images.url("/photo/640x360.jpg")),
            ])]))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [root, video]))
        await agent.downloaded()
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data)
        let folderPath = try #require(try agent.rows("SELECT folder FROM items WHERE id = 1").first?.first?.text)
        let contents = try agent.contents(folderPath)
        #expect(contents.contains("![](图片/1.webp)") && contents.contains("![动图](图片/2.mp4)") && contents.contains("![](图片/3.webp)"))
        #expect(detail.root.media.map(\.kind) == [.image, .clip])
        #expect(detail.root.media.map(\.state) == [.done, .done])
        #expect(detail.root.media.map(\.file) == ["1.webp", "2.mp4"], "防：点开搜索结果时认不出命中的是哪一张（搜索第 07 张）")
        #expect(detail.root.media.first?.width == 1200 && detail.root.media.first?.height == 800)
        let photo = try #require(detail.root.media.first?.src)
        let clip = try #require(detail.root.media.last?.src)
        #expect(photo.hasPrefix("himind://files/item/1/1.webp?v=") && clip.hasPrefix("himind://files/item/1/2.mp4?v="))
        #expect(detail.root.quote.first?.media.first?.src?.hasPrefix("himind://files/item/1/3.webp?v=") == true)
        #expect(detail.root.avatar?.hasPrefix("himind://files/avatar/x/u-tester?v=") == true)
        let poster = try #require(detail.thread.first?.media.first)
        #expect(poster.kind == .video && poster.link == "https://x.com/tester/status/101/video/1")
        #expect(poster.src?.hasPrefix("himind://files/item/1/4.webp?v=") == true)

        let folder = agent.library.appending(path: folderPath).appending(path: "图片")
        let (bytes, response) = try await TestHTTP.session.data(from: try Self.http(photo, port: agent.agent.port))
        let http = try #require(response as? HTTPURLResponse)
        #expect(http.statusCode == 200 && http.mimeType == "image/webp")
        #expect(http.value(forHTTPHeaderField: "Cache-Control")?.contains("immutable") == true)
        #expect(bytes == (try Data(contentsOf: folder.appending(path: "1.webp"))))
        let (clipBytes, clipResponse) = try await TestHTTP.session.data(from: try Self.http(clip, port: agent.agent.port))
        #expect((clipResponse as? HTTPURLResponse)?.mimeType == "video/mp4")
        // 拆开比（待定第 02 张：这一句偶发没过、只印 not evaluated）：读不到硬盘上的就印出文件夹里有什么；对不上印两边多长、开头几个字节
        let onDisk: Data
        do {
            onDisk = try Data(contentsOf: folder.appending(path: "2.mp4"))
        } catch {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            Issue.record("读不到硬盘上的 2.mp4：\(error)；图片文件夹里有：\(names.sorted())")
            return
        }
        #expect(clipBytes == onDisk, "接口回的 \(clipBytes.count) 字节（开头 \(Array(clipBytes.prefix(12)))），硬盘上 \(onDisk.count) 字节（开头 \(Array(onDisk.prefix(12)))）")
    }

    @Test("图还没下好、没下成：不给地址，写状态和原因；旧版本的地址不冒充新图")
    func notYetDownloaded() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        images.hold("/photo/1200x800.jpg")
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [ListFixtures.tweet("100", media: [
            ListFixtures.photo(images.url("/photo/1200x800.jpg"), width: 1200, height: 800),
        ])]))
        let pending = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data)
        #expect(pending.root.media.first?.state == .pending && pending.root.media.first?.src == nil)
        #expect(try await agent.get("/v1/files/item/1/1.webp").status == 404)
        try agent.sql("UPDATE files SET state = 'failed', error = '原图已被删除' WHERE item_id = 1")
        let failed = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data)
        #expect(failed.root.media.first?.state == .failed && failed.root.media.first?.error == "原图已被删除" && failed.root.media.first?.src == nil)
        images.release("/photo/1200x800.jpg")
    }

    @Test("没有这一条、只存了链接、参数写错、插件来要：都要不到")
    func refusals() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100")]))
        #expect(try await agent.get("/v1/items/detail?id=9").status == 404)
        for bad in ["", "?id=abc", "?id=0", "?id=-1"] {
            #expect(try await agent.get("/v1/items/detail\(bad)").status == 400, "\(bad)")
        }
        // 防：插件（或冒充插件的网页脚本）读到用户存过的全文和评论
        #expect(try await agent.get("/v1/items/detail?id=1", origin: TestAgent.pluginOrigin).status == 403)
        try agent.sql("UPDATE items SET needs_completion = 1 WHERE id = 1")
        #expect(try await agent.get("/v1/items/detail?id=1").status == 404)
    }

    @Test("原尺寸图片的地址只认 图片/ 里编了号的文件，不能拿来读别的")
    func originalAddresses() {
        #expect(ListImage(path: "/item/1/2.webp")?.target == .original(item: 1, name: "2.webp"))
        #expect(ListImage(path: "/item/1/2.mp4")?.contentType == "video/mp4")
        #expect(ListImage(path: "/item/1/2.webp")?.contentType == "image/webp")
        #expect(ListImage(path: "/item/1/2.svg")?.contentType == "image/svg+xml" && ListImage(path: "/thumb/1/2.svg") == nil)
        for bad in ["/item/1/../内容.md", "/item/1/内容.md", "/item/0/1.webp", "/item/1/0.webp", "/item/1/.原始数据.json", "/item/x/1.webp",
                    "/item/1/1.jpg", "/item/1/1.mp4/2", "/thumb/1/1.mp4"] {
            #expect(ListImage(path: bad) == nil, "\(bad)")
        }
    }

    private static func http(_ value: String, port: UInt16) throws -> URL {
        var parts = try #require(URLComponents(string: value))
        parts.scheme = "http"
        parts.host = "127.0.0.1"
        parts.port = Int(port)
        parts.path = "/v1/files" + parts.path
        return try #require(parts.url)
    }
}
