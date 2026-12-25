import Foundation
import Shared
import Testing
@testable import Agent

/// GitHub 项目的归档（GitHub这条线第 14 张）：用户自己归的、在 GitHub 上取消了星标 himind 归的。项目、人都是编的，GitHub 是本机的假网站。
@Suite struct GitHubArchiveTests {
    typealias Stars = GitHubStarsTests

    static func save(_ agent: TestAgent, _ numbers: ClosedRange<Int>) async throws -> [Int64] {
        for n in numbers {
            _ = try await agent.post("/v1/collect", FakeGitHub.collect(id: "\(5000 + n)", raw: FakeGitHub.project(name: "lamp-\(n)", id: "\(5000 + n)")))
        }
        return try agent.rows("SELECT id FROM items ORDER BY source_id").compactMap { $0[0].integer }
    }

    static func archive(_ agent: TestAgent, _ ids: [Int64], _ archived: Bool = true) async throws -> TestAgent.Reply {
        try await agent.post(TrashAPI.archive, .object(["ids": .array(ids.map(JSONValue.int)), "archived": .bool(archived)]), origin: nil)
    }

    static func leads(_ agent: TestAgent, _ query: String = "") async throws -> [String] {
        try await agent.get("/v1/items?source=github\(query)").body["items"].array?.compactMap { $0["lead"].string }.sorted() ?? []
    }

    static func why(_ agent: TestAgent) throws -> [String: String] {
        let rows = try agent.rows("SELECT lead, archived FROM items WHERE archived IS NOT NULL")
        return Dictionary(uniqueKeysWithValues: rows.map { ($0[0].text ?? "", $0[1].text ?? "") })
    }

    static func undo(_ agent: TestAgent, _ reply: TestAgent.Reply) async throws {
        #expect(try await agent.post(TrashAPI.undo, .object(["undo": .int(reply.body["undo"].int ?? 0)]), origin: nil).status == 200)
    }

    /// 点「现在看一次」，等它看完、收完
    static func look(_ agent: TestAgent) async throws {
        try await Stars.tell(agent, GitHubStarsAPI.look)
        try await Stars.until(agent) { !$0.looking && $0.left == 0 }
    }

    @Test("归档：不在墙上、搜不到、不算进条数，在归档那一页；恢复、撤销都回来，介绍还在；清空废纸篓不动它（防：清空时把归档的也删了）")
    func shelves() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let ids = try await Self.save(agent, 1...4)
        try await agent.agent.library.saveIntro(HiGitHubImportTests.intro(2), item: ids[1])

        let put = try await Self.archive(agent, [ids[0], ids[1]])
        #expect(put.body["changed"].array?.compactMap(\.int) == [ids[0], ids[1]])
        #expect(try await Self.leads(agent) == ["lamp-3", "lamp-4"])
        #expect(try await Self.leads(agent, "&archived=1") == ["lamp-1", "lamp-2"])
        #expect(try await Self.leads(agent, "&trash=1").isEmpty, "归档的不在废纸篓里")
        #expect(try await Self.leads(agent, "&q=lamp-1").isEmpty)
        #expect(try await agent.get("/v1/items/counts?source=github&archived=1").body["total"].int == 2)
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?archived=1").data)
        #expect(page.items.allSatisfy { $0.trashed && $0.archived == .user })

        _ = try await agent.post(TrashAPI.trash, .object(["ids": .array([.int(ids[2])]), "trashed": .bool(true)]), origin: nil)
        let tallies = try WindowAPI.decoder.decode(MarkAPI.Tallies.self, from: try await agent.get(MarkAPI.tallies).data)
        let github = try #require(tallies.sources.first { $0.source == "github" })
        #expect(github.total == 1 && github.trashed == 1 && github.archived == 2, "\(github)")

        let emptied = try await agent.post(TrashAPI.purge, .object(["source": .string("github")]), origin: nil)
        #expect(emptied.body["purged"].array?.compactMap(\.int) == [ids[2]])
        #expect(try await Self.leads(agent, "&archived=1") == ["lamp-1", "lamp-2"])

        #expect(try await Self.archive(agent, [ids[1]], false).body["changed"].array?.count == 1)
        #expect(try await Self.leads(agent) == ["lamp-2", "lamp-4"])
        #expect(try await agent.agent.library.projectIntro(item: ids[1]) == HiGitHubImportTests.intro(2))
        try await Self.undo(agent, put)
        #expect(try await Self.leads(agent) == ["lamp-1", "lamp-2", "lamp-4"])
        #expect(try Self.why(agent).isEmpty)

