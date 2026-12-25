import Foundation
import Shared
import Testing
import UniformTypeIdentifiers
@testable import Agent

/// 没有封面的 GitHub 项目去仓库里找一张截图（第 18 张）：假 GitHub 给文件名单和文件，截图是蓝的，别的图是红的。
/// 防：拿图标、标志当封面；用户换上的被盖掉；没找到的一遍遍问，把看星标的次数用光。
@Suite struct GitHubShotTests {
    typealias G = FakeGitHub
    static let project = "\(G.owner)/\(G.name)"

    private struct Stage {
        let agent: TestAgent
        let site: FakeGitHubSite
        let clock: TestClock

        func stop() { (agent.stop(), site.stop()) }

        /// 没传封面、说明书里只有字的一个
        func collect(_ action: String = "save") async throws {
            let raw = G.project(readme: G.readme("<p>只有字</p>"), without: ["cover"])
            _ = try await agent.post("/v1/collect", G.collect(action, raw: raw))
            await agent.downloaded()
        }

        func look() async {
            await agent.agent.shotFinder.wake()
            await agent.agent.shotFinder.idle()
        }

        func covers() async throws -> [ProjectCoverAPI.Choice] {
            let saved = try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=1").data)
            return try #require(saved.project).covers
        }

        func use(_ name: String) async throws -> TestAgent.Reply {
            try await agent.post(ProjectCoverAPI.use, .object(["id": .int(1), "name": .string(name)]), origin: nil)
        }

        /// 墙上那一张是不是截图（蓝的）；画星图的是 nil
        func wallIsShot() async throws -> Bool? {
            let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=github").data)
            guard let thumb = page.items.first?.media.first?.thumb, let url = URL(string: thumb), let image = ListImage(url: url) else { return nil }
            let point = try ImageReaderTests.pixel(try await agent.get(image.requestPath).data, x: 20, y: 20)
            return point.blue > 150 && point.red < 100
        }
    }

    private func stage() async throws -> Stage {
        let site = try FakeGitHubSite.start(), clock = TestClock()
        let pace = ShotFinder.Pace(first: 0, every: 0, withKey: 0, trouble: 0.05, idle: 3600)
        return Stage(agent: try await TestAgent.start(clock: clock, gitHub: site.endpoints, downloadMedia: false, shotPace: pace), site: site, clock: clock)
    }

