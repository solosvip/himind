import Foundation
import Shared
import Testing
@testable import Agent

// 下不下收藏里的图片（媒体下载第 01 张，规格 .scratch/媒体下载/spec.md）：设置「下载媒体」的总开关 × 来源勾没勾，各存一条带图的推文，
// 看资料库里有没有图片文件、内容.md 写本地还是原地址、详情和列表给窗口的地址；头像是固定资源，不管开关一律下。
// 新资料库、升级上来的资料库各是什么默认；原网站说没有了的怎么记；关掉时还在排队的怎么办。
@Suite struct MediaDownloadTests {
    struct Combo: Sendable, CustomTestStringConvertible {
        let enabled: Bool
        let ticked: Bool
        var downloads: Bool { enabled && ticked }
        var testDescription: String { "总开关\(enabled ? "开" : "关")、X \(ticked ? "勾着" : "没勾")" }
    }

    @Test("总开关 × X 勾没勾：都成才下图；不下的只记原地址，内容.md、详情、列表都给原地址；头像都下", arguments: [
        Combo(enabled: true, ticked: true), Combo(enabled: true, ticked: false), Combo(enabled: false, ticked: true), Combo(enabled: false, ticked: false),
    ]) func combinations(_ combo: Combo) async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        #expect(try await put(agent, enabled: combo.enabled, sources: combo.ticked ? ["x"] : []).status == 200)
        let photo = images.url("/photo/1200x800.jpg")
        let tweet = ListFixtures.tweet("100", avatar: images.url("/photo/200x200.jpg"), media: [ListFixtures.photo(photo, width: 1200, height: 800)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()

        let folder = try #require(try agent.items().first?["folder"]?.text)
        let file = agent.library.appending(path: folder).appending(path: "图片/1.webp")
        let text = try agent.contents(folder)
        let medium = try #require(try await detail(agent).root.media.first)
        let listed = try #require(try await agent.get("/v1/items").body["items"].array?.first?["media"].array?.first)
        if combo.downloads {
            #expect(FileManager.default.fileExists(atPath: file.path))
            #expect(text.contains("](图片/1.webp)"))
            #expect(medium.state == .done && medium.src?.hasPrefix("himind://files/item/1/1.webp?v=") == true)
            #expect(listed["thumb"].string?.hasPrefix("himind://files/thumb/1/1.webp?v=") == true)
        } else {
            // 防：关着还偷偷下了、占了空间；内容.md 指向一张不存在的本地图
            #expect(!FileManager.default.fileExists(atPath: file.path))
            #expect(images.requests("/photo/1200x800.jpg") == 0)
            #expect(text.contains("](\(photo))") && !text.contains("图片/1.webp"))
            #expect(try agent.rows("SELECT state FROM files") == [[.text("remote")]])
            #expect(medium.state == .remote && medium.src == photo)
            #expect(listed["thumb"].string == photo && listed["gone"] == .null)
        }
        // 防：关了下载，列表里人人都成了单字头像
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: "收藏/X/.头像/u-tester.webp").path))
    }

    @Test("没有这项设置：新资料库是关、能下的都勾着；下过图的资料库升级上来是开、只勾 X、Instagram 和 GitHub 的图片；改了写进核心库，重开还在") func defaults() async throws {
        let fresh = try await TestAgent.start(downloadMedia: false)
        defer { fresh.stop() }
        let first = try await fresh.get(SettingsAPI.settings).body
        #expect(first["media_download"] == .object(["enabled": .bool(false),
                                                     "images": .array(["x", "wechat", "wxnote", "xhs", "reddit", "bili", "ins", "web", "github"]
                                                        .map(JSONValue.string)),
                                                     "videos": .array(["x", "wechat", "xhs", "douyin", "reddit", "bili", "ins"].map(JSONValue.string))]))
        // 公众号的图片能下（公众号这条线第 04 张），视频也能下（第 23 张）；小绿书只下图片（第 19 张）；小红书的图片（小红书这条线第 03 张）、
        // 视频笔记的视频（第 06 张）都能下；抖音的视频能下（抖音这条线第 03 张），图文作品还不能；Reddit 的图（Reddit这条线第 03 张）、视频（第 04 张）都能下；
        // YouTube 的视频不下、在线放（YouTube这条线第 05 张），列着写明；哔哩哔哩图文的图（哔哩哔哩这条线第 05 张）、视频（第 06 张）都能下
        // 普通网页正文的图能下（网页这条线第 02 张），GitHub 说明书里的图也能（GitHub这条线第 02 张）；Instagram 的图和视频都能下（Instagram这条线第 02 张）
        #expect(first["media_sources"].array?.map { $0["id"].string }
                == ["x", "wechat", "wxnote", "xhs", "douyin", "reddit", "youtube", "bili", "ins", "web", "github"])
        #expect(first["media_sources"].array?.map { $0["images"] }
                == [true, true, true, true, false, true, false, true, true, true, true].map(JSONValue.bool),
                "图片下不了的列着、勾不了")
        #expect(first["media_sources"].array?.map { $0["videos"] }
                == [true, true, false, true, true, true, false, true, true, false, false].map(JSONValue.bool))
        #expect(first["media_sources"].array?.map { $0["online"] }
                == [.null, .null, .null, .null, .null, .null, .bool(true), .null, .null, .null, .null], "防：只有在线放的写 online，别的来源的消息不多一项")

        // 升级上来的：下过图，还没有这一项（升级前一直都下）→ 照旧开着、只勾 X，和默认就勾着的 Instagram（Instagram这条线第 04 张）、GitHub（GitHub这条线第 18 张）
        let upgraded = try await TestAgent.start()
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let tweet = ListFixtures.tweet("100", media: [ListFixtures.photo(images.url("/photo/100x100.jpg"), width: 100, height: 100)])
        _ = try await upgraded.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await upgraded.downloaded()
        try upgraded.sql("DELETE FROM settings WHERE key = 'media_download'")
        upgraded.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: upgraded.library)
        defer { again.stop() }
        let both = JSONValue.array([.string("x"), .string("ins")])
        #expect(try await again.get(SettingsAPI.settings).body["media_download"] == .object([
            "enabled": .bool(true), "images": .array(["x", "ins", "github"].map(JSONValue.string)), "videos": both]))

        // 改了马上写进核心库，重开还在
        #expect(try await put(again, enabled: false, sources: ["x"]).status == 200)
        #expect(try again.rows("SELECT value FROM settings WHERE key = 'media_download'").first?[0].text?.contains("false") == true)
        again.stop(keepLibrary: true)
        let reopened = try await TestAgent.start(library: again.library)
        defer { reopened.stop() }
        #expect(try await reopened.get(SettingsAPI.settings).body["media_download"] == .object(["enabled": .bool(false), "images": .array([.string("x")]), "videos": .array([.string("x")])]))
    }

    @Test("原网站说没有了（404）：记成拿不到、重开也不再试，内容.md 写原地址，详情和列表画替换图；无法连接网络照旧算没下成") func gone() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        let missing = images.url("/missing.jpg")
        let tweet = ListFixtures.tweet("100", avatar: images.url("/missing-avatar.jpg"), media: [ListFixtures.photo(missing, width: 640, height: 480),
                                                      ListFixtures.photo("http://127.0.0.1:9/offline.jpg", width: 640, height: 480)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        #expect(try agent.rows("SELECT name, state, error FROM files ORDER BY name") == [
            [.text("1.webp"), .text("gone"), .text("原网站上已没有此文件（404），原内容可能已被删除")],
            [.text("2.webp"), .text("failed"), .text("无法连接网络")],
        ])
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let text = try agent.contents(folder)
        // 防：内容.md 指向一张永远不会有的本地图；没下成的还会再试，照旧写本地
        #expect(text.contains("](\(missing))") && text.contains("](图片/2.webp)"))
        let media = try await detail(agent).root.media
        #expect(media.map(\.state) == [.gone, .failed])
        #expect(media[0].src == nil)
        let listed = try #require(try await agent.get("/v1/items").body["items"].array?.first?["media"].array)
        #expect(listed.map { $0["gone"] } == [.bool(true), .null])
        #expect(listed.map { $0["thumb"] } == [.null, .null])
        // 头像也是：原网站说没有了就不再要，不算「没下成」
        #expect(try agent.rows("SELECT state FROM avatars") == [[.text("gone")]])

        // 重开后台：没下成的再试，拿不到的不再要（防：每次开机都去敲一遍已经删了的图）
        agent.stop(keepLibrary: true)
        try agent.sql("UPDATE files SET error = '重开前' WHERE name = '2.webp'")
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        // 重开时没下成的在后台再试一次（不等就去看，会看到它还在排队）：等它又说「网连不上」，拿不到的那张同一批里要是重排了也早要过了
        let retried: [[SQLite.Value]] = [[.text("failed"), .text("无法连接网络")]]
        for _ in Patience() {
            guard try again.rows("SELECT state, error FROM files WHERE name = '2.webp'") != retried else { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        await again.downloaded()
        #expect(try again.rows("SELECT state, error FROM files WHERE name = '2.webp'") == retried)
        #expect(images.requests("/missing.jpg") == 1 && images.requests("/missing-avatar.jpg") == 1)
        #expect(try again.rows("SELECT state FROM files ORDER BY name") == [[.text("gone")], [.text("failed")]])
    }

    @Test("只记地址的一直只记地址：开了下载以后删评论、重新抓取都不让它马上去下，新出现的才照设置下（规格故事 34，补下以前的是第 02 张）")
    func remoteStays() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let old = images.url("/photo/1200x800.jpg"), later = images.url("/photo/800x600.jpg")
        let root = ListFixtures.tweet("100", media: [ListFixtures.photo(old, width: 1200, height: 800)])
        let comment = FakeTweets.tweet("101", handle: "bob", conversation: "100", replyTo: "100")
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [root, comment]))
        await agent.downloaded()
        #expect(try await put(agent, enabled: true, sources: ["x"]).status == 200)

        // 删评论要照新的名单重记图片：只记地址的那张不动（防：一删评论，导进来的图就一口气去下）
        let deleted = try await agent.send("POST", CommentAPI.delete, body: Data(#"{"id": 1, "comments": ["101"]}"#.utf8), origin: nil)
        #expect(deleted.status == 200 && deleted.body["deleted"] == .array([.string("101")]))
        await agent.downloaded()
        #expect(try agent.rows("SELECT name, state FROM files ORDER BY name") == [[.text("1.webp"), .text("remote")]])

        // 重新抓取，多了一条带图的评论：旧的那张照旧只记地址，新的那张照设置马上下
        let reply = FakeTweets.tweet("102", handle: "carol", conversation: "100", replyTo: "100").setting(["legacy", "extended_entities", "media"],
                                                                                   .array([ListFixtures.photo(later, width: 800, height: 600)]))
        #expect(try await agent.post("/v1/collect", FakeTweets.collect("refresh", root: "100", [root, comment, reply])).body["status"] == .string("updated"))
        await agent.downloaded()
        #expect(try agent.rows("SELECT name, state FROM files ORDER BY name") == [[.text("1.webp"), .text("remote")], [.text("2.webp"), .text("done")]])
        #expect(images.requests("/photo/1200x800.jpg") == 0 && images.requests("/photo/800x600.jpg") == 1)
        let text = try agent.contents(try #require(try agent.items().first?["folder"]?.text))
        #expect(text.contains("](\(old))") && text.contains("](图片/2.webp)"))
    }

    @Test("关掉下载：还在排队的不下了、改成只记地址，内容.md 改写原地址；已经下好的不动") func stopsQueued() async throws {
        let root = TestTemp.root.appending(path: "himind-media-stop-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try Library(root: root)  // 没有下载工人：存下的都还在排队
        try await library.setMediaDownload(.init(enabled: true, sources: ["x"]))
        let tweet = ListFixtures.tweet("100", media: [ListFixtures.photo("https://images.example/one.jpg", width: 100, height: 100),
                                                      ListFixtures.photo("https://images.example/two.jpg", width: 100, height: 100)])
        _ = try await library.collect(FakeTweets.capture(FakeTweets.collect(root: "100", [tweet])))
        let first = try #require(try await library.pendingDownloads(limit: 10, skipping: []).first { $0.url.hasSuffix("one.jpg") })
        try await library.store(first, file: Data([1, 2]), thumbnail: nil, quality: 80)

        try await library.setMediaDownload(.init(enabled: false, sources: ["x"]))
        #expect(try await library.pendingDownloads(limit: 10, skipping: []).filter { $0.url.hasPrefix("https://images.example/") }.isEmpty)
        let folder = try #require(try await library.detail(1)).file
        let text = try String(contentsOf: URL(filePath: folder), encoding: .utf8)
        #expect(text.contains("](图片/1.webp)"), "已经下好的不动")
        #expect(text.contains("](https://images.example/two.jpg)") && !text.contains("图片/2.webp"))
        #expect(try await library.detail(1)?.root.media.map(\.state) == [.done, .remote])
    }

    // MARK: - 小工具

    func put(_ agent: TestAgent, enabled: Bool, sources: [String]) async throws -> TestAgent.Reply {
        let body = try JSONValue.object(["media_download": .object(["enabled": .bool(enabled), "images": .array(sources.map(JSONValue.string)), "videos": .array(sources.map(JSONValue.string))])]).encoded()
        return try await agent.send("PUT", SettingsAPI.settings, body: body, origin: nil)
    }

    func detail(_ agent: TestAgent) async throws -> ItemDetail.Detail {
        try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
    }
}
