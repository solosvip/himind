import Foundation
import Shared
import Testing
@testable import Agent

// GitHub 的项目从插件交给后台（GitHub这条线第 02 张）：一个项目一条、按项目编号认、内容.md、说明书理干净、封面怎么挑、十二个分类。
// 防：改了名存成两份；登录凭证落进资料库；说明书里露出网页代码、一排徽章；赞助码当了封面；名字里带 wechat 的项目自己的截图被扔掉。
@Suite struct GitHubCollectTests {
    typealias G = FakeGitHub

    @Test("认项目主页：作者/名字这一层的才是；议题、代码文件、个人主页、GitHub 自己的页、别的网站都不是")
    func links() {
        for address in [G.url, G.url + "/", G.url + ".git", G.url + "?tab=readme-ov-file#install", "http://www.github.com/made-up-author/tiny-lamp"] {
            #expect(GitHubLink(address)?.url == G.url, "\(address)")
        }
        for address in [G.url + "/issues/3", G.url + "/blob/main/README.md", "https://github.com/made-up-author", "https://github.com/topics/swift",
                        "https://github.com/settings/profile", "https://gist.github.com/made-up-author/tiny-lamp",
                        "https://example.com/made-up-author/tiny-lamp"] {
            #expect(GitHubLink(address) == nil, "\(address)")
        }
    }

