import Foundation
import Shared
import Testing
@testable import Agent

/// 把已有的 GitHub 项目重新整理一遍，从头走一遍（GitHub这条线第 16 张，Reworker、Library+Rework）：先给看样本，说替换才换。
/// 模型是假的（IntroModel），项目、说明书全是编的。
@Suite struct GitHubReworkTests {
    typealias API = ProjectReworkAPI
    typealias Writing = GitHubIntroWritingTests

    static let old = GitHubIntroTests.full
    static let fresh = "一句命令管住桌上那几盏编出来的灯"

    /// 存这么多个有介绍的项目；模型重写时换一句新的一句话
    private func saved(_ count: Int, _ models: [IntroModel]? = nil) async throws -> (TestAgent, [IntroModel], [Int64]) {
        let models = models ?? [IntroModel { _, _ in .with(["oneLine": .string(Self.fresh)]) }]
        let agent = try await Writing.start(models, choose: false)
        var items: [Int64] = []
        for n in 1...count {
            items.append(try await Writing.save(agent, n))
            #expect(try await agent.agent.library.saveIntro(Self.old, item: items[n - 1]))
        }
        try await Writing.use(agent, "fake0")
        return (agent, models, items)
    }

    @discardableResult
    private func act(_ agent: TestAgent, _ act: API.Act) async throws -> API.State {
        let reply = try await agent.post(API.rework, try JSONValue.parse(try WindowAPI.encoder.encode(act)), origin: nil)
        #expect(reply.status == 200, "\(act.action)：\(reply.body)")
        return try await state(agent)
    }

    private func state(_ agent: TestAgent) async throws -> API.State {
        try WindowAPI.decoder.decode(API.State.self, from: try await agent.get(API.rework).data)
    }

    private func samples(_ agent: TestAgent) async throws -> [API.Sample] {
        try WindowAPI.decoder.decode(API.Samples.self, from: try await agent.get(API.samples).data).samples
    }

    private func settle(_ agent: TestAgent) async {
        await agent.agent.reworker.wake()
        await agent.agent.reworker.idle()
    }

    private func lines(_ agent: TestAgent, _ items: [Int64]) async throws -> [String?] {
        var lines: [String?] = []
        for item in items { lines.append(try await Writing.project(agent, item).intro?.line) }
        return lines
    }

    @Test("先整理 20 个样本：新旧两份都给看，项目一个字没变；放弃就当没来过；说替换才换上、接着整理剩下的") func samplesFirst() async throws {
        let (agent, models, items) = try await saved(22)
        defer { agent.stop() }
        // 最早存的两个单独一类：照先后本来轮不到当样本
        let library = agent.agent.library, shelf = try await library.createCategory("修东西", for: "github").value.id
        _ = try await library.file(.init(ids: Array(items.prefix(2)), category: shelf, add: true))
        #expect(try await state(agent) == .init(plans: [.init(mode: .all, count: 22), .init(mode: .tags, count: 22)]))
        try await act(agent, .init(.start, mode: .all))
        await settle(agent)
        let ready = try await state(agent)
        #expect(ready == .init(plans: [], run: .init(mode: .all, phase: .sampled, total: 22, target: 20, done: 20)), "\(ready)")
        let shown = try await samples(agent)
        #expect(shown.count == 20 && shown.allSatisfy { $0.intro == Self.old && $0.fresh.line == Self.fresh && $0.name.hasPrefix("lamp-") })
        #expect(try await lines(agent, items) == Array(repeating: Self.old.line, count: 22), "防：还没说替换就换掉了")
        #expect(Set(shown.map(\.id)).isSuperset(of: items.prefix(2)), "防：样本全是一个分类的，别的分类写得怎样看不到")

        let dropped = try await act(agent, .init(.finish))
        #expect(dropped.run == nil && dropped.plans.first?.count == 22)
        await settle(agent)
        #expect(try await lines(agent, items) == Array(repeating: Self.old.line, count: 22), "防：放弃了还是换掉了")
        #expect(models[0].asked.count == 20, "防：放弃了还接着问，白花钱")

        try await act(agent, .init(.start, mode: .all))
        await settle(agent)
        try await act(agent, .init(.proceed))
        await settle(agent)
        let done = try await state(agent)
        #expect(done.run == .init(mode: .all, phase: .done, total: 22, target: 22, done: 22) && done.plans.count == 2, "\(done)")
        #expect(try await lines(agent, items) == Array(repeating: Self.fresh, count: 22))
        #expect(models[0].asked.count == 42, "防：看过的样本又问一遍")
        #expect(models[0].asked.allSatisfy { $0.categories.isEmpty }, "分类不动，也不问")
        #expect(try await Writing.found(agent, "桌上那几盏").count == 22, "搜索跟着换")
    }

