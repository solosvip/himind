import Foundation
import Shared
import Testing
@testable import Agent

// 视频下载（媒体下载第 03 张，规格 .scratch/媒体下载/spec.md 用户故事 41～47）：存一条带视频的推文（假图片服务回假的 MP4，内容写着它是哪一档），
// 看下的是哪一档、存在哪、内容.md 和详情怎么写；详情里另挑一档以后只留一份、再存一次也不改回去；窗口按段读；补下载、删掉已下载的都算视频；
// 以前存的收藏开后台时补记视频（只记地址，图片编号跟着挪）。
// 另挑的那档下好以前原来那份照旧：下着自动那档时另挑、另挑的没下成、下着时插件又抓了一遍，各看一遍。
@Suite struct VideoDownloadTests {
    static let paths = ["/vid/320x180/a.mp4", "/vid/640x360/a.mp4", "/vid/1280x720/a.mp4", "/vid/1920x1080/a.mp4"]
    static let rates: [Int64] = [256_000, 832_000, 2_176_000, 10_368_000]

    static func tweet(_ images: FakeImageServer, id: String = "100", paths: [String] = paths, extra: [JSONValue] = []) -> JSONValue {
        let variants = zip(paths, rates).map { (url: images.url($0), bitrate: $1) }
        return ListFixtures.tweet(id, media: [ListFixtures.video(poster: images.url("/photo/1280x720.jpg"), variants: variants)] + extra)
    }

    @Test("挑最接近 720p 的那档：竖着的按短边，一样近取小的，读不出大小的不挑")
    func picks() throws {
        func preferred(_ urls: [String]) -> String? {
            XMedia(entity: ListFixtures.video(poster: "https://pbs.twimg.com/p.jpg", variants: urls.map { ($0, 1000) }))?.preferred?.url
        }
        let x = "https://video.twimg.com/ext_tw_video/1/pu/vid/avc1/"
        #expect(preferred([x + "640x360/a.mp4", x + "1280x720/a.mp4", x + "1920x1080/a.mp4"]) == x + "1280x720/a.mp4")
        #expect(preferred([x + "320x568/a.mp4", x + "480x852/a.mp4", x + "720x1280/a.mp4"]) == x + "720x1280/a.mp4")
        // 离 720 一样近（360 和 1080）：取小的
        #expect(preferred([x + "1920x1080/a.mp4", x + "640x360/a.mp4"]) == x + "640x360/a.mp4")
        #expect(preferred([x + "nosize.mp4", x + "480x270/a.mp4"]) == x + "480x270/a.mp4")
        let media = try #require(XMedia(entity: ListFixtures.video(poster: "p", variants: [(x + "1280x720/a.mp4", 2_176_000)], milliseconds: 60_000)))
        // 720p 每分钟约 17MB（推特这条线第 08 张）
        #expect(media.variants.first?.bytes(duration: media.duration) == 16_320_000)
    }

    @Test("开着 X：下的是最接近 720p 的那档，存在 视频/，内容.md 指向它；视频不进列表、不做缩略图，列表画它的封面")
    func downloadsPreferred() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await agent.downloaded()

