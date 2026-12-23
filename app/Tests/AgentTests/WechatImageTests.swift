import Foundation
import Shared
import Testing
@testable import Agent

// 公众号的图照下载设置下（公众号这条线第 04 张，后台这一半）：微信不让外站引用文章里的图，带外站来源网址去要时回一张
// 「未经允许不可引用」的占位图，状态码照样是成功。himind 下图不带来源网址；万一还是拿到占位图（按内容认，或者回的头里写着被拦了），
// 当没拿到记下来，不当原图存。假图片服务回原图、占位图、头里写着被拦的图、出错、没有了几种。
// 第一条照设置不下（只记地址），存下以后点这一篇的「下载」（单独下载）；第二条在设置「下载媒体」里勾上公众号的图片，存下就下，走的是同一个下载工人。
// 防：占位图当原图存进资料库，以为存好了其实是占位图；下载时带了来源网址；头像、导出、看大图拿到占位图照样存下或给出去。
@Suite struct WechatImageTests {
    typealias W = FakeWechat

    @Test("下好的存成图；占位图、头里写着被拦的、出错的记成没下成，原因写给人看；头像是占位图也一样；下载不带来源网址；原网站没有了的写原地址")
    func downloads() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        images.failNext("/photo/90x60.jpg", times: 10)
        let paths = ["/photo/120x80.jpg", "/wechat/placeholder.jpg", "/wechat/banned/120x80.jpg", "/photo/90x60.jpg", "/missing.jpg"]
        let body = paths.map { "<p><img src=\"\(images.url($0))\"/></p>" }.joined()
        let raw = W.article(page: W.page(body: body), cover: images.url("/photo/300x128.jpg"), avatar: images.url("/wechat/placeholder.jpg"))
        _ = try await agent.post("/v1/collect", W.collect(raw: raw))
        await agent.downloaded()
        #expect(try agent.rows("SELECT DISTINCT state FROM files") == [[.text("remote")]])
        #expect(try await agent.send("POST", MediaAPI.download, body: Data(#"{"ids": [1]}"#.utf8), origin: nil).status == 200)
        await agent.downloaded()

        // 1 是封面，2～6 是正文里的五张
        let files = try agent.rows("SELECT name, state, error FROM files ORDER BY name")
        #expect(files.map { $0[0].text } == ["1.webp", "2.webp", "3.webp", "4.webp", "5.webp", "6.webp"])
        #expect(files.map { $0[1].text } == ["done", "done", "failed", "failed", "failed", "gone"])
        #expect(files[2][2].text == Placeholders.reason && files[3][2].text == Placeholders.reason)
        #expect(files[4][2].text == "下载时原网站出错（500）")
        #expect(try agent.rows("SELECT state, error FROM avatars") == [[.text("failed"), .text(Placeholders.reason)]])

        let folder = agent.library.appending(path: try #require(try agent.rows("SELECT folder FROM items").first?[0].text))
        let stored = try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "图片").path).sorted()
        #expect(stored == ["1.webp", "2.webp"])
        #expect(images.referers().isEmpty)

        // 下好的写 图片/ 里的，原网站没有了的写原地址（内容.md 和原版一样）
        let contents = try String(contentsOf: folder.appending(path: "内容.md"), encoding: .utf8)
        let original = try String(contentsOf: folder.appending(path: "原版.html"), encoding: .utf8)
        for page in [contents, original] {
            #expect(page.contains("图片/2.webp") && page.contains(images.url("/missing.jpg")) && !page.contains("图片/6.webp"))
        }
    }

    @Test("勾了公众号的图片：存下就下；在下的、没下成的，原版和内容.md 写原地址（刚存下马上看不裂图），都不在下了改回本地路径，没下成的照旧写原地址")
    func downloadsWhenTicked() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [Source.wechat.id], videos: []))
        images.hold("/photo/120x80.jpg")
        let body = ["/photo/120x80.jpg", "/wechat/placeholder.jpg"].map { "<p><img src=\"\(images.url($0))\"/></p>" }.joined()
        let raw = W.article(page: W.page(body: body), cover: images.url("/photo/300x128.jpg"), avatar: images.url("/photo/40x40.jpg"))
        _ = try await agent.post("/v1/collect", W.collect(raw: raw))
        let folder = agent.library.appending(path: try #require(try agent.rows("SELECT folder FROM items").first?[0].text))
        let pages = { try ["内容.md", "原版.html"].map { try String(contentsOf: folder.appending(path: $0), encoding: .utf8) } }

        // 2 还卡着没给（3 是占位图，没下成也一样）：两份都写原地址，没有指到还不在的本地图
        for page in try pages() {
            #expect(page.contains(images.url("/photo/120x80.jpg")) && page.contains(images.url("/wechat/placeholder.jpg")))
            #expect(!page.contains("图片/2.webp") && !page.contains("图片/3.webp"))
        }
        images.release("/photo/120x80.jpg")
        await agent.downloaded()
        #expect(try agent.rows("SELECT name, state FROM files ORDER BY name").map { $0[1].text } == ["done", "done", "failed"])
        for page in try pages() {
            #expect(page.contains("图片/2.webp") && !page.contains(images.url("/photo/120x80.jpg")))
            #expect(page.contains(images.url("/wechat/placeholder.jpg")) && !page.contains("图片/3.webp"))
        }
    }

    @Test("只拿不存的那条路（导出、看大图要只记了地址的图）拿到占位图、头里写着被拦的也当没拿到，什么都不写；同样 140×140 的普通图照拿")
    func fetchOnly() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let target = TestTemp.root.appending(path: "himind-placeholder-\(UUID().uuidString).webp")
        defer { try? FileManager.default.removeItem(at: target) }
        for path in ["/wechat/placeholder.jpg", "/wechat/banned/120x80.jpg"] {
            await #expect(throws: MediaFetcher.Failure.self) {
                try await agent.agent.downloads.fetcher.fetch(images.url(path), kind: .image, quality: 80, to: target)
            }
            #expect(!FileManager.default.fileExists(atPath: target.path))
        }
        try await agent.agent.downloads.fetcher.fetch(images.url("/photo/140x140.jpg"), kind: .image, quality: 80, to: target)
        #expect(FileManager.default.fileExists(atPath: target.path))
    }
}
