import Foundation
import os
import Shared
import Testing
@testable import Agent

// 单独下载、单独删除（下载与导出第 02 张，规格 .scratch/下载与导出/spec.md）：经窗口的接口（MediaAPI）下一条、一条里的一张、几条，删、撤销；
// 来源开着、关着各一遍；补下载暂停着也照下；设置里整批删、关来源、重新抓取、合并收藏都不丢单独下载的。
@Suite struct SingleDownloadTests {
    typealias L = ListFixtures
    typealias Counts = MediaAPI.Counts

    static let photos = ["/photo/400x300.jpg", "/photo/401x300.jpg"]
    static let both = #"{"images": ["x"], "videos": ["x"]}"#

    /// 一条：两张图（第一张出现两次）、一个带封面的视频。文件是 1.webp、2.webp、3.webp（和 1 同一张）、4.webp（封面）、5.mp4
    static func tweet(_ images: FakeImageServer, _ id: String, extra: [JSONValue] = []) -> JSONValue {
        let pictures = [photos[0], photos[1], photos[0]].map { L.photo(images.url($0), width: 400, height: 300) }
        let video = L.video(poster: images.url("/photo/1280x720.jpg"), variants: [(images.url("/vid/1280x720/a.mp4"), 2_176_000)])
        return L.tweet(id, media: pictures + [video] + extra)
    }

    @Test("下一条：文件、记录、内容.md、详情都对，别的收藏不动；来源开着、关着都一样；删了改回原地址，再抓一回也不自己下回来", arguments: [false, true])
    func one(enabled: Bool) async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        for id in ["100", "200"] { _ = try await agent.post("/v1/collect", FakeTweets.collect(root: id, [Self.tweet(images, id)])) }
        await agent.downloaded()
        if enabled { _ = try await put(agent, images: true, videos: true) }
        // 防：视频封面算成一张图、同一张图算成两张，提示条写「4 张图片」，用户数不上
        let nothing = MediaAPI.State(images: Counts(remote: 2), videos: Counts(remote: 1))
        #expect(try await state(agent, MediaAPI.state, "1") == nothing)
        #expect(images.requests(Self.photos[0]) == 0, "问一下不下")

        _ = try await state(agent, MediaAPI.download, "1")
        await agent.downloaded()
        #expect(try await state(agent, MediaAPI.state, "1") == MediaAPI.State(images: Counts(done: 2), videos: Counts(done: 1)))
        #expect(try files(agent, 1) == ["1.webp done 1", "2.webp done 1", "3.webp done 1", "4.webp done 1", "5.mp4 done 1"])
        #expect(try files(agent, 2) == ["1.webp remote 0", "2.webp remote 0", "3.webp remote 0", "4.webp remote 0", "5.mp4 remote 0"], "别的收藏不动")
        #expect(images.requests(Self.photos[0]) == 1, "一张图在对话里出现两次只下一次")
        let folder = try #require(try agent.items().first?["folder"]?.text)
        for path in ["图片/1.webp", "图片/2.webp", "图片/3.webp", "图片/4.webp", "视频/5.mp4"] { #expect(exists(agent, folder, path), "\(path)") }
        let text = try agent.contents(folder)
        #expect(text.contains("](图片/1.webp)") && text.contains("](视频/5.mp4)") && !text.contains("127.0.0.1"), "内容.md 指本地")
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.root.media.allSatisfy { $0.state == .done })