        // 归档着的能彻底删除
        _ = try await Self.archive(agent, [ids[0]])
        #expect(try await agent.post(TrashAPI.purge, .object(["ids": .array([.int(ids[0])])]), origin: nil).body["purged"].array?.count == 1)
        #expect(try agent.items().count == 2)
    }

    @Test("归档着的再存一次就回到墙上；别的来源的不能归档；写得不对的说清楚，带 Origin 的不收") func refuses() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let ids = try await Self.save(agent, 1...1)
        _ = try await Self.archive(agent, ids)
        // 防：没进过废纸篓的，插件说成「已从废纸篓放回」
        let again = try await agent.post("/v1/collect", FakeGitHub.collect(id: "5001", raw: FakeGitHub.project(name: "lamp-1", id: "5001")))
        #expect(again.body["status"].string == "accepted")
        #expect(try await Self.leads(agent) == ["lamp-1"])
        #expect(try Self.why(agent).isEmpty)

        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100", text: "一条推文")]))
        let tweet = try #require(try agent.rows("SELECT id FROM items WHERE source = 'x'").first?[0].integer)
        #expect(try await Self.archive(agent, [tweet]).body["changed"].array?.isEmpty == true)
        #expect(try await agent.post(TrashAPI.archive, .object(["ids": .array([.int(1)])]), origin: nil).status == 400)
        #expect(try await agent.get("/v1/items?archived=2").status == 400)
        #expect(try await agent.get("/v1/items?archived=1&trash=1").status == 400)
        #expect(try await agent.post(TrashAPI.archive, .object(["ids": .array([.int(ids[0])]), "archived": .bool(true)])).status == 403)
    }

    @Test("在 GitHub 上取消了星标的归档；自己存的、作者删掉了的留着；重新标星自己回来；用户自己恢复的不又被收走")
    func unstarred() async throws {
        let site = try Stars.site(1...5)
        // 别人也标着，项目还在；lamp-4 谁都没标，当它在 GitHub 上没了
        site.stars.set("somebody-else", [1, 2, 3, 5].map { Stars.star($0) })
        let agent = try await Stars.start(site)
        defer { agent.stop(); site.stop() }
        _ = try await Self.save(agent, 3...3)
        try await Stars.follow(agent, all: true)
        #expect(try await Self.leads(agent).count == 5)

        for n in 1...4 { site.stars.remove(Stars.me, "lamp-\(n)") }
        try await Self.look(agent)
        #expect(try Self.why(agent) == ["lamp-1": "unstarred", "lamp-2": "unstarred"], "lamp-3 是自己存的，lamp-4 是项目没了")
        #expect(try await Self.leads(agent) == ["lamp-3", "lamp-4", "lamp-5"])

        // lamp-1 重新标了星；lamp-2 用户在 himind 里恢复，没有重新标星
        site.stars.add(Stars.me, Stars.star(1, ago: -60))
        let two = try #require(try agent.rows("SELECT id FROM items WHERE lead = 'lamp-2'").first?[0].integer)
        _ = try await Self.archive(agent, [two], false)
        try await Self.look(agent)
        #expect(try await Self.leads(agent).count == 5)
        #expect(try Self.why(agent).isEmpty)

        // 又取消一次，照样归档
        site.stars.remove(Stars.me, "lamp-1")
        try await Self.look(agent)
        #expect(try Self.why(agent) == ["lamp-1": "unstarred"])
    }

    @Test("名单没看全的一个都不归档：从网页上看来的、换成另一个人的用户名、一个都没看到（防：整面墙被收走）") func cautious() async throws {
        let site = try Stars.site(1...3)
        site.stars.set("somebody-else", (1...3).map { Stars.star($0) })
        let agent = try await Stars.start(site)
        defer { agent.stop(); site.stop() }
        try await Stars.follow(agent, all: true)
        site.stars.remove(Stars.me, "lamp-1")
        // 接口的次数用完了，从网页上看：认不出改过名的，不判断
        site.stars.usedUp = 600
        try await Self.look(agent)
        #expect(site.stars.asked.contains("网页"))
        #expect(try Self.why(agent).isEmpty)
        site.stars.usedUp = nil

        // 换成另一个人：他没标过的不算取消
        site.stars.set("other-reader", [Stars.star(3)])
        #expect(try await Stars.tell(agent, GitHubStarsAPI.user, ["user": .string("other-reader")]).status == 200)
        try await Stars.until(agent) { $0.stage == .following && !$0.looking }
        try await Self.look(agent)
        #expect(try await Self.leads(agent).count == 3)
        #expect(try Self.why(agent).isEmpty)

        // 一个都没看到：多半是 GitHub 那边出了毛病
        site.stars.set("other-reader", [])
        try await Self.look(agent)
        #expect(try await Self.leads(agent).count == 3)
        #expect(try Self.why(agent).isEmpty)
    }

    @Test("从 HiGitHub 搬：那边归档着的，搬来也归档着；说明书、介绍都有") func moved() async throws {
        let agent = try await HiGitHubImportTests.paused()
        defer { agent.stop() }
        let file = try FakeHiGitHub.file(FakeHiGitHub.export((1...3).map { FakeHiGitHub.project($0, archived: $0 == 3) }))
        #expect(try await HiGitHubImportTests.move(agent, file, archived: true).added == 3)
        #expect(try await Self.leads(agent) == ["lamp-1", "lamp-2"])
        #expect(try Self.why(agent) == ["lamp-3": "user"])
        let id = try #require(try agent.rows("SELECT id FROM items WHERE lead = 'lamp-3'").first?[0].integer)
        #expect(try await agent.agent.library.projectIntro(item: id) == HiGitHubImportTests.intro(3))
    }
}