    private static func picture(_ color: (UInt8, UInt8, UInt8)) throws -> Data { try #require(FakeImageServer.solid(color, 800, 400, .png)) }

    @Test("仓库里挑哪张：名字带截图意思的在前，再照文件夹、离最外层多近；图标、标志、二维码、赞助商、太小太大的、源码测试依赖里的都不要") func ranks() {
        let picked = RepositoryImages.ranked([
            ("assets/flow.png", 60_000), ("docs/images/setup.png", 60_000), ("docs/usage.png", 60_000), ("assets/Demo.gif", 900_000),
            ("screenshots/night.png", 60_000), ("screenshots/day.png", 60_000), ("preview.png", 60_000), ("网站/截图/首页.webp", 60_000),
            // 下面的都不要
            ("banner.png", 60_000), ("assets/lamp-logo.png", 60_000), ("docs/app-icon-512.png", 60_000), ("screenshots/tiny.png", 10_239),
            ("screenshots/huge.gif", 10 << 20 | 1), ("docs/flow.svg", 60_000), ("docs/wechat.png", 60_000), ("docs/sponsors/acme.png", 60_000),
            ("src/assets/screenshot.png", 60_000), ("tests/screenshots/a.png", 60_000), ("node_modules/x/docs/demo.png", 60_000), ("docs/readme.md", 60_000),
        ].map { RepositoryImages.File(path: $0.0, size: $0.1) })
        #expect(picked == ["screenshots/day.png", "screenshots/night.png", "网站/截图/首页.webp", "assets/Demo.gif", "preview.png",
                           "docs/usage.png", "docs/images/setup.png", "assets/flow.png"])
    }

    @Test("找到了换上：前一张坏的换下一张；重新抓取以后还在、不再问；用户换走再换回来还是它，不用再下") func wears() async throws {
        let stage = try await stage()
        defer { stage.stop() }
        stage.site.files.list(G.id, [("assets/logo.png", 90_000), ("docs/one shot.png", 50_000), ("docs/zz.png", 50_000)])
        stage.site.files.put(Self.project, "docs/one shot.png", Data("不是图".utf8))
        stage.site.files.put(Self.project, "docs/zz.png", try Self.picture((30, 40, 220)))
        try await stage.collect()
        await stage.look()
        #expect(try await stage.wallIsShot() == true)
        let asked = ["名单 \(G.id)", "文件 docs/one shot.png", "文件 docs/zz.png"]
        #expect(stage.site.files.asked == asked)
        let covers = try await stage.covers()
        #expect(covers == [.init(name: "original", kind: .original, current: true)])
        let folder = try #require(try stage.agent.items().first?["folder"]?.text)
        #expect(try !stage.agent.contents(folder).contains("raw/HEAD"), "内容.md 里没有它：说明书里本来就没有这张")

        try await stage.collect("refresh")
        await stage.look()
        #expect(try await stage.wallIsShot() == true, "重新抓取以后还在")

        let file = TestTemp.root.appending(path: "shot-\(UUID().uuidString).png")
        try Self.picture((220, 40, 30)).write(to: file)
        _ = try await stage.agent.post(ProjectCoverAPI.add, .object(["id": .int(1), "path": .string(file.path)]), origin: nil)
        #expect(try await stage.wallIsShot() == false, "自己选的盖在上面")
        try await stage.collect("refresh")
        await stage.look()
        #expect(try await stage.wallIsShot() == false, "重新抓取、再找一遍都不动用户选的")
        #expect(try await stage.use("original").status == 200)
        #expect(try await stage.wallIsShot() == true)
        #expect(stage.site.files.asked == asked, "全程只问过一回、只下过一回")
    }

    @Test("没找到的照旧画星图，过一个月再找一回；说明书还没取来的先等等；自己有封面的从来不问") func looksAgain() async throws {
        let stage = try await stage()
        defer { stage.stop() }
        stage.site.files.list(G.id, [("docs/app-icon.png", 50_000), ("README.md", 900)])
        try await stage.collect()
        await stage.look()
        #expect(try await stage.wallIsShot() == nil)
        await stage.look()
        #expect(stage.site.files.asked == ["名单 \(G.id)"], "不一遍遍问")

        stage.site.files.list(G.id, [("docs/new.png", 50_000)])
        stage.site.files.put(Self.project, "docs/new.png", try Self.picture((30, 40, 220)))
        stage.clock.advance(seconds: 31 * 86_400)
        try stage.agent.sql("INSERT INTO github_readmes (item_id) VALUES (1)")
        await stage.look()
        #expect(stage.site.files.asked.count == 1, "说明书还没取来，里面可能有图，先等等")
        try stage.agent.sql("DELETE FROM github_readmes")
        await stage.look()
        #expect(try await stage.wallIsShot() == true)

        let own = G.project(name: "desk-fan", id: "900100201", readme: G.readme("<p>只有字</p>"))
        _ = try await stage.agent.post("/v1/collect", G.collect(id: "900100201", raw: own))
        await stage.look()
        #expect(!stage.site.files.asked.contains("名单 900100201"))
    }

    @Test("接口次数用完：歇到它说的时候再找，不算没找到") func waits() async throws {
        let stage = try await stage()
        defer { stage.stop() }
        stage.site.files.list(G.id, [("docs/a.png", 50_000)])
        stage.site.files.put(Self.project, "docs/a.png", try Self.picture((30, 40, 220)))
        stage.site.files.tooFast = 1
        try await stage.collect()
        try await PhoneInboxTests.waitUntil { !stage.site.files.asked.isEmpty }
        await stage.agent.agent.shotFinder.idle()
        #expect(try await stage.wallIsShot() == nil)
        stage.site.files.tooFast = nil
        try await PhoneInboxTests.waitUntil { try await stage.wallIsShot() == true }
    }
}
