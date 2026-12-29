import Foundation
import Shared
import Testing
@testable import Agent

/// 从 HiGitHub 搬来的项目后台一个个补说明书（GitHub这条线第 06 张，GitHubCollector、ReadmeRecords）：去的是本机的假 GitHub，不连真的。
@Suite struct HiGitHubReadmeTests {
    typealias API = HiGitHubAPI
    typealias H = FakeHiGitHub
    typealias Import = HiGitHubImportTests

    private static func site(_ numbers: ClosedRange<Int>) throws -> FakeGitHubSite {
        let site = try FakeGitHubSite.start()
        for n in numbers { site.put(H.owner, "lamp-\(n)", id: 5000 + n, readme: "<article class=\"markdown-body\"><p>第 \(n) 盏的说明书</p></article>") }
        return site
    }

    @discardableResult
    private static func tell(_ agent: TestAgent, _ action: API.Readmes.Action) async throws -> API.State {
        try WindowAPI.decoder.decode(API.State.self, from: try await agent.post(API.readmes, .object(["action": .string(action.rawValue)]), origin: nil).data)
    }

    private static func saved(_ agent: TestAgent, _ item: Int64) async throws -> SavedArticle.Reply {
        try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=\(item)").data)
    }

    /// 等到这样；拿等到的那一份来判
    private static func until(_ agent: TestAgent, _ good: (API.State) -> Bool) async throws {
        var last = API.State()
        try await PhoneInboxTests.waitUntil {
            last = try await Import.state(agent)
            return good(last)
        }
        #expect(good(last), "\(last)")
    }

    @Test("导完自己去取，墙上靠前的先取；介绍、分类、保存时间不动；项目没了的写明原因，能重试") func fills() async throws {
        let site = try Self.site(1...4)
        site.remove("/\(H.owner)/lamp-2")
        // 后台刚起来时也叫一声这条队，机器慢，这一声正赶上导到第三个，头一个就先取了它（待定第 265 张）。
        // 所以先停着导完，放开以后把同一份再导一遍：四个都在了，剩下叫它的就是「导完了」
        let agent = try await Import.paused(site: site), file = try H.file(H.export((1...4).map { H.project($0) }))
        defer { agent.stop(); site.stop() }
        try await Import.move(agent, file)
        #expect(site.asked.isEmpty, "停着，一个都不去：\(site.asked)")
        try await agent.agent.library.pauseReadmes(false)
        #expect(try await Import.move(agent, file).had == 4)
        try await Self.until(agent) { $0.left == 0 && $0.missing == 1 }
        #expect(site.asked.filter { !$0.hasSuffix("_sidebar") } == [4, 3, 2, 1].map { "/\(H.owner)/lamp-\($0)" })
        let first = try await Self.saved(agent, 1)
        #expect(first.text == "第 1 盏的说明书\n" && first.project?.readme == nil && first.project?.intro == Import.intro(1), "\(first)")
        let gone = try await Self.saved(agent, 2)
        #expect(gone.text == nil && gone.project?.readme == .init(problem: "项目不存在，或已设为私密"))
        #expect(try agent.contents(try #require(try agent.items()[0]["folder"]?.text)).contains("## 说明书\n\n第 1 盏的说明书"))
        #expect(try await Import.wall(agent).map(\.savedAt) == [4, 3, 2, 1].map { H.date(H.starred($0)) }, "先后不变")
        #expect(try agent.rows("SELECT COUNT(*) FROM item_categories") == [[.integer(4)]])

        site.put(H.owner, "lamp-2", id: 5002)
        try await Self.tell(agent, .retry)
        try await Self.until(agent) { $0.left == 0 && $0.missing == 0 }
        #expect(try await Self.saved(agent, 2).text == "一段说明\n")
    }

    @Test("暂停了不再去取；点开哪个，还是先取哪个；继续以后接着取完") func pauses() async throws {
        let site = try Self.site(1...3)
        let agent = try await Import.paused(site: site)
        defer { agent.stop(); site.stop() }
        try await Import.move(agent, try H.file(H.export((1...3).map { H.project($0) })))
        try await Task.sleep(for: .milliseconds(300))
        #expect(site.asked.isEmpty, "暂停着，一个都不去：\(site.asked)")
        #expect(try await Self.saved(agent, 1).project?.readme == .init(), "点开：还排着")
        try await Self.until(agent) { $0.left == 2 }
        #expect(site.asked.first == "/\(H.owner)/lamp-1")
        #expect(try await Self.saved(agent, 1).text == "第 1 盏的说明书\n")
        #expect(try await Self.tell(agent, .resume).paused == false)
        try await Self.until(agent) { $0.left == 0 }
        #expect(try await Self.tell(agent, .pause).paused)
        #expect(try await agent.post(API.readmes, .object(["action": .string("rest")]), origin: nil).status == 400)
    }

    @Test("GitHub 说太快了：停着，写为什么、几点接着；用户自己重新抓取过的不再去取") func held() async throws {
        let site = try Self.site(1...2)
        let agent = try await Import.paused(site: site)
        defer { agent.stop(); site.stop() }
        try await Import.move(agent, try H.file(H.export((1...2).map { H.project($0) })))
        let raw = FakeGitHub.project(name: "lamp-2", id: "5002", without: ["cover", "avatar"])
        _ = try await agent.post("/v1/collect", FakeGitHub.collect("refresh", id: "5002", raw: raw))
        site.reply(429, headers: [("Retry-After", "600")])
        try await Self.tell(agent, .resume)
        try await Self.until(agent) { $0.held != nil }
        let state = try await Import.state(agent)
        #expect(state.held == "GitHub 限制了访问频率" && state.until == TestAgent.now.addingTimeInterval(600) && state.left == 1, "\(state)")
        #expect(site.asked == ["/\(H.owner)/lamp-1"], "第二个自己有了说明书")
    }

    @Test("搬来的点过星：跟着星标收新的时看到它们都算已有；在 himind 里彻底删掉的不会又冒出来") func stars() async throws {
        let site = try GitHubStarsTests.site(1...3)
        let agent = try await GitHubStarsTests.start(site)
        defer { agent.stop(); site.stop() }
        try await agent.agent.library.pauseReadmes(true)
        try await Import.move(agent, try H.file(H.export((1...2).map { H.project($0) })))
        _ = try await agent.post(TrashAPI.trash, .object(["ids": .array([.int(1)]), "trashed": .bool(true)]), origin: nil)
        _ = try await agent.post(TrashAPI.purge, .object(["ids": .array([.int(1)])]), origin: nil)
        try await GitHubStarsTests.follow(agent, all: true)
        #expect(Set(try GitHubStarsTests.names(agent)) == ["lamp-2", "lamp-3"], "只新收了第三个")
    }
}
