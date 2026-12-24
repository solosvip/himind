import AppKit
import Foundation
import Shared
import Testing
@testable import Agent

// 没有像样封面的网页，列表那一张用存好的原版拍第一屏（网页这条线第 10 张）。
// 防：网页没给封面的照旧拿正文里随便一张图顶；网页给的图取不到就空着；以前收的补不上；电脑太忙没拍成一回就再也不拍了；
// 拍的时候连上了网；拍出一张白纸当封面。
@Suite struct WebCoverShotTests {
    typealias W = FakeWeb

    private static let words: JSONValue = .string(W.xhtml("<p>只有字</p>"))

    @Test("网页没给封面：原版到之前先拿正文第一张图顶着，原版存下以后照它拍一张换上；截图不写进内容.md")
    func noCover() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let camera = Camera()
        let agent = try await fresh(coverShot: camera.take)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["content": .string(W.content(image: images.url("/photo/160x90.jpg")))])))
        await agent.downloaded()
        #expect(camera.count == 0 && images.requests("/photo/160x90.jpg") == 1, "原版还没到：退回正文第一张图")
        #expect(try stored(agent) == "160x90")
        let before = try #require(try await thumb(agent))

        try await store(agent)
        #expect(camera.count == 1, "原版到了重拍")
        #expect(try stored(agent) == "320x168")
        let after = try #require(try await thumb(agent))
        #expect(after != before, "列表那张也换了")
        #expect(try listed(agent) == [CoverShot.address(fallback: images.url("/photo/160x90.jpg"))])
        #expect(try !agent.contents(WebCollectTests.folder).contains("2.webp"), "截图不是这一页的内容")
    }

    @Test("网页给了封面、取得到的：照旧用它，不拍")
    func ownCoverKept() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let camera = Camera()
        let agent = try await fresh(coverShot: camera.take)
        defer { agent.stop() }
        let cover = images.url("/photo/120x63.jpg")
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["cover": .string(cover)])))
        try await store(agent)
        #expect(camera.count == 0)
        #expect(try listed(agent) == [cover])
    }

    @Test("网页给的封面取不到：记一笔换成原版的截图，重新抓取也不再去要")
    func lostCover() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await fresh(coverShot: Camera().take)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["content": Self.words])))
        try await store(agent)
        let page = W.page(extra: ["cover": .string(images.url("/missing.jpg")), "content": Self.words])
        _ = try await agent.post("/v1/collect", W.collect("refresh", raw: page))
        await agent.downloaded()
        #expect(try listed(agent) == [CoverShot.address(fallback: nil)])
        #expect(try stored(agent) == "320x168")

        _ = try await agent.post("/v1/collect", W.collect("refresh", raw: page))
        await agent.downloaded()
        #expect(images.requests("/missing.jpg") == 1)
        #expect(try listed(agent) == [CoverShot.address(fallback: nil)])
    }

    @Test("没有原版、正文也没有图的：照没图的排，设置里不算没下成")
    func nothingToShow() async throws {
        let agent = try await fresh(downloadMedia: true)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["content": Self.words])))
        await agent.downloaded()
        #expect(try await row(agent).media.isEmpty)
        #expect(try agent.rows("SELECT state FROM files") == [[.text("gone")]])
    }

    @Test("以前拿正文第一张图当封面的、没有原版可拍：用本机存着的那张顶，不再去原网站要（防：原网站没了，列表原来有图的变成没图）")
    func storedFallback() async throws {
        let images = try FakeImageServer.start()
        let first = try await fresh()
        let address = images.url("/photo/160x90.jpg")
        _ = try await first.post("/v1/collect", W.collect(raw: W.page(extra: ["content": .string(W.content(image: address))])))
        await first.downloaded()
        // 这一版以前收的样子：没有截图那一件，正文第一张图存着、列表用它
        try first.sql("UPDATE files SET state = 'done', listed = 1 WHERE url = '\(address)'")
        try first.sql("UPDATE preview_media SET name = '1.webp'")
        let folder = first.library.appending(path: WebCollectTests.folder).appending(path: "图片")
        try FileManager.default.moveItem(at: folder.appending(path: "2.webp"), to: folder.appending(path: "1.webp"))
        try first.sql("DELETE FROM files WHERE url <> '\(address)'")
        try first.sql("DELETE FROM settings WHERE key = 'web_shot_covers'")
        first.stop(keepLibrary: true)
        images.stop()

        let again = try await TestAgent.start(library: first.library, coverShot: Camera().take)
        defer { again.stop() }
        await again.agent.oldCovers.value
        await again.downloaded()
        #expect(try listed(again) == [CoverShot.address(fallback: address)])
        #expect(try stored(again) == "160x90")
        #expect(try await thumb(again) != nil)
    }

    @Test("画面没画出来的（电脑太忙）：先用正文的图顶着，过会儿再拍两回；还不成的记着，下次开后台再拍")
    func missed() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await fresh()
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["content": .string(W.content(image: images.url("/photo/160x90.jpg")))])))
        try await store(agent)
        let item = try item(agent), library = agent.agent.library
        #expect(try await library.missedCovers().isEmpty, "画出来了、几乎什么都没有的不再试")

        let busy = Camera([.missed, .missed, .missed])
        let shots = CoverShots(library: library, pauses: [.milliseconds(20), .milliseconds(20)], take: busy.take)
        await shots.add(item)
        await shots.settled()
        #expect(busy.count == 3)
        #expect(try stored(agent) == "160x90")
        #expect(try await thumb(agent) != nil, "没拍成的时候列表照旧有图")
        #expect(try await library.missedCovers() == [item])
        agent.stop(keepLibrary: true)

        let camera = Camera()
        let again = try await TestAgent.start(library: agent.library, coverShot: camera.take)
        defer { again.stop() }
        await again.agent.oldCovers.value
        await again.agent.downloads.fetcher.covers.settled()
        #expect(camera.count == 1, "开后台时再拍")
        #expect(try stored(again) == "320x168")
        #expect(try await again.agent.library.missedCovers().isEmpty)

        let once = Camera([.missed])
        let later = CoverShots(library: again.agent.library, pauses: [.milliseconds(20)], take: once.take)
        await later.add(item)
        await later.settled()
        #expect(once.count == 2)
        #expect(try await again.agent.library.missedCovers().isEmpty, "过会儿再拍，拍成了")
    }

    @Test("画面没画出来、也没有图可以顶的：照没图的排，记着下次再拍；拍成了就有封面")
    func missedWithNothing() async throws {
        let camera = Camera([.missed])
        let agent = try await fresh(downloadMedia: true, coverShot: camera.take)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["content": Self.words])))
        await agent.downloaded()
        try agent.sql("UPDATE files SET state = 'pending', error = NULL")
        try writeOriginal(agent)
        await agent.agent.downloads.kick()
        await agent.downloaded()
        let item = try item(agent)
        #expect(camera.count == 1)
        #expect(try await row(agent).media.isEmpty)
        #expect(try await agent.agent.library.missedCovers() == [item])

        await agent.agent.downloads.fetcher.covers.add(item)
        await agent.agent.downloads.fetcher.covers.settled()
        #expect(try stored(agent) == "320x168")
        #expect(try await agent.agent.library.missedCovers().isEmpty)
    }

    @Test("原版到了、还没拍完后台就关了的：拍之前先记着，下次开后台接着拍；拍好了划掉")
    func notedBeforeShot() async throws {
        let agent = try await fresh(downloadMedia: true)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["content": Self.words])))
        await agent.downloaded()
        try writeOriginal(agent)
        let item = try item(agent), library = agent.agent.library, picture = try #require(FakeImageServer.image(320, 168, .png))
        #expect(try await library.missedCovers().isEmpty)
        let shots = CoverShots(library: library) { _ in
            guard let noted = try? await library.missedCovers(), noted == [item] else { return .blank }
            return .picture(picture)
        }
        await shots.add(item)
        await shots.settled()
        #expect(try stored(agent) == "320x168", "拍的时候已经记着了")
        #expect(try await library.missedCovers().isEmpty)
    }

    @Test("用户删掉了下载的图：原版换了一份也不自己拍回来")
    func removedStaysRemoved() async throws {
        let camera = Camera()
        let agent = try await fresh(coverShot: camera.take)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["content": Self.words])))
        try await store(agent)
        #expect(camera.count == 1)
        _ = try await agent.agent.library.removeDownloaded(.init(images: ["web"]), singles: true)
        try await store(agent)
        #expect(camera.count == 1)
        #expect(try await row(agent).media.isEmpty)
    }

    @Test("以前收的、网页没给封面的：开后台时照原版补拍，只补这一回")
    func oldOnes() async throws {
        let first = try await fresh()
        _ = try await first.post("/v1/collect", W.collect(raw: W.page(extra: ["content": Self.words])))
        try await store(first)
        // 这一版以前收的样子：没有截图那一件，列表没有配图
        try first.sql("DELETE FROM files")
        try first.sql("DELETE FROM preview_media")
        try first.sql("DELETE FROM settings WHERE key = 'web_shot_covers'")
        first.stop(keepLibrary: true)

        let camera = Camera()
        let again = try await TestAgent.start(library: first.library, coverShot: camera.take)
        defer { again.stop() }
        await again.agent.oldCovers.value
        #expect(camera.count == 1)
        #expect(try stored(again) == "320x168")
        #expect(try await thumb(again) != nil)
        #expect(try again.rows("SELECT value FROM settings WHERE key = 'web_shot_covers'") == [[.text("1")]])
    }

    @Test("以前收的、封面早就记成原网站没有了的：开后台时也换成截图；取得到的不动")
    func oldGoneCover() async throws {
        for (state, shot) in [("gone", true), ("done", false)] {
            let images = try FakeImageServer.start()
            defer { images.stop() }
            let cover = images.url("/photo/120x63.jpg")
            let first = try await fresh()
            _ = try await first.post("/v1/collect", W.collect(raw: W.page(extra: ["cover": .string(cover), "content": Self.words])))
            try await store(first)
            try first.sql("UPDATE files SET state = '\(state)'")
            try first.sql("DELETE FROM settings WHERE key = 'web_shot_covers'")
            first.stop(keepLibrary: true)

            let camera = Camera()
            let again = try await TestAgent.start(library: first.library, coverShot: camera.take)
            defer { again.stop() }
            await again.agent.oldCovers.value
            #expect(camera.count == (shot ? 1 : 0))
            #expect(try listed(again) == [shot ? CoverShot.address(fallback: nil) : cover])
            #expect(try stored(again) == (shot ? "320x168" : "120x63"))
        }
    }

    #if os(macOS)
    // 只在 Mac 上：真开一个网页窗口拍
    @Test("真拍一张：第一屏 1280×672，字拍进去了；原版里指着网上的图一次都不去要，网页的程序不跑；几乎什么都没有的不算数")
    @MainActor
    func realShot() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let folder = TestTemp.root.appending(path: "himind-shot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func write(_ name: String, _ body: String) throws -> URL {
            let head = "<meta charset=\"utf-8\"><meta http-equiv=\"Content-Security-Policy\" content=\"\(PagePack.policy)\">"
            let file = folder.appending(path: name)
            try Data("<html><head>\(head)</head><body>\(body)</body></html>".utf8).write(to: file)
            return file
        }
        let text = String(repeating: "<p style=\"font-size:32px\">编的一段话，拍得见就对了。</p>", count: 8)
        let picture = "<img src=\"\(images.url("/photo/640x360.jpg"))\"><iframe src=\"\(images.url("/photo/40x40.png"))\"></iframe>"
        let script = "<script>fetch(\"\(images.url("/photo/1600x900.jpg"))\");document.body.innerHTML=''</script>"
        guard case .picture(let shot) = await CoverShot.take(try write("原版.html", text + picture + script)) else {
            Issue.record("没拍成")
            return
        }
        let drawn = try #require(NSBitmapImageRep(data: shot))
        #expect(drawn.pixelsWide == 1280 && drawn.pixelsHigh == 672)
        #expect(images.requests("/photo/640x360.jpg") + images.requests("/photo/40x40.png") + images.requests("/photo/1600x900.jpg") == 0, "拍的时候不许联网")

        guard case .blank = await CoverShot.take(try write("一个字.html", "<p>一</p>")) else {
            Issue.record("几乎什么都没有的不当封面")
            return
        }
        guard case .missed = await CoverShot.take(try write("空的.html", "")) else {
            Issue.record("整张一个颜色的当没画出来，过会儿再拍")
            return
        }
    }
    #endif

    // MARK: - 小工具

    /// 假的拍照：先照 first 一个个回，用完了就回一张拍好的；记下拍过几回。拍好的那张只有 320x168：检查用的编译没优化过，转一张大图要好几秒
    private final class Camera: @unchecked Sendable {
        private let lock = NSLock()
        private var first: [CoverShot.Shot]
        private var taken = 0

        init(_ first: [CoverShot.Shot] = []) { self.first = first }

        var count: Int { lock.withLock { taken } }
        var take: CoverShot.Take {
            { [self] _ in
                lock.withLock {
                    taken += 1
                    return first.isEmpty ? .picture(FakeImageServer.image(320, 168, .png)!) : first.removeFirst()
                }
            }
        }
    }

    /// 新资料库的后台，等它自己那趟补拍先做完再交出来。机器忙时那趟会拖到后面：
    /// 把检查刚收的那条又拍一遍，或者把检查删掉的「补过了」又写回去，
    /// 再开的后台一看补过了，一张都不拍（oldOnes 在 CI 上偶发没过）
    private func fresh(downloadMedia: Bool = false, coverShot: @escaping CoverShot.Take = { _ in .blank }) async throws -> TestAgent {
        let agent = try await TestAgent.start(downloadMedia: downloadMedia, coverShot: coverShot)
        await agent.agent.oldCovers.value
        return agent
    }

    private func item(_ agent: TestAgent) throws -> Int64 {
        try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
    }

    /// 插件接着交原版，等补完、拍完。先等下载队伍把封面那一件过一遍（这时还没有原版，拍不了）：机器忙时它晚一步，
    /// 正赶上原版刚存下，自己先拍一张，原版那头又照规矩重拍一张，数出来就是两张（removedStaysRemoved 在 CI 上偶发没过）
    private func store(_ agent: TestAgent) async throws {
        await agent.downloaded()
        let item = try item(agent)
        let pack = FakeMHTML.pack([FakeMHTML.Part("text/html", FakeWeb.url, "<html><head></head><body><p>原版的字</p></body></html>")])
        let reply = try await agent.send("POST", "/v1/page?item=\(item)&width=1440&height=900", body: pack, origin: TestAgent.pluginOrigin)
        #expect(reply.status == 200, "\(reply)")
        await agent.agent.pageParts.finish(item)
        await agent.agent.downloads.fetcher.covers.settled()
        await agent.downloaded()
    }

    /// 原版直接放进文件夹，不叫谁来拍
    private func writeOriginal(_ agent: TestAgent) throws {
        try Data("<p>原版的字</p>".utf8).write(to: agent.library.appending(path: WebCollectTests.folder).appending(path: "原版.html"))
    }

    private func listed(_ agent: TestAgent) throws -> [String?] {
        try agent.rows("SELECT url FROM files WHERE listed = 1").map { $0[0].text }
    }

    /// 列表那一张存着的图多大（截图是 320x168）
    private func stored(_ agent: TestAgent) throws -> String? {
        guard let name = try agent.rows("SELECT name FROM files WHERE listed = 1 AND state = 'done'").first?[0].text else { return nil }
        let file = agent.library.appending(path: WebCollectTests.folder).appending(path: "图片").appending(path: name)
        return NSBitmapImageRep(data: try Data(contentsOf: file)).map { "\($0.pixelsWide)x\($0.pixelsHigh)" }
    }

    private func row(_ agent: TestAgent) async throws -> WindowAPI.Item {
        let data = try await agent.get("/v1/items?limit=10&source=web").data
        return try #require(try WindowAPI.decoder.decode(WindowAPI.Page.self, from: data).items.first)
    }

    private func thumb(_ agent: TestAgent) async throws -> String? { try await row(agent).media.first?.thumb }
}
