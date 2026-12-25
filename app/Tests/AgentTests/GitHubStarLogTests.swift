import Foundation
import Shared
import Testing
@testable import Agent

/// 跟着星标收藏的同步记录（GitHub这条线第 17 张）：收了哪几个、取消星标归档了哪几个、没收成的为什么。GitHub 是本机的假网站，项目是编的。
@Suite struct GitHubStarLogTests {
    typealias API = GitHubStarsAPI
    typealias Stars = GitHubStarsTests

    private func log(_ agent: TestAgent) async throws -> [API.LogEntry] {
        try WindowAPI.decoder.decode(API.Log.self, from: try await agent.get(API.log).data).entries
    }

    private func names(_ entries: [API.LogEntry], _ kind: API.LogEntry.Kind) -> [String] { entries.filter { $0.kind == kind }.map(\.name).sorted() }

    @Test("收下的、归档的、没收成的各写各的，最近的在前；自己存的不算；过了三十天的不再列，没收成的一直列着") func kinds() async throws {
        let site = try Stars.site(1...3), clock = TestClock()
        site.stars.set("somebody-else", (1...3).map { Stars.star($0) })
        site.remove("/made-up-author/lamp-3")
        let agent = try await Stars.start(site, clock: clock)
        defer { agent.stop(); site.stop() }
        _ = try await agent.post("/v1/collect", FakeGitHub.collect(id: "5009", raw: FakeGitHub.project(name: "lamp-9", id: "5009")))
        try await Stars.follow(agent, all: true)
        let first = try await log(agent)
        #expect(names(first, .saved) == ["made-up-author/lamp-1", "made-up-author/lamp-2"], "\(first)")
        #expect(first.filter { $0.kind == .saved }.allSatisfy { $0.at == clock.date }, "防：写成点星的时间，看不出是哪天收的")
        let lost = try #require(first.first { $0.kind == .failed })
        #expect(lost.name == "made-up-author/lamp-3" && lost.problem == "项目不存在，或已设为私密")

        clock.advance(seconds: 3600)
        site.stars.remove(Stars.me, "lamp-1")
        try await GitHubArchiveTests.look(agent)
        let later = try await log(agent)
        #expect(later.first?.kind == .archived && later.first?.name == "made-up-author/lamp-1" && later.first?.at == clock.date, "\(later)")

        clock.advance(seconds: 31 * 86_400)
        #expect(try await log(agent).map(\.kind) == [.failed])
    }
}