        let removed = try await remove(agent, "1")
        #expect(removed.value.files == 3 && removed.value.bytes > 0 && removed.undo != nil, "两张图、一个视频：\(removed)")
        #expect(try files(agent, 1) == ["1.webp remote 0", "2.webp remote 0", "3.webp remote 0", "4.webp remote 0", "5.mp4 remote 0"])
        for path in ["图片/1.webp", "图片/2.webp", "图片/3.webp", "图片/4.webp", "视频/5.mp4"] { #expect(!exists(agent, folder, path), "\(path)") }
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "缓存/缩略图/1/1.webp").path), "缩略图一起删")
        let after = try agent.contents(folder)
        #expect(after.contains(images.url(Self.photos[0])) && !after.contains("](图片/"), "内容.md 指回原地址")
        _ = try await agent.post("/v1/collect", FakeTweets.collect("refresh", root: "100", [Self.tweet(images, "100")]))
        await agent.downloaded()
        #expect(try files(agent, 1).allSatisfy { $0.hasSuffix("remote 0") }, "防：删了的，重新抓取又自己下回来")
        #expect(try await remove(agent, "1").value == MediaAPI.Removed(files: 0, bytes: 0), "没有可删的")
    }

    @Test("只下一张、只删一张：同一张图的另一个名字跟着，别的不动；下过的再下不重下；没下成的再点就再试；原网站没有了的写明，不再去要")
    func oneFile() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let missing = L.photo(images.url("/missing.jpg"), width: 10, height: 10)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images, "100", extra: [missing])]))
        await agent.downloaded()

        #expect(try await state(agent, MediaAPI.state, "1", file: "3.webp") == MediaAPI.State(images: Counts(remote: 1)))
        _ = try await state(agent, MediaAPI.download, "1", file: "3.webp")
        await agent.downloaded()
        #expect(try files(agent, 1) == ["1.webp done 1", "2.webp remote 0", "3.webp done 1", "4.webp remote 0", "5.mp4 remote 0", "6.webp remote 0"])
        _ = try await state(agent, MediaAPI.download, "1", file: "1.webp")
        await agent.downloaded()
        #expect(images.requests(Self.photos[0]) == 1)

        images.failNext(Self.photos[1], times: 1)
        _ = try await state(agent, MediaAPI.download, "1")
        await agent.downloaded()
        // 防：一部分没下成，提示条说都下好了
        #expect(try await state(agent, MediaAPI.state, "1") == MediaAPI.State(images: Counts(done: 1, failed: 1, gone: 1), videos: Counts(done: 1),
                                                                                   reason: "下载时原网站出错（500）"))
        _ = try await state(agent, MediaAPI.download, "1")
        await agent.downloaded()
        #expect(try await state(agent, MediaAPI.state, "1") == MediaAPI.State(images: Counts(done: 2, gone: 1), videos: Counts(done: 1)))
        #expect(images.requests("/missing.jpg") == 1, "原网站没有了的不再去要")
        #expect(images.requests(Self.photos[0]) == 1 && images.requests("/vid/1280x720/a.mp4") == 1, "存好的不重下")

        #expect(try await remove(agent, "1", file: "1.webp").value.files == 1)
        #expect(try files(agent, 1) == ["1.webp remote 0", "2.webp done 1", "3.webp remote 0", "4.webp done 1", "5.mp4 done 1", "6.webp gone 0"])
    }

    @Test("几条一起：慢慢下，排在补下载的前面；补下载暂停着也照下，补的那些还停着；回得出几个成、几个没成")
    func several() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        // 补下载下完第 1 个，停在两件之间隔的那一下（暂停一定落在这里），之后都不等
        let holding = OSAllocatedUnfairLock(initialState: true)
        let agent = try await TestAgent.start(downloadMedia: false, backfillPace: BackfillPace(random: BackfillPace.hours, sleep: { _, _ in
            if holding.withLock({ $0 }) { try await Task.sleep(for: .seconds(3600)) }
        }))
        defer { agent.stop() }
        let paths = (1...6).map { "/photo/\(100 + $0)x100.jpg" }
        for (n, path) in paths.enumerated() {
            let tweet = L.tweet("\(n + 1)00", media: [L.photo(images.url(path), width: 100, height: 100)])
            _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "\(n + 1)00", [tweet]))
        }
        await agent.downloaded()
        _ = try await put(agent, images: true, videos: true)
        _ = try await agent.send("POST", BackfillAPI.start, body: Data(Self.both.utf8), origin: nil)
        try await until { try agent.rows("SELECT 1 FROM files WHERE state = 'done'").count == 1 }
        #expect(try await agent.send("POST", BackfillAPI.pause, body: Data(#"{"paused": true}"#.utf8), origin: nil).status == 200)
        await agent.backfilled()
        holding.withLock { $0 = false }
        let before = try agent.rows("SELECT item_id FROM files WHERE state = 'done'").count
        #expect(before == 1 && images.requests(paths[4]) == 0, "（检查自己的准备）补下载停在第 2 个")

        images.failNext(paths[0], times: 3)
        let queued = try await state(agent, MediaAPI.download, "1, 2, 3")
        #expect(queued == MediaAPI.State(images: Counts(waiting: 3)))
        await agent.backfilled()
        #expect(try await state(agent, MediaAPI.state, "1, 2, 3") == MediaAPI.State(images: Counts(done: 2, failed: 1), reason: "下载时原网站出错（500）"))
        #expect(try files(agent, 4) == ["1.webp slow 0"] && images.requests(paths[3]) == 0 && images.requests(paths[4]) == 0, "防：单独下载把用户暂停了的补下载也带起来")
        let progress = try await backfill(agent)
        // 这 3 个本来就在这一轮补的 6 个里，提前下完（含没成的一个）是第 4 个；还剩 2 个停着
        #expect(progress.phase == .paused && progress.done == 4 && progress.total == 6, "防：单独下载的进出把补下载的「第几个」弄乱：\(progress)")

        // 接着补：单独下载的排在前面
        _ = try await agent.send("POST", BackfillAPI.pause, body: Data(#"{"paused": false}"#.utf8), origin: nil)
        await agent.backfilled()
        #expect(try agent.rows("SELECT 1 FROM files WHERE state = 'done'").count == 5)
    }

    @Test("排着慢慢下的，单独点它：马上下，补下载的总数跟着少一个；一个网站里单独下载的先下")
    func jumpsQueue() async throws {
        let root = TestTemp.root.appending(path: "himind-single-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try Library(root: root)
        for n in 1...3 {
            let tweet = L.tweet("\(n)00", media: [L.photo("https://images.example/\(n).jpg", width: 10, height: 10)])
            _ = try await library.collect(FakeTweets.capture(FakeTweets.collect(root: "\(n)00", [tweet])))
        }
        try await library.startBackfill(.init(images: ["x"], videos: []))
        #expect(try await library.backfillRecord().total == 3)
        _ = try await library.downloadMedia(.init(ids: [1]))
        #expect(try await library.pendingDownloads(limit: 10, skipping: []).map(\.url) == ["https://images.example/1.jpg"])
        #expect(try await library.backfillRecord().total == 2, "防：提走的那个算成补下载下好了一个")
        _ = try await library.downloadMedia(.init(ids: [1, 2]))
        #expect(try await library.nextSlowDownload(host: "images.example", skipping: [])?.url == "https://images.example/2.jpg", "单独下载的先下（不然按新存的先下，是 3）")
        #expect(try await library.backfillRecord().total == 2)
        _ = try await library.removeMedia(.init(ids: [2, 3]))
        #expect(try await library.slowLeft().isEmpty, "删了的不再排着")
        #expect(try await library.backfillRecord().total == 0, "删了的不再排着")
    }

    @Test("设置里整批删：单独下载的默认留着、另算有几个占多大；勾了一起删才删")
    func bulkRemoveKeepsSingles() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for id in ["100", "200"] { _ = try await agent.post("/v1/collect", FakeTweets.collect(root: id, [Self.tweet(images, id)])) }
        await agent.downloaded()
        _ = try await state(agent, MediaAPI.download, "1")
        #expect(images.requests(Self.photos[1]) == 2, "存好的只记上记号，不重下")

        let local = try await local(agent, BackfillAPI.local, Self.both)
        #expect(local.files == 9 && local.singles?.files == 3 && (local.singles?.bytes ?? 0) > 0, "第 2 条 5 个文件、4 张缩略图；单独下载的 2 张图、1 个视频：\(local)")
        let onlyImages = try await self.local(agent, BackfillAPI.local, #"{"images": ["x"], "videos": []}"#)
        #expect(onlyImages.singles?.files == 2, "只关图片：\(onlyImages)")
        let freed = try await self.local(agent, BackfillAPI.remove, Self.both)
        #expect(freed.files == local.files && freed.bytes == local.bytes && freed.singles == nil)
        #expect(try files(agent, 1).allSatisfy { $0.hasSuffix("done 1") }, "防：用户单独下载的，关掉来源时一起删了")
        #expect(try files(agent, 2).allSatisfy { $0.hasSuffix("remote 0") })
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(exists(agent, folder, "图片/1.webp") && exists(agent, folder, "视频/5.mp4"))

        #expect(try await agent.send("POST", BackfillAPI.remove, body: Data(#"{"images": ["x"], "videos": ["x"], "singles": 1}"#.utf8), origin: nil).status == 400)
        _ = try await self.local(agent, BackfillAPI.remove, #"{"images": ["x"], "videos": ["x"], "singles": true}"#)
        #expect(try files(agent, 1).allSatisfy { $0.hasSuffix("remote 0") } && !exists(agent, folder, "图片/1.webp") && !exists(agent, folder, "视频/5.mp4"))
        #expect(try await self.local(agent, BackfillAPI.local, Self.both) == BackfillAPI.Local(bytes: 0, files: 0))
    }

    @Test("来源关着：单独下载还在排队的，关来源、重新抓取都不把它停掉；单独挑了清晰度的视频也算单独下载")
    func survivesSettings() async throws {
        let root = TestTemp.root.appending(path: "himind-single-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try Library(root: root)  // 没有下载工人：都还在排队
        let x = "https://images.example/vid/"
        let video = L.video(poster: "https://images.example/poster.jpg", variants: [(x + "1280x720/a.mp4", 2_176_000), (x + "1920x1080/a.mp4", 10_368_000)])
        let tweet = L.tweet("100", media: [L.photo("https://images.example/1.jpg", width: 10, height: 10), video])
        func collect(_ action: PluginProtocol.Action) async throws {
            _ = try await library.collect(FakeTweets.capture(FakeTweets.collect(action == .save ? "save" : "refresh", root: "100", [tweet])))
        }
        try await collect(.save)
        _ = try await library.downloadMedia(.init(ids: [1], file: "1.webp"))
        func queued() async throws -> [String] { try await library.pendingDownloads(limit: 10, skipping: []).map(\.url).filter { $0.hasPrefix("https://images.example/") }.sorted() }
        #expect(try await queued() == ["https://images.example/1.jpg"])
        try await collect(.refresh)
        #expect(try await queued() == ["https://images.example/1.jpg"], "防：来源关着，重新抓取把单独下载的改回只记地址")
        try await library.setMediaDownload(.init(enabled: true, sources: ["x"]))
        try await library.setMediaDownload(.init(enabled: false, sources: ["x"]))
        #expect(try await queued() == ["https://images.example/1.jpg"], "防：关来源时把单独下载的停掉")

        _ = try await library.downloadVideo(item: 1, file: "3.mp4", lines: 1080)
        #expect(try await library.mediaState(.init(ids: [1])) == MediaAPI.State(images: Counts(waiting: 1), videos: Counts(waiting: 1)))
        let job = DownloadRecords.Job(target: .file(item: 1, url: x + "1280x720/a.mp4"), url: x + "1920x1080/a.mp4", kind: .video, listed: false)
        try await library.store(job, file: Data("1080".utf8), thumbnail: nil, quality: nil)
        #expect(try await library.mediaState(.init(ids: [1], file: "3.mp4")) == MediaAPI.State(videos: Counts(done: 1)))
        #expect(try await library.singleDownloads(.init(images: [], videos: ["x"])) == 1, "单独挑了清晰度下的视频算单独下载")
        // 那一档没下成：算没下成，再点下载再试那一档，不另下 720p
        _ = try await library.removeMedia(.init(ids: [1], file: "3.mp4"))
        _ = try await library.downloadVideo(item: 1, file: "3.mp4", lines: 1080)
        try await library.failed(job, reason: "网断了")
        #expect(try await library.mediaState(.init(ids: [1], file: "3.mp4")) == MediaAPI.State(videos: Counts(failed: 1), reason: "网断了"))
        _ = try await library.downloadMedia(.init(ids: [1], file: "3.mp4"))
        #expect(try await queued() == ["https://images.example/1.jpg", x + "1920x1080/a.mp4"])
    }

    @Test("撤销单独删除：文件一个字节不变、记录和记号、内容.md 都回来，缩略图重做，不用联网；原来排着的接着下；撤过一回不能再撤")
    func undo() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images, "100")]))
        _ = try await state(agent, MediaAPI.download, "1", file: "1.webp")
        _ = try await state(agent, MediaAPI.download, "1", file: "5.mp4")
        await agent.downloaded()
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let photo = agent.library.appending(path: folder + "/图片/1.webp"), video = agent.library.appending(path: folder + "/视频/5.mp4")
        let bytes = [try Data(contentsOf: photo), try Data(contentsOf: video)], text = try agent.contents(folder), before = try files(agent, 1)
        let qualities = try agent.rows("SELECT name, quality, error FROM files ORDER BY name")

        let removed = try await remove(agent, "1")
        #expect(!FileManager.default.fileExists(atPath: photo.path) && held(agent).count == 3, "先留着等撤销：\(held(agent))")
        images.stop()  // 防：撤销靠重下，原网站没有了就回不来
        let undo = try JSONValue.object(["undo": .int(try #require(removed.undo))])
        #expect(try await agent.post(TrashAPI.undo, undo, origin: nil).body["changed"].array == [.int(1)])
        await agent.downloaded()
        #expect([try Data(contentsOf: photo), try Data(contentsOf: video)] == bytes)
        #expect(try files(agent, 1) == before && agent.contents(folder) == text)
        #expect(try agent.rows("SELECT name, quality, error FROM files ORDER BY name") == qualities)
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: "缓存/缩略图/1/1.webp").path), "缩略图重做")
        #expect(held(agent).isEmpty, "挪回来以后不留东西")
        #expect(try await agent.post(TrashAPI.undo, undo, origin: nil).status == 410)
    }

    @Test("撤销的期限：过了真的删掉、不能再撤；重开后台，上次留着的也删掉；删完又下回来的，撤销不动它")
    func undoExpires() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images, "100")]))
        func download(_ file: String) async throws {
            _ = try await state(agent, MediaAPI.download, "1", file: file)
            await agent.downloaded()
        }
        try await download("2.webp")
        let first = try await remove(agent, "1")
        #expect(held(agent).count == 1)
        await agent.agent.library.forgetMedia(try #require(first.undo), .init(held: held(agent)[0].components(separatedBy: "/")[0], files: []))
        #expect(held(agent).isEmpty)
        #expect(try await agent.post(TrashAPI.undo, .object(["undo": .int(try #require(first.undo))]), origin: nil).status == 410)

        try await download("2.webp")
        let second = try await remove(agent, "1")
        try await download("2.webp")
        let file = agent.library.appending(path: try #require(try agent.items().first?["folder"]?.text) + "/图片/2.webp")
        try Data("新下的".utf8).write(to: file)
        #expect(try await agent.post(TrashAPI.undo, .object(["undo": .int(try #require(second.undo))]), origin: nil).body["changed"].array == [])
        #expect(try Data(contentsOf: file) == Data("新下的".utf8), "防：撤销把后来下的换成旧的")

        // 删完又点了下载、还在下的时候撤销
        let third = try await remove(agent, "1")
        images.hold(Self.photos[1])
        _ = try await state(agent, MediaAPI.download, "1", file: "2.webp")
        #expect(try await agent.post(TrashAPI.undo, .object(["undo": .int(try #require(third.undo))]), origin: nil).body["changed"].array == [])
        #expect(!FileManager.default.fileExists(atPath: file.path) && held(agent).isEmpty, "防：还在下的那张先被换成旧的")
        images.release(Self.photos[1])
        await agent.downloaded()
        #expect(try files(agent, 1).contains("2.webp done 1") && FileManager.default.fileExists(atPath: file.path))

        // 正在下的时候删：下完不存
        _ = try await remove(agent, "1")
        let asked = images.requests(Self.photos[1])
        images.hold(Self.photos[1])
        _ = try await state(agent, MediaAPI.download, "1", file: "2.webp")
        try await until { images.requests(Self.photos[1]) == asked + 1 }
        #expect(try await remove(agent, "1").value == MediaAPI.Removed(files: 0, bytes: 0))
        images.release(Self.photos[1])
        await agent.downloaded()
        #expect(try files(agent, 1).contains("2.webp remote 0") && !FileManager.default.fileExists(atPath: file.path), "防：删了，下完又自己存回来")

        try await download("2.webp")
        _ = try await remove(agent, "1")
        #expect(held(agent).count == 2, "两回删的各留着")
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library, downloadMedia: false)
        defer { again.stop() }
        #expect(held(again).isEmpty, "防：重开后台以后撤不了了，文件还一直占着地方")
    }

    @Test("合并收藏：并掉的那条里单独下载的，合过来照样是：存好的不重下，还在排队的接着下，关着来源也一样")
    func merging() async throws {
        let root = TestTemp.root.appending(path: "himind-single-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try Library(root: root)
        func photo(_ name: String) -> JSONValue { L.photo("https://images.example/\(name).jpg", width: 10, height: 10) }
        func tweet(_ id: String, _ media: [JSONValue], replyTo: String? = nil) -> JSONValue {
            FakeTweets.tweet(id, conversation: replyTo == nil ? nil : "100", replyTo: replyTo).setting(["legacy", "extended_entities", "media"], .array(media))
        }
        func save(_ root: String, _ tweets: [JSONValue], _ action: PluginProtocol.Action = .save) async throws {
            _ = try await library.collect(FakeTweets.capture(FakeTweets.collect(action == .save ? "save" : "refresh", root: root, tweets)))
        }
        try await save("100", [tweet("100", [photo("a")])])
        try await save("101", [tweet("101", [photo("b"), photo("c"), photo("d")], replyTo: "100")])
        #expect(try await library.mediaState(.init(ids: [1, 2])) == MediaAPI.State(images: Counts(remote: 4)), "（检查自己的准备）先是两条")
        _ = try await library.downloadMedia(.init(ids: [2], file: "1.webp"))
        _ = try await library.downloadMedia(.init(ids: [2], file: "2.webp"))
        let job = DownloadRecords.Job(target: .file(item: 2, url: "https://images.example/b.jpg"), url: "https://images.example/b.jpg", kind: .image, listed: true)
        try await library.store(job, file: FakeImageServer.image(10, 10, .jpeg)!, thumbnail: nil, quality: 80)

        try await save("100", [tweet("100", [photo("a")]), tweet("101", [photo("b"), photo("c"), photo("d")], replyTo: "100")], .refresh)
        #expect(try await library.mediaState(.init(ids: [1])) == MediaAPI.State(images: Counts(done: 1, waiting: 1, remote: 2)), "b 存好的、c 排着、a 和 d 没下")
        #expect(try await library.singleDownloads(.init(images: ["x"], videos: [])) == 1)
        #expect(try await library.pendingDownloads(limit: 10, skipping: []).map(\.url).filter { $0.contains("images.example") } == ["https://images.example/c.jpg"])
    }

    @Test("接口：带 Origin 的不收，编号、文件名写错了说清楚，什么都不动")
    func rejects() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let tweet = L.tweet("100", media: [L.photo("http://127.0.0.1:9/1.jpg", width: 10, height: 10)])
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        for path in MediaAPI.paths.sorted() {
            #expect(try await agent.send("POST", path, body: Data(#"{"ids": [1]}"#.utf8)).status == 403, "\(path)")
            #expect(try await agent.get(path).status == 405, "\(path)")
            for body in ["", "{}", #"{"ids": []}"#, #"{"ids": [0]}"#, #"{"ids": ["1"]}"#, #"{"ids": 1}"#, #"{"ids": [1, 2], "file": "1.webp"}"#, #"{"ids": [1], "flie": "1.webp"}"#] {
                #expect(try await agent.send("POST", path, body: Data(body.utf8), origin: nil).status == 400, "\(path) \(body)")
            }
            #expect(try await agent.send("POST", path, body: Data(#"{"ids": [1, 9]}"#.utf8), origin: nil).status == 404, "\(path)")
            #expect(try await agent.send("POST", path, body: Data(#"{"ids": [1], "file": "9.webp"}"#.utf8), origin: nil).status == 404, "\(path)")
        }
        #expect(try files(agent, 1) == ["1.webp remote 0"])
    }

    @Test("升级：以前另挑过清晰度的视频算单独下载；编号正好在视频前一个的图是封面，别的图不是")
    func upgrades() throws {
        let database = try SQLite(path: ":memory:")
        let before = try #require(CoreDatabase.migrations.firstIndex { $0.contains("ADD COLUMN poster") })
        for migration in CoreDatabase.migrations.prefix(before) { try database.script(migration) }
        for item in 1...2 {
            try database.execute("""
                INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                VALUES (\(item), 'x', '\(item)', '', '', '', '2026-10-22T08:00:00Z', '2026-11-10T01:00:00Z', '2026-11-10T01:00:00Z', '\(item)', 'read', '')
                """)
        }
        func add(_ item: Int, _ name: String, _ kind: String, _ state: String, variant: String? = nil, pick: String? = nil) throws {
            try database.execute("INSERT INTO files (item_id, name, url, kind, listed, state, updated_at, variant, pick) VALUES (?, ?, ?, ?, 1, ?, '', ?, ?)",
                                 [.integer(Int64(item)), .text(name), .text(name), .text(kind), .text(state), variant.map(SQLite.Value.text) ?? .null, pick.map(SQLite.Value.text) ?? .null])
        }
        try add(1, "8.webp", "image", "done")
        try add(1, "9.webp", "image", "done")
        try add(1, "10.mp4", "video", "done", variant: "1080")
        try add(1, "11.mp4", "clip", "done")
        try add(1, "12.webp", "image", "remote")
        try add(1, "13.mp4", "video", "remote", variant: "1080")
        try add(2, "1.webp", "image", "done")
        try add(2, "2.mp4", "video", "remote", pick: "1080")
        for migration in CoreDatabase.migrations.suffix(from: before) { try database.script(migration) }
        #expect(try database.rows("SELECT item_id || '/' || name FROM files WHERE poster = 1 ORDER BY 1").map { $0[0].text } == ["1/12.webp", "1/9.webp", "2/1.webp"])
        #expect(try database.rows("SELECT item_id || '/' || name FROM files WHERE single = 1 ORDER BY 1").map { $0[0].text } == ["1/10.mp4", "2/2.mp4"])
    }

    // MARK: - 小工具

    private func exists(_ agent: TestAgent, _ folder: String, _ path: String) -> Bool {
        FileManager.default.fileExists(atPath: agent.library.appending(path: folder).appending(path: path).path)
    }

    /// 缓存/刚删除的媒体/ 里的文件
    private func held(_ agent: TestAgent) -> [String] {
        let folder = agent.library.appending(path: "缓存/刚删除的媒体")
        return (FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []).filter { !$0.hasSuffix("图片") && !$0.hasSuffix("视频") && $0.components(separatedBy: "/").count == 4 }
    }

    /// 「1.webp done 1」：文件名、状态、是不是单独下载的
    private func files(_ agent: TestAgent, _ item: Int) throws -> [String] {
        try agent.rows("SELECT name || ' ' || state || ' ' || single FROM files WHERE item_id = \(item) ORDER BY CAST(name AS INTEGER)").compactMap { $0[0].text }
    }

    private func body(_ ids: String, _ file: String?) -> Data {
        Data("{\"ids\": [\(ids)]\(file.map { ", \"file\": \"\($0)\"" } ?? "")}".utf8)
    }

    private func state(_ agent: TestAgent, _ path: String, _ ids: String, file: String? = nil) async throws -> MediaAPI.State {
        let reply = try await agent.send("POST", path, body: body(ids, file), origin: nil)
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(MediaAPI.State.self, from: reply.data)
    }

    private func remove(_ agent: TestAgent, _ ids: String, file: String? = nil) async throws -> Undoable<MediaAPI.Removed> {
        let reply = try await agent.send("POST", MediaAPI.remove, body: body(ids, file), origin: nil)
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(Undoable<MediaAPI.Removed>.self, from: reply.data)
    }

    private func local(_ agent: TestAgent, _ path: String, _ body: String) async throws -> BackfillAPI.Local {
        try WindowAPI.decoder.decode(BackfillAPI.Local.self, from: try await agent.send("POST", path, body: Data(body.utf8), origin: nil).data)
    }

    private func backfill(_ agent: TestAgent) async throws -> BackfillAPI.State {
        try WindowAPI.decoder.decode(BackfillAPI.State.self, from: try await agent.get(BackfillAPI.state).data)
    }

    private func put(_ agent: TestAgent, images: Bool, videos: Bool) async throws -> TestAgent.Reply {
        let list = { (on: Bool) in JSONValue.array(on ? [.string("x")] : []) }
        let body = try JSONValue.object(["media_download": .object(["enabled": .bool(true), "images": list(images), "videos": list(videos)])]).encoded()
        return try await agent.send("PUT", SettingsAPI.settings, body: body, origin: nil)
    }

    private func until(_ condition: () throws -> Bool) async throws {
        for _ in Patience() { guard !(try condition()) else { break }; try await Task.sleep(for: .milliseconds(25)) }
        #expect(try condition())
    }
}