        let folder = try #require(try agent.items().first?["folder"]?.text)
        let item = agent.library.appending(path: folder)
        #expect(try Data(contentsOf: item.appending(path: "视频/2.mp4")) == FakeImageServer.fakeVideo("/vid/1280x720/a.mp4"))
        #expect(Self.paths.filter { images.requests($0) > 0 } == ["/vid/1280x720/a.mp4"])
        #expect(try agent.contents(folder).contains("![视频封面](图片/1.webp)\n![视频](视频/2.mp4)\n[视频（在 X 上看）](https://x.com/tester/status/100/video/1)"))
        #expect(try agent.rows("SELECT kind, state, estimate, listed FROM files WHERE name = '2.mp4'")
            == [[.text("video"), .text("done"), .integer(2_720_000), .integer(0)]])
        let listed = try #require(try await agent.get("/v1/items").body["items"].array?.first?["media"].array)
        #expect(listed.map { $0["kind"].string } == ["video"])

        let video = try #require(try await detailVideo(agent))
        #expect(video.file == "2.mp4" && video.state == .done && video.lines == 720)
        #expect(video.src?.hasPrefix("himind://files/item/1/2.mp4?v=") == true)
        #expect(video.qualities.map(\.lines) == [180, 360, 720, 1080])
        #expect(video.qualities.map(\.bytes) == [320_000, 1_040_000, 2_720_000, 12_960_000])
        // 换清晰度在线放（待定第 26 张）：每一档都带着原网站的地址
        #expect(video.qualities.map(\.src) == Self.paths.map { images.url($0) })
    }

    @Test("关着下载：视频只记原地址，内容.md 和详情给原网站那档（在线放）；X 的视频能勾")
    func remoteWhenOff() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await agent.downloaded()

        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: folder).appending(path: "视频").path))
        #expect(Self.paths.allSatisfy { images.requests($0) == 0 })
        #expect(try agent.contents(folder).contains("![视频](\(images.url("/vid/1280x720/a.mp4")))"))
        let video = try #require(try await detailVideo(agent))
        #expect(video.state == .remote && video.src == images.url("/vid/1280x720/a.mp4") && video.lines == 720)
        let settings = try WindowAPI.decoder.decode(SettingsAPI.Settings.self, from: try await agent.get(SettingsAPI.settings).data)
        #expect(settings.mediaSources.first { $0.id == "x" } == SettingsAPI.MediaSource(id: "x", images: true, videos: true))
    }

    @Test("另下一档：关着下载也下，下好换掉原来那份（视频/ 里只有一个）；再存一次这条不改回 720p、不重下")
    func choosesAnother() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await agent.downloaded()

        let asked = try await choose(agent, lines: 1080)
        #expect(asked.status == 200, "\(asked.body)")
        let pending = try WindowAPI.decoder.decode(ItemDetail.Medium.Video.self, from: asked.data)
        #expect(pending.lines == 1080 && [.pending, .done].contains(pending.state))
        await agent.downloaded()

        let folder = try #require(try agent.items().first?["folder"]?.text)
        let videos = agent.library.appending(path: folder).appending(path: "视频")
        #expect(try FileManager.default.contentsOfDirectory(atPath: videos.path) == ["2.mp4"])
        #expect(try Data(contentsOf: videos.appending(path: "2.mp4")) == FakeImageServer.fakeVideo("/vid/1920x1080/a.mp4"))
        #expect(try agent.contents(folder).contains("![视频](视频/2.mp4)"))
        let done = try #require(try await detailVideo(agent))
        #expect(done.state == .done && done.lines == 1080)

        // 插件重新抓取（这条照新收到的重记一遍）：还是 1080p 那份，不去下 720p
        #expect(try await agent.post("/v1/collect", FakeTweets.collect("refresh", root: "100", [Self.tweet(images)])).status == 200)
        await agent.downloaded()
        #expect(images.requests("/vid/1280x720/a.mp4") == 0 && images.requests("/vid/1920x1080/a.mp4") == 1)
        #expect(try Data(contentsOf: videos.appending(path: "2.mp4")) == FakeImageServer.fakeVideo("/vid/1920x1080/a.mp4"))
        #expect(try await detailVideo(agent)?.lines == 1080)

        // 再挑回 720p：换回去，还是一份
        #expect(try await choose(agent, lines: 720).status == 200)
        await agent.downloaded()
        #expect(try FileManager.default.contentsOfDirectory(atPath: videos.path) == ["2.mp4"])
        #expect(try Data(contentsOf: videos.appending(path: "2.mp4")) == FakeImageServer.fakeVideo("/vid/1280x720/a.mp4"))
    }

    @Test("下着自动那档（720p）时另挑 1080p：720p 下好不算数，最后存的、记的都是 1080p（防：菜单在 1080p 打勾，文件其实是 720p）")
    func choosesWhileDownloading() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        images.hold("/vid/1280x720/a.mp4")
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        try await until { images.requests("/vid/1280x720/a.mp4") == 1 }
        #expect(try await choose(agent, lines: 1080).status == 200)
        images.release("/vid/1280x720/a.mp4")
        await agent.downloaded()

        let folder = try #require(try agent.items().first?["folder"]?.text)
        let videos = agent.library.appending(path: folder).appending(path: "视频")
        #expect(try FileManager.default.contentsOfDirectory(atPath: videos.path) == ["2.mp4"])
        #expect(try Data(contentsOf: videos.appending(path: "2.mp4")) == FakeImageServer.fakeVideo("/vid/1920x1080/a.mp4"))
        let video = try #require(try await detailVideo(agent))
        #expect(video.state == .done && video.lines == 1080 && video.error == nil)
    }

    @Test("存好 720p 以后另挑的那档原网站说没有了：写清没下成，照旧放本机那份、内容.md 照旧指向它；挑回 720p 那句就没了")
    func keepsStoredWhenPickFails() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let paths = ["/vid/320x180/a.mp4", "/vid/1280x720/a.mp4", "/gone/1920x1080/a.mp4"]
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images, paths: paths)]))
        await agent.downloaded()
        let stored = try #require(try await detailVideo(agent)?.src)

        #expect(try await choose(agent, lines: 1080).status == 200)
        await agent.downloaded()
        let failed = try #require(try await detailVideo(agent))
        #expect(failed.state == .failed && failed.lines == 1080 && failed.error?.contains("已没有此文件") == true, "\(failed)")
        #expect(failed.src == stored, "照旧放本机那份")
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try agent.contents(folder).contains("![视频](视频/2.mp4)"))
        #expect(try Data(contentsOf: agent.library.appending(path: folder).appending(path: "视频/2.mp4")) == FakeImageServer.fakeVideo("/vid/1280x720/a.mp4"))

        #expect(try await choose(agent, lines: 720).status == 200)
        let back = try #require(try await detailVideo(agent))
        #expect(back.state == .done && back.lines == 720 && back.error == nil && back.src == stored)
        #expect(images.requests("/vid/1280x720/a.mp4") == 1, "挑回存着的那档不重下")
    }

    @Test("关着下载另挑一档，下着时插件又抓了一遍：照下、下好存上（防：重新抓取把用户点的下载悄悄改回只记地址）")
    func keepsPickAcrossRefresh() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await agent.downloaded()
        images.hold("/vid/1920x1080/a.mp4")
        #expect(try await choose(agent, lines: 1080).status == 200)
        try await until { images.requests("/vid/1920x1080/a.mp4") == 1 }
        #expect(try await agent.post("/v1/collect", FakeTweets.collect("refresh", root: "100", [Self.tweet(images)])).status == 200)
        #expect(try await detailVideo(agent)?.state == .pending)
        images.release("/vid/1920x1080/a.mp4")
        await agent.downloaded()

        let video = try #require(try await detailVideo(agent))
        #expect(video.state == .done && video.lines == 1080)
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try Data(contentsOf: agent.library.appending(path: folder).appending(path: "视频/2.mp4")) == FakeImageServer.fakeVideo("/vid/1920x1080/a.mp4"))
        #expect(try agent.contents(folder).contains("![视频](视频/2.mp4)"))
    }

    @Test("视频一个文件下多久都行（一小时）：图片那条 2 分钟的总时限管不了几百 MB 的视频；隔多久没数据算超时、检查里不出门照旧")
    func videoTimeout() {
        let video = MediaFetcher.videoNetwork(Downloads.network)
        #expect(video.timeoutIntervalForResource >= 60 * 60)
        #expect(video.timeoutIntervalForRequest == Downloads.network.timeoutIntervalForRequest)
        #expect(Downloads.network.timeoutIntervalForResource == 120, "图片的不变")
        let offline = Downloads.offlineNetwork
        #expect(MediaFetcher.videoNetwork(offline).protocolClasses?.map(ObjectIdentifier.init) == offline.protocolClasses?.map(ObjectIdentifier.init))
    }

    @Test("另下一档写错了说清哪里不对；插件和网页脚本用不了（带 Origin 的不收）")
    func chooseRejects() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        #expect(try await choose(agent, lines: 999).status == 400)
        #expect(try await choose(agent, file: "9.mp4", lines: 720).status == 404)
        #expect(try await choose(agent, file: "1.webp", lines: 720).status == 404)
        #expect(try await choose(agent, item: 42, lines: 720).status == 404)
        #expect(try await agent.send("POST", VideoAPI.download, body: Data("{}".utf8), origin: nil).status == 400)
        let body = try JSONEncoder().encode(VideoAPI.Request(id: 1, file: "2.mp4", lines: 720))
        #expect(try await agent.send("POST", VideoAPI.download, body: body, origin: "https://x.com").status == 403)
        #expect(try await agent.send("GET", VideoAPI.download, origin: nil).status == 405)
    }

    @Test("窗口按段读存好的视频：只回要的那一段（206），从某处到结尾的一次最多回一截；开头在文件外面回 416")
    func ranges() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await agent.downloaded()
        let src = try #require(try await detailVideo(agent)?.src)
        let whole = FakeImageServer.fakeVideo("/vid/1280x720/a.mp4")

        let (head, first) = try await fetch(src, port: agent.agent.port, range: "bytes=0-99")
        #expect(first.statusCode == 206 && head == whole.prefix(100))
        #expect(first.value(forHTTPHeaderField: "Content-Range") == "bytes 0-99/\(whole.count)")
        #expect(first.value(forHTTPHeaderField: "Accept-Ranges") == "bytes" && first.mimeType == "video/mp4")
        let (tail, rest) = try await fetch(src, port: agent.agent.port, range: "bytes=4000-")
        #expect(rest.statusCode == 206 && tail == whole.suffix(from: 4000))
        let (_, outside) = try await fetch(src, port: agent.agent.port, range: "bytes=\(whole.count + 10)-")
        #expect(outside.statusCode == 416)
        let (all, plain) = try await fetch(src, port: agent.agent.port, range: nil)
        #expect(plain.statusCode == 200 && all == whole)

        // 比一截（8 MB）大的视频：要「从头到结尾」只回一截，播放器接着从那里要
        let folder = try #require(try agent.items().first?["folder"]?.text)
        var big = Data(repeating: 0, count: 9 << 20)
        big[8 << 20] = 1
        try big.write(to: agent.library.appending(path: folder).appending(path: "视频/2.mp4"))
        // 同一个地址换了内容：不带范围再读，读到的是现在的（防：测试读回来的是系统缓存的上一份——版本号照停住的时钟算、各条测试一样，
        // 端口偶尔撞上同一个，读到别的测试那一份，待定第 50 张）
        let (fresh, _) = try await fetch(src, port: agent.agent.port, range: nil)
        #expect(fresh == big, "读回来的不是现在这一份（\(fresh.count) 字节）")
        let (slice, cut) = try await fetch(src, port: agent.agent.port, range: "bytes=0-")
        #expect(cut.statusCode == 206 && slice.count == 8 << 20)
        #expect(cut.value(forHTTPHeaderField: "Content-Range") == "bytes 0-\((8 << 20) - 1)/\(9 << 20)")
        let (next, more) = try await fetch(src, port: agent.agent.port, range: "bytes=\(8 << 20)-")
        #expect(more.statusCode == 206 && next.count == 1 << 20 && next.first == 1)
    }

    @Test("原网站说视频没有了：记成拿不到、不再试，详情不给地址（窗口画「原视频已不可访问」），内容.md 写原地址")
    func gone() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images, paths: ["/gone/320x180/a.mp4", "/gone/1280x720/a.mp4"])]))
        await agent.downloaded()
        let video = try #require(try await detailVideo(agent))
        #expect(video.state == .gone && video.src == nil)
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try agent.contents(folder).contains("![视频](\(images.url("/gone/1280x720/a.mp4")))"))
    }

    @Test("补下载、要补多少、删掉已下载的都把视频算进去：大小按时长和码率估")
    func backfillCountsVideos() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await agent.downloaded()
        #expect(try await put(agent, enabled: true).status == 200)

        let plan = try WindowAPI.decoder.decode(BackfillAPI.Plan.self, from: try await send(agent, BackfillAPI.plan, #"{"images": ["x"], "videos": ["x"]}"#).data)
        #expect(plan.videos == 1 && plan.images == 1, "视频一个、封面一张（编的推文没有头像）")
        #expect(plan.bytes >= 2_720_000)
        _ = try await send(agent, BackfillAPI.start, #"{"images": ["x"], "videos": ["x"]}"#)
        await agent.backfilled()
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let video = agent.library.appending(path: folder).appending(path: "视频/2.mp4")
        #expect(FileManager.default.fileExists(atPath: video.path))
        #expect(try agent.contents(folder).contains("![视频](视频/2.mp4)"))

        let local = try WindowAPI.decoder.decode(BackfillAPI.Local.self, from: try await send(agent, BackfillAPI.local, #"{"images": ["x"], "videos": ["x"]}"#).data)
        #expect(local.files == 3, "封面、封面的缩略图、视频")
        _ = try await send(agent, BackfillAPI.remove, #"{"images": ["x"], "videos": ["x"]}"#)
        #expect(!FileManager.default.fileExists(atPath: video.path))
        #expect(try agent.contents(folder).contains("![视频](\(images.url("/vid/1280x720/a.mp4")))"))
    }

    @Test("以前存的收藏补记视频没补成（这里是文件夹写不进去）：不记「过完了」，下次开后台再补；补成的不再补")
    func retriesOldVideos() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let first = try await TestAgent.start(downloadMedia: false)
        // 先等它开后台时那一遍补记做完（空资料库，记下「过完了」）再摆旧样子（待定第 128 张）：叫停只是请它停、不等它；
        // 它查过「没叫停」、正要写「过完了」时被耽搁（CI 机器挤），写进去时这里已经删了「过完了」、下一个后台也读过了，后面两个后台就跳过不补
        await first.agent.oldVideos.value
        _ = try await first.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        _ = try await first.post("/v1/collect", FakeTweets.collect(root: "200", [Self.tweet(images, id: "200")]))
        await first.downloaded()
        let folders = try first.rows("SELECT folder FROM items ORDER BY id").compactMap { $0[0].text }
        #expect(folders.count == 2)
        try first.sql("DELETE FROM files WHERE kind = 'video'")
        try first.sql("DELETE FROM settings WHERE key = 'videos-recorded'")
        let stuck = first.library.appending(path: folders[0]).path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: stuck)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stuck) }
        first.stop(keepLibrary: true)

        let again = try await TestAgent.start(library: first.library)
        await again.agent.oldVideos.value
        #expect(try again.rows("SELECT item_id FROM files WHERE kind = 'video'") == [[.integer(2)]])
        #expect(try again.rows("SELECT 1 FROM settings WHERE key = 'videos-recorded'").isEmpty)
        again.stop(keepLibrary: true)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stuck)
        let third = try await TestAgent.start(library: first.library)
        defer { third.stop() }
        await third.agent.oldVideos.value
        #expect(try third.rows("SELECT item_id FROM files WHERE kind = 'video' ORDER BY item_id") == [[.integer(1)], [.integer(2)]])
        #expect(try third.rows("SELECT 1 FROM settings WHERE key = 'videos-recorded'").count == 1)
    }

    @Test("以前存的收藏补记视频连着好几条没补成（资料库读不到了这类）：这一回停下、不一条条试到底，后面的下次开后台再补")
    func givesUpOldVideos() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        for id in ["100", "200", "300"] { _ = try await agent.post("/v1/collect", FakeTweets.collect(root: id, [Self.tweet(images, id: id)])) }
        await agent.downloaded()
        await agent.agent.oldVideos.value
        try agent.sql("DELETE FROM files WHERE kind = 'video'")
        try agent.sql("DELETE FROM settings WHERE key = 'videos-recorded'")
        let folders = try agent.rows("SELECT folder FROM items ORDER BY id").compactMap { $0[0].text }
        let stuck = folders.prefix(2).map { agent.library.appending(path: $0).path }
        for path in stuck { try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: path) }
        defer { for path in stuck { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path) } }

        await agent.agent.library.recordOldVideos(giveUpAfter: 2)
        #expect(try agent.rows("SELECT item_id FROM files WHERE kind = 'video'").isEmpty, "防：资料库读不到时几十万条一条条试、每条一行日志")
        await agent.agent.library.recordOldVideos(giveUpAfter: 3)
        #expect(try agent.rows("SELECT item_id FROM files WHERE kind = 'video'") == [[.integer(3)]], "没到那么多条：后面的照补")
        #expect(try agent.rows("SELECT 1 FROM settings WHERE key = 'videos-recorded'").isEmpty)
    }

    @Test("以前存的收藏（只存了视频封面）：开后台时补记视频，只记地址、不下；后面的图片编号跟着挪，文件改名不重下；只过一遍")
    func recordsOldVideos() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let first = try await TestAgent.start()
        await first.agent.oldVideos.value  // 同上一条：它那一遍做完再摆旧样子，免得它晚到的「过完了」让下一个后台跳过不补（待定第 128 张）
        let photo = ListFixtures.photo(images.url("/photo/800x600.jpg"), width: 800, height: 600)
        _ = try await first.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images, extra: [photo])]))
        await first.downloaded()
        let folder = try #require(try first.items().first?["folder"]?.text)
        let item = first.library.appending(path: folder)
        let photoBytes = try Data(contentsOf: item.appending(path: "图片/3.webp"))
        // 摆成这一版以前的样子：没有视频那一行和 视频/，图片是 1、2 号，还没过过一遍
        try first.sql("DELETE FROM files WHERE kind = 'video'")
        try first.sql("UPDATE files SET name = '2.webp' WHERE name = '3.webp'")
        try first.sql("DELETE FROM settings WHERE key = 'videos-recorded'")
        try FileManager.default.removeItem(at: item.appending(path: "视频"))
        try FileManager.default.moveItem(at: item.appending(path: "图片/3.webp"), to: item.appending(path: "图片/2.webp"))
        first.stop(keepLibrary: true)

        let again = try await TestAgent.start(library: first.library)
        defer { again.stop() }
        try await until { try again.rows("SELECT value FROM settings WHERE key = 'videos-recorded'").count == 1 }
        #expect(try again.rows("SELECT name, kind, state FROM files ORDER BY name") == [
            [.text("1.webp"), .text("image"), .text("done")], [.text("2.mp4"), .text("video"), .text("remote")], [.text("3.webp"), .text("image"), .text("done")],
        ])
        #expect(try Data(contentsOf: item.appending(path: "图片/3.webp")) == photoBytes)
        #expect(!FileManager.default.fileExists(atPath: item.appending(path: "图片/2.webp").path))
        #expect(images.requests("/photo/800x600.jpg") == 1, "改名，不重下")
        let text = try again.contents(folder)
        #expect(text.contains("![视频](\(images.url("/vid/1280x720/a.mp4")))") && text.contains("](图片/3.webp)"))
        #expect(images.requests("/vid/1280x720/a.mp4") == 1, "只记地址，补记时不下")
    }

    // MARK: - 小工具

    func detailVideo(_ agent: TestAgent) async throws -> ItemDetail.Medium.Video? {
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        return detail.root.media.compactMap(\.video).first
    }

    func choose(_ agent: TestAgent, item: Int64 = 1, file: String = "2.mp4", lines: Int) async throws -> TestAgent.Reply {
        try await agent.send("POST", VideoAPI.download, body: try JSONEncoder().encode(VideoAPI.Request(id: item, file: file, lines: lines)), origin: nil)
    }

    func put(_ agent: TestAgent, enabled: Bool) async throws -> TestAgent.Reply {
        let body = try JSONValue.object(["media_download": .object(["enabled": .bool(enabled), "images": .array([.string("x")]), "videos": .array([.string("x")])])]).encoded()
        return try await agent.send("PUT", SettingsAPI.settings, body: body, origin: nil)
    }

    func send(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    /// 照窗口的样子按段要：himind://files/… 换成后台的地址
    func fetch(_ src: String, port: UInt16, range: String?) async throws -> (Data, HTTPURLResponse) {
        var parts = try #require(URLComponents(string: src))
        parts.scheme = "http"
        parts.host = "127.0.0.1"
        parts.port = Int(port)
        parts.path = "/v1/files" + parts.path
        var request = URLRequest(url: try #require(parts.url))
        if let range { request.setValue(range, forHTTPHeaderField: "Range") }
        let (data, response) = try await TestHTTP.session.data(for: request)
        return (data, try #require(response as? HTTPURLResponse))
    }

    func until(_ condition: () throws -> Bool) async throws {
        for _ in Patience() { guard try !condition() else { break }; try await Task.sleep(for: .milliseconds(25)) }
        #expect(try condition())
    }
}
