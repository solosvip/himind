import Foundation
import Shared
import Testing
@testable import Agent

// 普通网页从插件交给后台（网页这条线第 02 张）：一个网址一条、作者是网站、内容.md、列表那一行、搜得到、下图带来路。
// 防：同一篇从不同地方点进来存成两份；网页没写的作者、时间编一个；没认出正文的整条不收；图没带来路下不下来。
@Suite struct WebCollectTests {
    typealias W = FakeWeb
    static let folder = "收藏/网页/@blog.example.com/2026-12-15 编的一篇：笔记写短一点"

    @Test("认同一条：去掉跟踪的尾巴和页内锚点，单页网站的地址留着，和插件照同一份样例")
    func links() throws {
        struct Samples: Decodable {
            struct Link: Decodable { let address: String; let key: String?; let url: String?; let host: String? }
            let links: [Link]
        }
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WebLinks.json")
        let samples = try JSONDecoder().decode(Samples.self, from: Data(contentsOf: file)).links
        #expect(samples.count > 8)
        for sample in samples {
            let link = WebLink(sample.address)
            #expect(link?.key == sample.key && link?.url == sample.url && link?.host == sample.host, "\(sample.address) → \(String(describing: link))")
        }
    }

    @Test("收成一条：来源网页，作者是网站（编号用域名，名字用网站自己写的），网站图标照头像下；带着尾巴再存还是这一条")
    func collects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let icon = "https://blog.example.com/icon.png"
        let reply = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["icon": .string(icon)])))
        #expect(reply.status == 200 && reply.body["status"].string == "accepted")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("web") && item["source_id"] == .text(W.key) && item["url"] == .text(W.url))
        #expect(item["author_id"] == .text("blog_example_com") && item["author_handle"] == .text("blog.example.com") && item["folder"] == .text(Self.folder))
        let avatars = try agent.rows("SELECT source, author_id, url FROM avatars")
        #expect(avatars == [[.text("web"), .text("blog_example_com"), .text(icon)]], "\(avatars)")

        let again = try await agent.post("/v1/collect", W.collect(raw: W.page(url: W.url + "?utm_source=mail#why")))
        #expect(again.body["status"].string == "already_collected")
        #expect(try agent.items().count == 1)
    }

    @Test("内容.md：开头网站、作者、发布时间、链接，下面标题和正文；网页没写作者、时间的不写那一行，也不编")
    func contents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: 网页
            网站: "编的博客"
            作者: "张三"
            发布: 2026-12-15 20:00
            保存: 2026-11-10 09:00
            链接: https://blog.example.com/posts/small-notes
            ---

            # 编的一篇：笔记写短一点

            记笔记要**写短**，见[这一篇](https://example.com/more)。

            ![](https://img.example.com/one.png)

            ### 为什么

            - 找得到
            - 看得完

            """)

        let bare = W.page(url: "https://bare.example.com/a", title: "", without: ["site", "author", "published", "description"])
        #expect(try await agent.post("/v1/collect", W.collect(id: "bare.example.com/a", raw: bare)).status == 200)
        let folder = try #require(try agent.items().first { $0["source_id"] == .text("bare.example.com/a") }?["folder"]?.text)
        let text = try agent.contents(folder)
        #expect(text.contains("网站: \"bare.example.com\"") && text.contains("# bare.example.com"), "没写名字、标题的拿域名顶上：\(text)")
        #expect(!text.contains("作者:") && !text.contains("发布:"), "没写的不编：\(text)")
    }

    @Test("没认出正文的照收：写整页的字，开头注明；一个字都没有的也收下标题")
    func wholePage() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let raw = W.page(extra: ["content": .string(W.xhtml("<p>菜单</p><p>今天的看板</p>")), "recognized": .bool(false)])
        _ = try await agent.post("/v1/collect", W.collect(raw: raw))
        let text = try agent.contents(Self.folder)
        #expect(text.contains("\n" + WebContents.wholePageLine + "\n---") && text.contains("今天的看板"))
        #expect(try await saved(agent).page == .init(byline: "张三", published: Date(timeIntervalSince1970: TimeInterval(W.published)), recognized: false))

        let empty = W.page(url: "https://empty.example.com/", extra: ["content": .string("")])
        #expect(try await agent.post("/v1/collect", W.collect(id: "empty.example.com/", raw: empty)).status == 200)
    }

    @Test("列表那一行：标题、简介、网站名、封面；没写封面的排一件原版截图（拍不成退回正文第一张图），没写简介的用正文开头；正文里的话搜得到")
    func list() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["cover": .string("https://img.example.com/cover.png")])))
        var row = try #require(try await rows(agent, "source=web").first)
        #expect(row.authorName == "编的博客" && row.lead == "编的一篇：笔记写短一点" && row.summary == "一句话说说为什么要写短")
        #expect(try listed(agent) == ["https://img.example.com/cover.png"], "列表画网页自己的封面")
        #expect(try !agent.contents(Self.folder).contains("cover.png"), "封面不在正文里，不写进内容.md")

        _ = try await agent.post("/v1/collect", W.collect("refresh", raw: W.page(without: ["description"])))
        row = try #require(try await rows(agent, "source=web").first)
        #expect(try listed(agent) == [CoverShot.address(fallback: "https://img.example.com/one.png")] && row.summary?.hasPrefix("记笔记要写短") == true)
        let word = try #require("看得完".addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        #expect(try await rows(agent, "source=web&q=\(word)").count == 1, "正文里的话搜得到")
    }

    @Test("列表那一张关着下载也存一份，正文的图照旧不下；原网站拿不到、又拍不成、正文没图的照没图的排（防：有的网站不许别处引用，画原地址是一大块空白）")
    func cover() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        func page(cover: String) -> JSONValue {
            W.page(extra: ["cover": .string(images.url(cover)), "content": .string(W.content(image: images.url("/photo/640x360.jpg")))])
        }
        _ = try await agent.post("/v1/collect", W.collect(raw: page(cover: "/photo/1200x630.jpg")))
        await agent.downloaded()
        var row = try #require(try await rows(agent, "source=web").first)
        #expect(row.media.first?.thumb?.hasPrefix("himind://files/thumb/") == true, "\(row.media)")
        #expect(images.requests("/photo/640x360.jpg") == 0, "正文的图照旧不下")

        let bare = W.page(extra: ["cover": .string(images.url("/missing.jpg")), "content": .string(W.xhtml("<p>只有字</p>"))])
        _ = try await agent.post("/v1/collect", W.collect("refresh", raw: bare))
        await agent.downloaded()
        row = try #require(try await rows(agent, "source=web").first)
        #expect(row.media.isEmpty, "\(row.media)")
    }

    @Test("以前只记了原地址的列表那一张：下回开后台补上，只补这一回")
    func coversStoredLater() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        let cover = images.url("/photo/1200x630.jpg")
        _ = try await agent.post("/v1/collect", W.collect(raw: W.page(extra: ["cover": .string(cover)])))
        await agent.downloaded()
        // 这一版以前收的样子：只记着原地址
        try agent.sql("UPDATE files SET state = 'remote', thumbnail = 0, thumbnail_version = NULL")
        try agent.sql("DELETE FROM settings WHERE key = 'web_covers_stored'")
        #expect(try await rows(agent, "source=web").first?.media.isEmpty == true, "没存着的不画原地址")
        agent.stop(keepLibrary: true)

        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        // 开后台以后过一小会儿才去补，这时问「下完没有」会当成没活、马上就回：等到它真的出来
        try await PhoneInboxTests.waitUntil { try await rows(again, "source=web").first?.media.first?.thumb != nil }
        #expect(try await rows(again, "source=web").first?.media.first?.thumb?.hasPrefix("himind://files/thumb/") == true)
        #expect(try again.rows("SELECT value FROM settings WHERE key = 'web_covers_stored'") == [[.text("1")]])
    }

    @Test("图照「下载媒体」网页那一行下，带上是从哪个网站来的；下好了内容.md 指本机")
    func images() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, sources: [Source.web.id]))
        let raw = W.page(extra: ["content": .string(W.content(image: images.url("/photo/640x360.jpg")))])
        _ = try await agent.post("/v1/collect", W.collect(raw: raw))
        await agent.downloaded()
        #expect(try agent.contents(Self.folder).contains("![](图片/1.webp)"))
        #expect(images.referers() == ["https://blog.example.com/"], "不带来路，不少网站不给图；也不把看的是哪一页说出去")
        #expect(try await saved(agent).text?.contains("himind://files/item/") == true, "详情的正文指本机那一份")
    }

    @Test("缺东西的拒收，说清缺什么")
    func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        func error(_ body: JSONValue) async throws -> String? { try await agent.post("/v1/collect", body).body["error"].string }
        #expect(try await error(W.collect(kind: "tweet")) == "网页的收件请求只能是文章")
        #expect(try await error(W.collect(raw: W.page(url: "file:///tmp/a.html"))) == "网页缺网址，请刷新页面后重试")
        #expect(try await error(W.collect(raw: W.page(without: ["content"]))) == "网页缺正文，请刷新页面后重试")
        #expect(try await error(W.collect(raw: W.page(extra: ["content": .string("<p>没关上")]))) == "网页的正文读不懂，请刷新页面后重试")
        #expect(try await error(W.collect(id: "别的")) == "收件请求的编号和网页的网址对不上，请更新插件和 himind 后重试")
        #expect(try agent.items().isEmpty)
    }

    // MARK: - 小工具

    /// 列表那一行画的是哪个地址的图
    private func listed(_ agent: TestAgent) throws -> [String?] {
        try agent.rows("SELECT url FROM files WHERE listed = 1").map { $0[0].text }
    }

    private func rows(_ agent: TestAgent, _ query: String) async throws -> [WindowAPI.Item] {
        try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?limit=10&\(query)").data).items
    }

    private func saved(_ agent: TestAgent) async throws -> SavedArticle.Reply {
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        return try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=\(id)").data)
    }
}