    @Test("收成一条：来源 GitHub，编号是项目编号，作者是挂在谁名下、头像要大一点的；再存说存过了")
    func collects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", G.collect())
        #expect(reply.status == 200 && reply.body["status"].string == "accepted", "\(reply.body)")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("github") && item["source_id"] == .text(G.id) && item["url"] == .text(G.url))
        #expect(try agent.rows("SELECT lead FROM items") == [[.text(G.name)]])
        #expect(item["author_id"] == .text("7001") && item["author_handle"] == .text(G.owner))
        #expect(item["folder"]?.text?.hasPrefix("收藏/GitHub/@made-up-author/") == true, "\(String(describing: item["folder"]))")
        let avatars = try agent.rows("SELECT source, author_id, url FROM avatars")
        #expect(avatars == [[.text("github"), .text("7001"), .text("https://avatars.githubusercontent.com/u/7001?v=4&s=160")]], "\(avatars)")
        #expect(try await agent.post("/v1/collect", G.collect()).body["status"].string == "already_collected")
        #expect(try agent.items().count == 1)
    }

    @Test("内容.md：开头是资料，下面名字、原简介、说明书全文；徽章、链接记号、复制按钮、页内跳转不在，仓库里的地址补全，视频留一条链接")
    func contents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", G.collect())
        #expect(try text(agent) == """
            ---
            来源: GitHub
            作者: "made-up-author"
            语言: "Swift"
            许可证: "MIT"
            星标: 1234
            话题: "lamp、command-line"
            官网: https://lamp.example.com
            保存: 2026-11-10 09:00
            链接: https://github.com/made-up-author/tiny-lamp
            ---

            # tiny-lamp

            一盏编出来的小台灯，命令行里开关

            ## 说明书

            ### 小台灯

            ![](https://github.com/made-up-author/tiny-lamp/raw/main/docs/shot.png)

            先看[用法](https://github.com/made-up-author/tiny-lamp/blob/main/docs/guide.md)，再跳到怎么装。

            #### 怎么装

            ```
            brew install tiny-lamp
            tiny-lamp on
            ```

            | 命令 | 做什么 |
            | --- | --- |
            | `on` | 开灯 |

            还有几句

            折起来的一段话。

            - ☑ 能开
            - ☐ 能调亮

            [视频](https://github.com/user-attachments/assets/0001)

            """)
    }

    @Test("没写的不写那一行：没有说明书、简介、语言、许可证认不出的照收；归档了的写明")
    func bare() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let raw = G.project(extra: ["license": .string("NOASSERTION"), "archived": .bool(true), "topics": .array([])],
                            without: ["readme", "description", "language", "website", "stars", "cover", "avatar", "owner_id"])
        #expect(try await agent.post("/v1/collect", G.collect(raw: raw)).status == 200)
        #expect(try text(agent) == """
            ---
            来源: GitHub
            作者: "made-up-author"
            状态: 已归档，作者不再更新
            保存: 2026-11-10 09:00
            链接: https://github.com/made-up-author/tiny-lamp
            ---

            # tiny-lamp

            """)
        #expect(try agent.items().first?["author_id"] == .text(G.owner), "没读到作者编号的拿名字顶上")
    }

    @Test("改了名、转给别人的还是同一条，重新抓取以后名字、作者、链接跟着换；别人重用了旧名字的是另一条")
    func renamed() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", G.collect())
        let moved = G.project(owner: "another-made-up", name: "big-lamp", extra: ["owner_id": .string("7002")])
        #expect(try await agent.post("/v1/collect", G.collect(raw: moved)).body["status"].string == "already_collected")
        #expect(try await agent.post("/v1/collect", G.collect("refresh", raw: moved)).body["status"].string == "updated")
        #expect(try agent.items().count == 1)
        let item = try #require(try agent.items().first)
        #expect(item["author_handle"] == .text("another-made-up"))
        #expect(try agent.rows("SELECT lead FROM items") == [[.text("big-lamp")]])
        #expect(item["url"] == .text("https://github.com/another-made-up/big-lamp"))
        #expect(try text(agent).contains("链接: https://github.com/another-made-up/big-lamp"))

        #expect(try await agent.post("/v1/collect", G.collect(id: "900100201", raw: G.project(id: "900100201"))).body["status"].string == "accepted")
        #expect(try agent.items().count == 2)
    }

    @Test("登录着存的：交多了的凭证、看的人是谁，资料库里哪个文件都找不到")
    func credentials() async throws {
        let agent = try await TestAgent.start()
        let secret = "FAKE-CSRF-0001", viewer = "the-one-who-looks"
        let raw = G.project(extra: ["csrf_tokens": .object(["/x": .object(["post": .string(secret)])]), "uploadToken": .string(secret),
                                    "current_user": .object(["login": .string(viewer)])])
        #expect(try await agent.post("/v1/collect", G.collect(raw: raw)).status == 200)
        agent.stop(keepLibrary: true)
        defer { try? FileManager.default.removeItem(at: agent.library) }
        let files = FileManager.default.enumerator(at: agent.library, includingPropertiesForKeys: nil)?.allObjects.compactMap { $0 as? URL } ?? []
        var read = 0
        for file in files {
            guard let data = try? Data(contentsOf: file) else { continue }
            read += 1
            #expect(data.range(of: Data(secret.utf8)) == nil && data.range(of: Data(viewer.utf8)) == nil, "\(file.path)")
        }
        #expect(read > 2, "防：一个文件都没读到也算过")
    }

    @Test("列表那一行：作者、名字、简介、语言、星数、复刻数、封面；名字带不带作者、话题、说明书里的话都搜得到")
    func list() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", G.collect())
        let row = try #require(try await rows(agent, "source=github").first)
        #expect(row.authorName == G.owner && row.lead == G.name && row.summary == "一盏编出来的小台灯，命令行里开关" && row.place == "Swift")
        #expect(row.stats?.likes == 1234 && row.stats?.reposts == 56 && row.stats?.replies == nil)
        _ = try await agent.post("/v1/collect", G.collect("refresh", raw: G.project(without: ["description"])))
        let bare = try #require(try await rows(agent, "source=github").first)
        #expect(bare.summary == "" && bare.place == "Swift", "没写简介的，语言还在（防：网页认不出，那行小字只剩星数）")
        for word in ["tiny-lamp", "made-up-author/tiny-lamp", "command-line", "折起来的一段"] {
            #expect(try await rows(agent, "source=github&q=\(SearchRoutesTests.encoded(word))").count == 1, "\(word)")
        }
    }

    /// pictures 是说明书里先后几张图的地址，后面带「 64」的是写明只有 64 像素宽；picked 是该挑中的那一张
    @Test("封面：项目自己传的先用；GitHub 自动画的不算；再是说明书里第一张像样的，矢量图、小图标、赞助码不当；项目名字里带 wechat 的照用自己的截图",
          arguments: [
              (own: "https://covers.example.com/a.png", pictures: ["https://img.example.com/one.png"], picked: "https://covers.example.com/a.png"),
              (own: "https://opengraph.githubassets.com/ab/x/y", pictures: ["https://img.example.com/one.png"], picked: "https://img.example.com/one.png"),
              (own: "", pictures: ["https://img.example.com/logo.svg", "https://img.example.com/icon.png 64", "/a/b/raw/main/sponsors/x.png",
                                   "https://img.example.com/wechat-qr.png", "https://img.example.com/shot.png"], picked: "https://img.example.com/shot.png"),
              (own: "", pictures: ["/made-up-author/wechat-lamp/raw/main/shot.png"], picked: "https://github.com/made-up-author/wechat-lamp/raw/main/shot.png"),
              (own: "", pictures: [], picked: ""),
          ])
    func cover(own: String, pictures: [String], picked: String) async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let images = pictures.map { one in
            let parts = one.split(separator: " ")
            return "<img src=\"\(parts[0])\"\(parts.count > 1 ? " width=\"\(parts[1])\"" : "")/>"
        }
        let raw = G.project(name: "wechat-lamp", readme: G.readme("<p>几个字</p><p>\(images.joined())</p>"), extra: ["cover": .string(own)])
        _ = try await agent.post("/v1/collect", G.collect(raw: raw))
        let listed = try agent.rows("SELECT url FROM files WHERE listed = 1").map { $0[0].text ?? "" }
        #expect(listed == (picked.isEmpty ? [] : [picked]), "\(listed)")
    }

    @Test("说明书里的图：徽章、贡献者头像墙不放，矢量图、赞助的照放；同一张图只编一个号")
    func pictures() async throws {
        let inner = """
            <p><img src="https://camo.example.com/1" data-canonical-src="https://img.shields.io/npm/v/x"/><img src="https://contrib.rocks/image?repo=a/b"/>\
            <img src="https://github.com/made-up-author/tiny-lamp/actions/workflows/ci.yml/badge.svg"/><img src="https://img.example.com/arch.svg"/>\
            <img src="https://img.example.com/sponsor.png"/><img src="https://img.example.com/arch.svg"/></p>
            """
        let link = try #require(GitHubLink(G.url))
        let images = NumberedImages()
        let readme = try GitHubReadme(G.readme(inner), of: link) { images.name($0) }
        #expect(images.order == ["https://img.example.com/arch.svg", "https://img.example.com/sponsor.png"], "\(images.order)")
        #expect(readme.lines.filter { !$0.isEmpty } == ["![](1.webp)", "![](2.webp)", "![](1.webp)"], "\(readme.lines)")
        #expect(readme.cover == nil)
    }

    @Test("说明书里的图和视频：直接传到 GitHub 的换成长久有效的地址（防：页面上那个五分钟就过期，过后全是空的）；只指到图自己的链接不留，作者写的留着")
    func lasting() async throws {
        let id = "0a1b2c3d-1111-4222-8333-abcdef012345"
        let pasted = "https://private-user-images.githubusercontent.com/1234/5678-\(id)"
        let inner = """
            <p><a target="_blank" href="\(pasted).png?jwt=aa.bb"><img src="\(pasted).png?jwt=aa.bb"/></a></p>\
            <p><a target="_blank" href="https://camo.example.com/2">\
            <img src="https://camo.example.com/2" data-canonical-src="https://img.example.com/one.png"/></a></p>\
            <p><a href="https://lamp.example.com"><img src="/made-up-author/tiny-lamp/blob/main/two.png"/></a></p>\
            <video src="\(pasted).mp4?jwt=cc.dd"></video>
            """
        let readme = try GitHubReadme(G.readme(inner), of: try #require(GitHubLink(G.url))) { $0 }
        #expect(readme.lines.filter { !$0.isEmpty } == [
            "![](https://github.com/user-attachments/assets/\(id))",
            "![](https://img.example.com/one.png)",
            "[![](https://github.com/made-up-author/tiny-lamp/raw/main/two.png)](https://lamp.example.com)",
            "[视频](https://github.com/user-attachments/assets/\(id))",
        ], "\(readme.lines)")
        #expect(readme.cover == "https://github.com/user-attachments/assets/\(id)")
    }

    @Test("封面没勾下载也存一份，说明书里的图照「下载媒体」；取不到的封面照没图的排（防：别的网站不许引用，画一大块空白）")
    func coverStored() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: false, sources: []))
        let readme = G.readme("<p><img src=\"\(images.url("/photo/640x360.jpg"))\"/></p>")
        _ = try await agent.post("/v1/collect", G.collect(raw: G.project(readme: readme, extra: ["cover": .string(images.url("/photo/1280x640.jpg"))])))
        await agent.downloaded()
        #expect(try await rows(agent, "source=github").first?.media.first?.thumb?.hasPrefix("himind://files/thumb/") == true)
        #expect(images.requests("/photo/640x360.jpg") == 0, "说明书里的图照旧不下")
        #expect(try !text(agent).contains("1280x640"), "封面不在说明书里，不写进内容.md")

        let broken = G.project(readme: G.readme("<p>只有字</p>"), extra: ["cover": .string(images.url("/missing.jpg"))])
        _ = try await agent.post("/v1/collect", G.collect("refresh", raw: broken))
        await agent.downloaded()
        let row = try #require(try await rows(agent, "source=github").first)
        #expect(row.media.isEmpty, "\(row.media)")
    }

    @Test("缺东西的拒收，说清缺什么")
    func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        func error(_ body: JSONValue) async throws -> String? { try await agent.post("/v1/collect", body).body["error"].string }
        #expect(try await error(G.collect(kind: "article")) == "GitHub 的收件请求只能是项目")
        #expect(try await error(G.collect(raw: G.project(without: ["id"]))) == "GitHub 项目缺编号，请刷新页面后重试")
        #expect(try await error(G.collect(raw: G.project(without: ["name"]))) == "GitHub 项目缺作者或名字，请刷新页面后重试")
        #expect(try await error(G.collect(id: "1")) == "收件请求的编号和 GitHub 项目的编号对不上")
        #expect(try await error(G.collect(raw: G.project(readme: "<article><p>没关上</article>"))) == "项目的说明书读不懂，请刷新页面后重试")
        #expect(try agent.items().isEmpty)
    }

    @Test("存进第一个项目时建好十二个分类，名字、先后、图标、说明都在，别的来源那套不多出来；删光了再存不再建")
    func categories() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeWeb.collect())
        #expect(try await listed(agent).isEmpty, "防：没存过项目的人也看见十二个空分类")
        _ = try await agent.post("/v1/collect", G.collect())
        let made = try await listed(agent)
        #expect(made.map(\.name) == ["AI 与智能工具", "开发与编程", "设计与创作", "内容与媒体", "数据与分析", "自动化与效率", "运维与部署", "安全与隐私",
                                     "学习与资源", "SKILL", "提示词", "其他"])
        #expect(made.allSatisfy { $0.source == "github" && $0.note?.isEmpty == false }, "\(made)")
        #expect(made.first { $0.name == "内容与媒体" }?.icon == "play")
        for one in made {
            let reply = try await agent.send("POST", CategoryAPI.remove, body: Data(#"{"id":\#(one.id)}"#.utf8), origin: nil)
            #expect(reply.status == 200)
        }
        _ = try await agent.post("/v1/collect", G.collect(id: "900100202", raw: G.project(name: "third-lamp", id: "900100202")))
        #expect(try await listed(agent).isEmpty)
    }

    @Test("手机发来、在收件箱里等着的项目链接：在 Chrome 里存成 GitHub 项目就划掉；早就存过的，打开那一页也划掉")
    func inbox() async throws {
        let short = try FakeShortLinks.start()
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(shortLinks: short.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); short.stop() }
        _ = try await PhoneInboxTests.turn(agent, true)
        phone.put("这个不错 \(G.url)?utm_source=share")
        try await PhoneInboxTests.waitUntil { try await XhsInboxTests.list(agent).count == 1 }
        _ = try await agent.post("/v1/collect", G.collect())
        #expect(try await XhsInboxTests.list(agent).isEmpty, "防：himind 还没收到、用户先在 Chrome 里存了，名单上那一条永远划不掉")

        let other = "https://github.com/made-up-author/second-lamp"
        phone.put(other)
        try await PhoneInboxTests.waitUntil { try await XhsInboxTests.list(agent).count == 1 }
        let waiting = WaitingLinks(library: agent.agent.library)
        await waiting.seen(.github, articles: [G.id], pageURL: G.url)
        #expect(try await XhsInboxTests.list(agent).count == 1, "打开的是别的项目，不划")
        await waiting.seen(.github, articles: ["900100203"], pageURL: other + "?tab=readme-ov-file")
        #expect(try await XhsInboxTests.list(agent).isEmpty, "地址后面带着尾巴的也认得是那个项目")
    }

    // MARK: - 小工具

    private func text(_ agent: TestAgent) throws -> String {
        try agent.contents(try #require(try agent.items().first?["folder"]?.text))
    }

    private func rows(_ agent: TestAgent, _ query: String) async throws -> [WindowAPI.Item] {
        try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?limit=10&\(query)").data).items
    }

    /// 窗口拿到的名单里 GitHub 这一套
    private func listed(_ agent: TestAgent) async throws -> [CategoryAPI.Category] {
        let reply = try await agent.get(CategoryAPI.categories)
        return try WindowAPI.decoder.decode(CategoryAPI.Categories.self, from: reply.data).categories.filter { $0.source == "github" }
    }
}
