import Foundation
import Shared
import Testing
@testable import Agent

// Reddit 帖子的图（Reddit这条线第 03 张）：照设置「下载媒体」Reddit 那一行下到资料库，没勾的只记原图地址、看的时候在线取；
// 单独下一张、删掉已下载的和推文、小红书一样。原图从检查自己的假图片服务取（FakeReddit.sources），不连 Reddit。
// 防：勾了不下、没勾偷偷下；内容.md、详情指一张不在的本地图；列表没有缩略图；删了的重新抓取又下回来。
@Suite struct RedditImageTests {
    typealias F = FakeReddit
    static let paths = ["photo/1600x900.jpg", "photo/900x1200.png"]
    static let folder = RedditCollectTests.folder

    private static func start(_ images: FakeImageServer) async throws -> TestAgent {
        try await TestAgent.start(downloadMedia: false, sources: F.sources(imageHost: images.url("/")))
    }

    /// 存一篇两张图的帖子（第一张带说明）
    private static func save(_ agent: TestAgent, _ action: String = "save") async throws -> Int64 {
        let gallery = [F.image(paths[0], width: 1600, height: 900, caption: "The [first] one"), F.image(paths[1], width: 900, height: 1200)]
        let post = F.post(extra: ["type": .string("gallery"), "images": .array(gallery)])
        #expect(try await agent.post("/v1/collect", F.collect(action, raw: F.raw(post: post))).status == 200)
        await agent.downloaded()
        return try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    @Test("勾着 Reddit 的图片：存的时候下到资料库；内容.md 里图在标题和原帖之间、指本机；详情、列表的缩略图都是本机那一份")
    func downloads() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await Self.start(images)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.reddit.id]))
        let id = try await Self.save(agent)
        #expect(Self.paths.map { images.requests("/" + $0) } == [1, 1])
        #expect(try files(agent, id) == ["1.webp done", "2.webp done"])
        let text = try agent.contents(Self.folder)
        #expect(text.contains("# A made-up post about small models\n\n![The \\[first\\] one](图片/1.webp)\n![](图片/2.webp)\n\nSmall models are"), "\(text)")
        #expect(!text.contains("127.0.0.1"), "内容.md 指本地")
        let media = try await detailMedia(agent, id)
        #expect(media.map(\.src) == ["himind://files/item/\(id)/1.webp", "himind://files/item/\(id)/2.webp"])
        #expect(media.map(\.state) == [.done, .done] && media.map(\.file) == ["1.webp", "2.webp"])
        #expect(media.map { [$0.width, $0.height] } == [[1600, 900], [900, 1200]])

        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=reddit&limit=10").data)
        let row = try #require(page.items.first)
        #expect(row.media.map { [$0.width, $0.height] } == [[1600, 900]] && row.noteCount == nil, "列表一张缩略图，照文章那一行画")
        let list = try #require(String(data: try await agent.get("/v1/items?source=reddit&limit=10").data, encoding: .utf8))
        #expect(!list.contains(images.url("/photo/")), "缩略图也是本机那一份：\(list)")
    }

    @Test("没勾：只记原图地址、不去取，详情和内容.md 照原图地址；单独下一张以后在本机；删掉已下载的改回原图地址，重新抓取也不自己下回来")
    func onDemand() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await Self.start(images)
        defer { agent.stop() }
        let id = try await Self.save(agent)
        let originals = Self.paths.map { images.url("/" + $0) }
        #expect(Self.paths.map { images.requests("/" + $0) } == [0, 0], "没勾不去取")
        #expect(try files(agent, id) == ["1.webp remote", "2.webp remote"])
        #expect(try agent.contents(Self.folder).contains("![The \\[first\\] one](\(originals[0]))\n![](\(originals[1]))"))
        var media = try await detailMedia(agent, id)
        #expect(media.map(\.src) == originals && media.map(\.state) == [.remote, .remote])

        #expect(try await post(agent, MediaAPI.download, id, file: "2.webp").status == 200)
        await agent.downloaded()
        #expect(try files(agent, id) == ["1.webp remote", "2.webp done"])
        #expect(try agent.contents(Self.folder).contains("](\(originals[0]))\n![](图片/2.webp)"))
        media = try await detailMedia(agent, id)
        #expect(media.map(\.src) == [originals[0], "himind://files/item/\(id)/2.webp"])

        _ = try await post(agent, MediaAPI.remove, id)
        #expect(try files(agent, id) == ["1.webp remote", "2.webp remote"])
        #expect(try agent.contents(Self.folder).contains("](\(originals[0]))\n![](\(originals[1]))"), "内容.md 指回原图地址")
        _ = try await Self.save(agent, "refresh")
        #expect(try files(agent, id) == ["1.webp remote", "2.webp remote"], "防：删了的，重新抓取又自己下回来")
        #expect(Self.paths.map { images.requests("/" + $0) } == [0, 1])
    }

    @Test("原图地址只认 https；i.redd.it 的检查里换成假图片服务，别的网站的照原样")
    func imageAddresses() throws {
        let raw = F.raw(post: F.post(extra: ["images": .array([
            F.image("a.png", width: 10, height: 10),
            .object(["url": .string("http://i.redd.it/b.png")]),
            .object(["url": .string("https://example.com/c.png"), "caption": .string("  spaced  ")]),
        ])]))
        #expect(try RedditPost(raw).images.map(\.url) == ["https://i.redd.it/a.png", "https://example.com/c.png"])
        let local = try RedditPost(raw, imageHost: "http://127.0.0.1:9/")
        #expect(local.images.map(\.url) == ["http://127.0.0.1:9/a.png", "https://example.com/c.png"] && local.images[1].caption == "spaced")
    }

    // MARK: - 小工具

    /// 「1.webp done」：文件名、状态
    private func files(_ agent: TestAgent, _ item: Int64) throws -> [String] {
        try agent.rows("SELECT name || ' ' || state FROM files WHERE item_id = \(item) ORDER BY CAST(name AS INTEGER)").compactMap { $0[0].text }
    }

    /// 详情里帖子的图（本机那一份去掉后面防缓存的版本号）
    private func detailMedia(_ agent: TestAgent, _ id: Int64) async throws -> [ItemDetail.Medium] {
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=\(id)").data)
        return detail.root.media.map { medium in
            var one = medium
            one.src = medium.src?.split(separator: "?").first.map(String.init)
            return one
        }
    }

    private func post(_ agent: TestAgent, _ path: String, _ id: Int64, file: String? = nil) async throws -> TestAgent.Reply {
        let body = "{\"ids\": [\(id)]\(file.map { ", \"file\": \"\($0)\"" } ?? "")}"
        return try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }
}
