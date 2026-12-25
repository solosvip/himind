import Foundation
import Shared
import Testing
@testable import Agent

/// GitHub 首页一次要全部项目的介绍、话题、原简介（GitHub这条线第 11 张，ProjectHomeDesk、Library+ProjectHome）。模型是假的，项目全是编的。
@Suite struct ProjectHomeTests {
    typealias API = ProjectHomeAPI
    typealias Writing = GitHubIntroWritingTests

    static func read(_ agent: TestAgent, _ query: String = "") async throws -> [API.Project] {
        let reply = try await agent.get(API.projects + query)
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(API.Reply.self, from: reply.data).projects.sorted { $0.id < $1.id }
    }

    static func shelve(_ agent: TestAgent) async throws {
        #expect(try await agent.post(API.shelve, .object([:]), origin: nil).status == 200)
    }

    @Test("介绍、话题、原简介、许可都带着；没写介绍的写着写到哪了；没选模型、写不出来的也说得清") func facts() async throws {
        let agent = try await Writing.start([IntroModel()], choose: false)
        defer { agent.stop() }
        let extra: [String: JSONValue] = ["description": .string("A small lamp"), "topics": .array([.string("lamp"), .string("cli")])]
        let item = try await Writing.save(agent, 1, extra)
        let before = try #require(try await Self.read(agent).first)
        #expect(before.id == item && before.description == "A small lamp" && before.topics == ["lamp", "cli"])
        #expect(before.intro == nil && before.state?.phase == .unset, "\(before)")

        try await Writing.use(agent, "fake0")
        #expect(try await Self.read(agent).first?.state?.phase == .idle, "选了模型、还没叫它写")
        #expect(try await agent.post(ProjectIntroAPI.write, .object(["id": .int(item)]), origin: nil).status == 200)
        await Writing.settle(agent)
        let after = try #require(try await Self.read(agent).first)
        let whole = try GitHubIntroAnswerTests.read([:]).intro
        #expect(after.intro == whole && after.state == nil, "防：介绍写好了，首页还拿着以前读的那一份")
    }

    @Test("只要几个就只回这几个；废纸篓里的、没有的不回，放回来又有；编号写错的说清楚") func some() async throws {
        let agent = try await Writing.start([IntroModel()], choose: false)
        defer { agent.stop() }
        var saved: [Int64] = []
        for n in 1...3 { saved.append(try await Writing.save(agent, n)) }
        #expect(try await Self.read(agent, "?ids=\(saved[0]),\(saved[2]),999").map(\.id) == [saved[0], saved[2]])
        let trash = JSONValue.object(["ids": .array([.int(saved[1])]), "trashed": .bool(true)])
        #expect(try await agent.post(TrashAPI.trash, trash, origin: nil).status == 200)
        #expect(try await Self.read(agent).map(\.id) == [saved[0], saved[2]])
        #expect(try await agent.get(API.projects + "?ids=1,x").status == 400)
    }

    @Test("文件没动过的不重读，动过的只读那一个（防：每有一个项目变了，就把几百份说明书读一遍）") func reads() async throws {
        let agent = try await Writing.start([IntroModel()], choose: false)
        defer { agent.stop() }
        for n in 1...3 { try await Writing.save(agent, n) }
        let desk = ProjectHomeDesk(library: agent.agent.library)
        #expect(try await desk.projects().projects.count == 3)
        #expect(await desk.reads == 3)
        _ = try await desk.projects()
        #expect(await desk.reads == 3)
        let folder = try #require(try await agent.agent.library.homeProjects().first).folder
        let raw = folder.appending(path: Library.rawDataFile)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_700_000_000)], ofItemAtPath: raw.path)
        _ = try await desk.projects()
        #expect(await desk.reads == 4)
    }

    @Test("刚收进来的：装好首页以前就有的不算；以后收的算，说都看过了就不再算，推给窗口叫它重要") func fresh() async throws {
        let agent = try await Writing.start([IntroModel()], choose: false)
        defer { agent.stop() }
        try await Writing.save(agent, 1)
        #expect(try await Self.read(agent).map(\.fresh) == [false], "防：头一次打开首页，几百个全是刚收进来的")
        let second = try await Writing.save(agent, 2)
        #expect(try await Self.read(agent).map(\.fresh) == [false, true])
        let seen = agent.agent.library.changes.sequence
        try await Self.shelve(agent)
        #expect(try await Self.read(agent).map(\.fresh) == [false, false])
        #expect(agent.agent.library.changes.sequence > seen, "第 \(second) 个变了，别的窗口也要知道")
        try await Writing.save(agent, 3)
        #expect(try await Self.read(agent).map(\.fresh) == [false, false, true])
    }

    @Test("带 Origin 的一律不收（插件、网页看不到用户收了哪些项目）；别的方法不收") func shut() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.get(API.projects, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.post(API.projects, .object([:]), origin: nil).status == 405)
        #expect(try await agent.get(API.shelve).status == 405)
    }
}
