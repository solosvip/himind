import Foundation
import ImageIO
import Testing
@testable import Agent

// 图片存到本地（第 1 段第 04 张工单，规格「收件与处理流水线」）：每个检查开一个后台和一个本机的假图片服务，
// 喂带图的推文，等后台下完，看 图片/、.头像/、缓存/缩略图/ 里有什么，核心库里怎么记的。
@Suite struct DownloadTests {
    typealias T = FakeTweets
    static let folder = "收藏/X/@tester/2026-10-22 虚构推文 100"

    @Test("图片下到本地：原尺寸 WebP、质量照设置，列表里显示的有缩略图") func savesImages() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        let tweets = [
            tweet("100", [photo(images.url("/photo/1600x900.jpg")), photo(images.url("/photo/800x600.png"))]),
            tweet("101", handle: "alice", replyTo: "100", [photo(images.url("/photo/500x500.jpg"))]),
        ]
        _ = try await agent.post("/v1/collect", T.collect(root: "100", tweets))
        await agent.downloaded()

        // 防：存成了原来的 JPEG/PNG、尺寸被缩小
        for (name, size) in [("1.webp", "1600x900"), ("2.webp", "800x600"), ("3.webp", "500x500")] {
            let file = agent.library.appending(path: Self.folder).appending(path: "图片/\(name)")
            #expect(isWebP(file), "\(name)")
            #expect(pixelSize(file) == size, "\(name)")
        }
        #expect(try states(agent) == [["1.webp", "done", "", "80"], ["2.webp", "done", "", "80"], ["3.webp", "done", "", "80"]])
        // 列表只显示第一条：它的图有缩略图，按列表两倍宽（1200）缩，不够宽的原样；评论里的图没有
        #expect(pixelSize(thumbnail(agent, item: 1, "1.webp")) == "1200x675")
        #expect(pixelSize(thumbnail(agent, item: 1, "2.webp")) == "800x600")
        #expect(!FileManager.default.fileExists(atPath: thumbnail(agent, item: 1, "3.webp").path))
    }

    @Test("改了清晰度只影响之后新存的，旧的不重新压缩") func qualityOnlyForNewImages() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(images.url("/photo/1200x800.jpg"))])]))
        await agent.downloaded()
        let first = agent.library.appending(path: Self.folder).appending(path: "图片/1.webp")
        let before = try Data(contentsOf: first)

        try await agent.agent.library.setImageQuality(95)
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [tweet("200", [photo(images.url("/photo/1200x800.jpg"))])]))
        await agent.downloaded()

        let second = agent.library.appending(path: "收藏/X/@tester/2026-10-22 虚构推文 200").appending(path: "图片/1.webp")
        #expect(try Data(contentsOf: first) == before)
        #expect(try Data(contentsOf: second).count > before.count)  // 同一张图，质量高的大
        #expect(try agent.rows("SELECT quality FROM files ORDER BY item_id") == [[.integer(80)], [.integer(95)]])
        // 滑块只有 70～95：超出的按两头算
        try await agent.agent.library.setImageQuality(50)
        #expect(try await agent.agent.library.imageQuality() == 70)
    }

    @Test("动图原样存成 MP4，缩略图取第一帧；头像每人一份，换了就换新的") func clipsAndAvatars() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        let first = [tweet("100", avatar: images.url("/photo/200x200.jpg"), [gif(images.url("/clip.mp4"))]),
                     tweet("101", handle: "alice", replyTo: "100", avatar: images.url("/photo/100x100.jpg"), [])]
        _ = try await agent.post("/v1/collect", T.collect(root: "100", first))
        await agent.downloaded()

        let clip = agent.library.appending(path: Self.folder).appending(path: "图片/1.mp4")
        let served = try await TestHTTP.session.data(from: URL(string: images.url("/clip.mp4"))!).0
        #expect(try Data(contentsOf: clip) == served)  // 防：动图被转码、存成封面那张静态图
        #expect(pixelSize(thumbnail(agent, item: 1, "1.mp4")) == "64x48")
        let avatars = agent.library.appending(path: "收藏/X/.头像")
        #expect(pixelSize(avatars.appending(path: "u-tester.webp")) == "200x200")
        #expect(pixelSize(avatars.appending(path: "u-alice.webp")) == "100x100")

        // 再存到他的推文时头像换了：换成新的；没换的不重新下载
        let changed = [tweet("100", avatar: images.url("/photo/400x400.jpg"), [gif(images.url("/clip.mp4"))]),
                       tweet("101", handle: "alice", replyTo: "100", avatar: images.url("/photo/100x100.jpg"), [])]
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", changed))
        await agent.downloaded()
        #expect(pixelSize(avatars.appending(path: "u-tester.webp")) == "400x400")
        #expect(images.requests("/photo/100x100.jpg") == 1)
        #expect(images.requests("/clip.mp4") == 2)  // 上面自己要过一次
    }

    @Test("下载失败记原因，重试能成功；冒充视频的网页不存") func failuresAndRetry() async throws {
        let (agent, images) = try await start()
        images.failNext("/photo/300x300.jpg", times: 1)
        let tweets = [tweet("100", [photo(images.url("/photo/300x300.jpg")), photo(images.url("/missing.jpg")), gif(images.url("/page.mp4"))])]
        _ = try await agent.post("/v1/collect", T.collect(root: "100", tweets))
        await agent.downloaded()
        #expect(try states(agent) == [
            ["1.webp", "failed", "下载时原网站出错（500）", ""],
            ["2.webp", "gone", "原网站上已没有此文件（404），原内容可能已被删除", ""],  // 媒体下载第 01 张：拿不到了，不再试
            ["3.mp4", "failed", "下载的内容不是视频（text/html）", ""],
        ])
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: Self.folder).appending(path: "内容.md").path))

        // 重开后台：失败的自动再试一次，这次那边好了的就存下了
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { stop(again, images) }
        try await waitUntil { try states(again).first?[1] == "done" }
        await again.downloaded()
        #expect(try states(again).map { $0[1] } == ["done", "gone", "failed"])
        #expect(pixelSize(again.library.appending(path: Self.folder).appending(path: "图片/1.webp")) == "300x300")
        #expect(!FileManager.default.fileExists(atPath: again.library.appending(path: Self.folder).appending(path: "图片/3.mp4").path))
    }

    @Test("重新抓取后编号往后挪：已存的图改名对上，不重新下载") func renumbersWithoutDownloadingAgain() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        let root = tweet("100", [photo(images.url("/photo/100x100.jpg"))])
        let comment = tweet("102", handle: "alice", replyTo: "100", [photo(images.url("/photo/300x300.jpg"))])
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [root, comment]))
        await agent.downloaded()

        // 作者接着发了一条带图的（推文串排在评论前面）：评论的图从 2 号变成 3 号
        let thread = tweet("101", replyTo: "100", [photo(images.url("/photo/200x200.jpg"))])
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [root, thread, comment]))
        await agent.downloaded()

        let folder = agent.library.appending(path: Self.folder).appending(path: "图片")
        #expect(pixelSize(folder.appending(path: "1.webp")) == "100x100")
        #expect(pixelSize(folder.appending(path: "2.webp")) == "200x200")
        #expect(pixelSize(folder.appending(path: "3.webp")) == "300x300")  // 防：md 里的 3 号指到别的图
        #expect(images.requests("/photo/300x300.jpg") == 1)
        #expect(try agent.contents(Self.folder).contains("  ![](图片/3.webp)"))
    }

    @Test("下载途中重新抓取、编号挪了：下好的图存到新的编号下") func renumberedWhileDownloading() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        let root = tweet("100", [photo(images.url("/photo/100x100.jpg"))])
        let comment = tweet("102", handle: "alice", replyTo: "100", [photo(images.url("/photo/300x300.jpg"))])
        images.hold("/photo/300x300.jpg")
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [root, comment]))
        try await waitUntil { images.requests("/photo/300x300.jpg") == 1 }
        // 评论那张正下着：作者接着发的那条带图的进来了，评论的图从 2 号变成 3 号
        let thread = tweet("101", replyTo: "100", [photo(images.url("/photo/200x200.jpg"))])
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [root, thread, comment]))
        images.release("/photo/300x300.jpg")
        await agent.downloaded()

        let folder = agent.library.appending(path: Self.folder).appending(path: "图片")
        #expect(pixelSize(folder.appending(path: "2.webp")) == "200x200")  // 防：慢的那张按领活时的名字存，盖掉 2 号
        #expect(pixelSize(folder.appending(path: "3.webp")) == "300x300")
        #expect(images.requests("/photo/300x300.jpg") == 1)
        #expect(try states(agent).map { $0[1] } == ["done", "done", "done"])
    }

    @Test("同一张图出现两次：只下一次，两个编号都有") func sameImageTwice() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        let url = images.url("/photo/400x300.jpg")
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(url)]), tweet("101", handle: "alice", replyTo: "100", [photo(url)])]))
        await agent.downloaded()

        #expect(images.requests("/photo/400x300.jpg") == 1)
        let folder = agent.library.appending(path: Self.folder).appending(path: "图片")
        #expect(pixelSize(folder.appending(path: "1.webp")) == "400x300")
        #expect(pixelSize(folder.appending(path: "2.webp")) == "400x300")
        #expect(try states(agent) == [["1.webp", "done", "", "80"], ["2.webp", "done", "", "80"]])
        #expect(FileManager.default.fileExists(atPath: thumbnail(agent, item: 1, "1.webp").path))
        #expect(!FileManager.default.fileExists(atPath: thumbnail(agent, item: 1, "2.webp").path))  // 评论里的那次不在列表里
    }

    @Test("下载途中收藏的文件夹被挪走：不在原处另建，记下原因") func folderMovedWhileDownloading() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        images.hold("/photo/100x100.jpg")
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(images.url("/photo/100x100.jpg"))])]))
        try await waitUntil { images.requests("/photo/100x100.jpg") == 1 }
        let moved = agent.library.appending(path: "收藏/X/@tester/挪走了")
        try FileManager.default.moveItem(at: agent.library.appending(path: Self.folder), to: moved)
        images.release("/photo/100x100.jpg")
        await agent.downloaded()

        #expect(try states(agent) == [["1.webp", "failed", "此收藏的文件夹不在原位置（\(Self.folder)）", ""]])
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: Self.folder).path))
    }

    @Test("头像没下成：下次存到他的推文时再下") func avatarRetried() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        images.failNext("/photo/120x120.jpg", times: 1)
        let tweets = [tweet("100", avatar: images.url("/photo/120x120.jpg"), [])]
        _ = try await agent.post("/v1/collect", T.collect(root: "100", tweets))
        await agent.downloaded()
        #expect(try agent.rows("SELECT state, error FROM avatars") == [[.text("failed"), .text("下载时原网站出错（500）")]])

        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", tweets))
        await agent.downloaded()
        #expect(try agent.rows("SELECT state, error FROM avatars") == [[.text("done"), .null]])
        #expect(pixelSize(agent.library.appending(path: "收藏/X/.头像/u-tester.webp")) == "120x120")
    }

    @Test("作者编号当文件名用：只收字母、数字、-、_") func avatarNamesAreSafe() {
        // 防：编号里带 / 或 ..，头像写到 .头像 外面去
        #expect(["1234567890", "u-tester", "a_b"].allSatisfy(DownloadRecords.isSafeFileName))
        #expect(!["", "../x", "a/b", "名字", "a b", "a.webp"].contains(where: DownloadRecords.isSafeFileName))
    }

    @Test("长图的缩略图上下各裁一点，最高 9:16；原图不裁") func tallThumbnailsCropped() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(images.url("/photo/600x2000.jpg")), photo(images.url("/photo/1250x2300.jpg"))])]))
        await agent.downloaded()

        #expect(pixelSize(thumbnail(agent, item: 1, "1.webp")) == "600x1067")
        #expect(pixelSize(thumbnail(agent, item: 1, "2.webp")) == "1200x2133")  // 先缩到 1200 宽（高 2208），再裁
        #expect(pixelSize(agent.library.appending(path: Self.folder).appending(path: "图片/1.webp")) == "600x2000")
    }

    @Test("太大的图不读：记下原因") func oversizedImageRefused() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(images.url("/photo/16400x8.png"))])]))
        await agent.downloaded()
        #expect(try states(agent) == [["1.webp", "failed", "图片尺寸过大（16400×8），无法保存", ""]])
    }

    @Test("改名没改成：不记成存好了，重新下载") func failedRenameDownloadsAgain() async throws {
        let (agent, images) = try await start()
        let root = tweet("100", [photo(images.url("/photo/100x100.jpg"))])
        let comment = tweet("102", handle: "alice", replyTo: "100", [photo(images.url("/photo/300x300.jpg"))])
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [root, comment]))
        await agent.downloaded()

        // 图片/ 改不了（例如被锁住）：评论的图该从 2 号挪到 3 号，挪不动
        let folder = agent.library.appending(path: Self.folder).appending(path: "图片")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        let thread = tweet("101", replyTo: "100", [photo(images.url("/photo/200x200.jpg"))])
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [root, thread, comment]))
        await agent.downloaded()
        // 防：核心库说 3 号存好了，3.webp 却不在（或者还是别的图）
        #expect(try states(agent).map { $0[1] } == ["done", "failed", "failed"])

        // 解开以后重开后台：重新下载，各就各位
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { stop(again, images) }
        try await waitUntil { try states(again).allSatisfy { $0[1] == "done" } }
        #expect(pixelSize(folder.appending(path: "2.webp")) == "200x200")
        #expect(pixelSize(folder.appending(path: "3.webp")) == "300x300")
        #expect(images.requests("/photo/300x300.jpg") == 3)  // 第一次、锁着时重下没存进去、解开后
    }

    @Test("缓存删掉以后，重开后台缩略图能重建") func rebuildsThumbnails() async throws {
        let (agent, images) = try await start()
        defer { images.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(images.url("/photo/1600x900.jpg")), gif(images.url("/clip.mp4"))])]))
        await agent.downloaded()
        agent.stop(keepLibrary: true)
        try FileManager.default.removeItem(at: agent.library.appending(path: "缓存"))

        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        try await waitUntil { ["1.webp", "2.mp4"].allSatisfy { FileManager.default.fileExists(atPath: thumbnail(again, item: 1, $0).path) } }
        #expect(pixelSize(thumbnail(again, item: 1, "1.webp")) == "1200x675")
        #expect(pixelSize(thumbnail(again, item: 1, "2.mp4")) == "64x48")
        #expect(images.requests("/photo/1600x900.jpg") == 1)  // 从存好的图重做，不重新下载
    }

    @Test("收件不等下载：插件先拿到回话，图片在后面慢慢下") func collectDoesNotWait() async throws {
        let (agent, images) = try await start()
        defer { stop(agent, images) }
        images.hold("/photo/100x100.jpg")
        let safety = Task { try await Task.sleep(for: .seconds(10)); images.release("/photo/100x100.jpg") }  // 万一收件等着下载，别卡死检查
        defer { safety.cancel() }
        let reply = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(images.url("/photo/100x100.jpg"))])]))
        #expect(reply.body["status"].string == "accepted")
        #expect(images.isHeld("/photo/100x100.jpg"))  // 防：图还没给，插件就已经拿到回话
        #expect(try states(agent).first?[1] == "pending")
        images.release("/photo/100x100.jpg")
        await agent.downloaded()
        #expect(try states(agent).first?[1] == "done")
    }

    @Test("X 的图要原图：图床地址加 name=orig，别的地址不动") func asksForOriginals() {
        #expect(XMedia.original("https://pbs.twimg.com/media/abc.jpg") == "https://pbs.twimg.com/media/abc.jpg?name=orig")
        #expect(XMedia.original("https://pbs.twimg.com/media/abc?format=png&name=small") == "https://pbs.twimg.com/media/abc?format=png&name=orig")
        #expect(XMedia.original("https://pbs.twimg.com/ext_tw_video_thumb/1/pu/img/a.jpg") == "https://pbs.twimg.com/ext_tw_video_thumb/1/pu/img/a.jpg")
        #expect(XMedia.original("http://127.0.0.1:8000/photo/1x1.jpg") == "http://127.0.0.1:8000/photo/1x1.jpg")
    }

    // MARK: - 小工具

    func start() async throws -> (TestAgent, FakeImageServer) {
        (try await TestAgent.start(), try FakeImageServer.start())
    }

    func stop(_ agent: TestAgent, _ images: FakeImageServer) {
        agent.stop()
        images.stop()
    }

    func tweet(_ id: String, handle: String = "tester", replyTo: String? = nil, avatar: String? = nil, _ media: [JSONValue]) -> JSONValue {
        var tweet = T.tweet(id, handle: handle, conversation: "100", replyTo: replyTo)
        if !media.isEmpty { tweet = tweet.setting(["legacy", "extended_entities"], .object(["media": .array(media)])) }
        if let avatar { tweet = tweet.setting(["core", "user_results", "result", "avatar", "image_url"], .string(avatar)) }
        return tweet
    }

    func photo(_ url: String) -> JSONValue {
        .object(["type": .string("photo"), "url": .string("https://t.co/p"), "media_url_https": .string(url)])
    }

    func gif(_ url: String) -> JSONValue {
        .object(["type": .string("animated_gif"), "url": .string("https://t.co/g"),
                 "video_info": .object(["variants": .array([.object(["content_type": .string("video/mp4"), "bitrate": .int(0), "url": .string(url)])])])])
    }

    /// 核心库里每个文件：名字、状态、失败原因、质量
    func states(_ agent: TestAgent) throws -> [[String]] {
        try agent.rows("SELECT name, state, error, quality FROM files ORDER BY item_id, name").map { row in
            row.map { $0.text ?? $0.integer.map(String.init) ?? "" }
        }
    }

    func thumbnail(_ agent: TestAgent, item: Int64, _ name: String) -> URL {
        agent.library.appending(path: "缓存/缩略图/\(item)").appending(path: (name as NSString).deletingPathExtension + ".webp")
    }

    func isWebP(_ file: URL) -> Bool {
        guard let data = try? Data(contentsOf: file), data.count > 12 else { return false }
        return data.prefix(4) == Data("RIFF".utf8) && data[8..<12] == Data("WEBP".utf8)
    }

    /// 「1600x900」
    func pixelSize(_ file: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return "\(width)x\(height)"
    }

    /// 后台刚开起来时自己去干活，等它干到这一步
    func waitUntil(_ condition: () throws -> Bool) async throws {
        for _ in Patience() {
            if try condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)")
    }
}