    @Test("自己改过的几样换上以后还在；只重挑标签的不发说明书、介绍不动，标签自己改过的不排；另提的标签等换上才进待确认") func keeps() async throws {
        let picks = IntroModel { _, _ in .with(["usageTags": IntroModel.list(["开发工具"]), "suggestedTags": IntroModel.list(["桌面照明"])]) }
        let (agent, _, items) = try await saved(3, [picks])
        defer { agent.stop() }
        var line = Self.old, tags = Self.old
        (line.line, line.edited, tags.tags, tags.edited) = ("床头那盏灯的开关", [.line], ["睡前用"], [.tags])
        for (item, intro) in [(items[0], line), (items[1], tags)] { #expect(try await agent.agent.library.saveIntro(intro, item: item, mine: true)) }
        #expect(try await state(agent).plans == [.init(mode: .all, count: 3), .init(mode: .tags, count: 2)])

        try await act(agent, .init(.start, mode: .tags))
        await settle(agent)
        #expect(Set(picks.projects) == ["lamp-1", "lamp-3"] && picks.asked.allSatisfy { $0.repository["readme"].string == nil }, "\(picks.projects)")
        #expect(try await agent.agent.library.tagProposals().isEmpty, "防：还没说替换，建议先冒出来了")
        // 等着看的时候在标签表里改了名：还没换上的跟着换；改回来也一样
        for (name, to) in [("开发工具", "桌上工具"), ("桌上工具", "开发工具")] {
            _ = try await agent.agent.library.changeTags(.init(.edit, name: name, to: to))
            #expect(try await samples(agent).allSatisfy { $0.fresh.tags == [to] }, "防：改了名，换上的还是旧名字，或者一个标签都没了")
        }
        try await act(agent, .init(.proceed))
        await settle(agent)
        let first = try #require(try await Writing.project(agent, items[0]).intro)
        #expect(first.tags == ["开发工具"] && first.line == line.line && first.about == Self.old.about, "\(first)")
        #expect(try await Writing.project(agent, items[1]).intro == tags)
        #expect(try await agent.agent.library.tagProposals().map(\.name) == ["桌面照明"])

        try await act(agent, .init(.finish))
        try await act(agent, .init(.start, mode: .all))
        await settle(agent)
        try await act(agent, .init(.proceed))
        await settle(agent)
        let whole = try #require(try await Writing.project(agent, items[0]).intro), own = try #require(try await Writing.project(agent, items[1]).intro)
        #expect(whole.line == line.line && whole.edited == [.line] && whole.about != Self.old.about, "防：AI 把用户改的盖掉：\(whole)")
        #expect(own.tags == ["睡前用"] && own.line != Self.old.line, "\(own)")
    }

    @Test("整理到一半退出：重开从停下的地方接着，整理好的不重问；用户暂停着的重开还停着") func resumes() async throws {
        let (agent, _, items) = try await saved(3, [IntroModel { _, nth in nth == 2 ? .hangs : .with(["oneLine": .string(Self.fresh)]) }])
        try await act(agent, .init(.start, mode: .all))
        try await PhoneInboxTests.waitUntil { try await self.state(agent).run?.done == 1 }
        agent.stop(keepLibrary: true)

        let next = IntroModel { _, _ in .with(["oneLine": .string(Self.fresh)]) }
        let again = try await Writing.start([next], choose: false, on: agent.library)
        try await PhoneInboxTests.waitUntil { try await self.state(again).run?.phase == .sampled }
        #expect(next.asked.count == 2, "\(next.projects)")
        #expect(try await samples(again).count == 3)
        next.now { _, _ in .waits }
        next.holding = true
        try await act(again, .init(.finish))
        try await act(again, .init(.start, mode: .all))
        try await PhoneInboxTests.waitUntil { next.asked.count == 3 }
        #expect(try await act(again, .init(.pause)).run?.phase == .paused)
        next.holding = false
        await settle(again)
        let paused = try await state(again).run
        #expect(paused?.phase == .paused && paused?.done == 1 && paused?.problem == nil, "手上那一个写完就停：\(String(describing: paused))")
        again.stop(keepLibrary: true)

        let last = IntroModel()
        let third = try await Writing.start([last], choose: false, on: agent.library)
        defer { third.stop() }
        await settle(third)
        #expect(last.asked.isEmpty, "防：停着的一重开自己又花钱")
        try await act(third, .init(.proceed))
        await settle(third)
        #expect(try await state(third).run?.phase == .sampled)
        #expect(last.asked.count == 2)
        #expect(try await lines(third, items) == Array(repeating: Self.old.line, count: 3))
    }

    @Test("密钥不对就停住写清原因，没轮到的不算没整理成；写坏的留着原来的、能单个重试；连着三个不成停住") func stops() async throws {
        let (agent, models, items) = try await saved(5, [IntroModel { _, _ in .fails(.init(message: "密钥不对")) }])
        defer { agent.stop() }
        let model = models[0]
        try await act(agent, .init(.start, mode: .all))
        await settle(agent)
        let wrong = try #require(try await state(agent).run)
        #expect(wrong.phase == .paused && wrong.problem == "密钥不对" && wrong.done == 0 && wrong.failed.isEmpty && model.asked.count == 1, "\(wrong)")

        // 同一个项目问两回都不合格，才算没整理成
        model.now { _, _ in .says("我先看看这个项目。") }
        try await act(agent, .init(.proceed))
        await settle(agent)
        let lost = try #require(try await state(agent).run)
        #expect(lost.phase == .paused && lost.failed.count == 3 && lost.problem?.hasPrefix("连续 3 个项目未能整理") == true && model.asked.count == 7, "\(lost)")
        #expect(lost.failed.first?.problem == "模型的回复不符合要求：返回的不是完整的 JSON 对象")

        model.now { _, _ in .with(["oneLine": .string(Self.fresh)]) }
        let one = try #require(lost.failed.first?.id)
        try await act(agent, .init(.retry, id: one))
        try await act(agent, .init(.proceed))
        await settle(agent)
        let mended = try #require(try await state(agent).run)
        #expect(mended.phase == .sampled && mended.failed.count == 2 && !mended.failed.contains { $0.id == one }, "\(mended)")
        try await act(agent, .init(.proceed))
        await settle(agent)
        let kept = Set(mended.failed.map(\.id))
        for item in items { #expect(try await lines(agent, [item]) == [kept.contains(item) ? Self.old.line : Self.fresh]) }
        // 整理完了，剩下没成的一起再来：好了当场换上
        try await act(agent, .init(.retry))
        await settle(agent)
        let all = try await state(agent)
        #expect(all.run?.phase == .done && all.run?.failed.isEmpty == true, "\(all)")
        #expect(try await lines(agent, items) == Array(repeating: Self.fresh, count: 5))
    }

    @Test("模型忙就等着、写几点再来；问的那会儿收起来了，回来的不要了；没选模型、正整理着又点开始都说清楚") func edges() async throws {
        let busy = AIClient.Failure(message: "太频繁了", temporary: .busy, wait: 600)
        let (agent, models, items) = try await saved(2, [IntroModel { _, _ in .fails(busy) }])
        defer { agent.stop() }
        try await act(agent, .init(.start, mode: .all))
        await settle(agent)
        let held = try #require(try await state(agent).run)
        #expect(held.phase == .sampling && held.held == "模型繁忙，稍后自动继续" && (held.until?.timeIntervalSinceNow ?? 0) > 500, "\(held)")
        let again = try await agent.post(API.rework, .object(["action": .string("start"), "mode": .string("all")]), origin: nil)
        #expect(again.status == 409 && again.body["error"].string == "正在重新整理，请先结束")

        models[0].now { _, _ in .waits }
        models[0].holding = true
        try await act(agent, .init(.finish))
        try await act(agent, .init(.start, mode: .all))
        try await PhoneInboxTests.waitUntil { models[0].asked.count == 2 }
        try await act(agent, .init(.finish))
        models[0].holding = false
        await settle(agent)
        #expect(try await state(agent).run == nil)
        #expect(try await lines(agent, items) == [Self.old.line, Self.old.line])

        try await Writing.use(agent, nil)
        #expect(try await agent.post(API.rework, .object(["action": .string("start"), "mode": .string("all")]), origin: nil).status == 428)
        #expect(try await agent.post(API.rework, .object(["action": .string("start")]), origin: nil).status == 400)
        #expect(try await agent.post(API.rework, .object(["action": .string("finish")]), origin: "chrome-extension://abc").status == 403)
    }
}
