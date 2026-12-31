import Foundation
import Shared
import Testing
@testable import Agent

/// 自动做的几样的开关（待定第 302 张）：从设置那条路关掉，再像插件那样存一条，看它动没动；手动点的照旧能做。内容全是编的。
@Suite struct AutomaticTests {
    typealias Desk = AutoFilingTests.Desk
    typealias G = PromptGatherTests
    typealias Page = PromptPageTests
    typealias I = GitHubIntroWritingTests

    @discardableResult
    static func turn(_ agent: TestAgent, _ one: SettingsAPI.Automatic, _ on: Bool) async throws -> TestAgent.Reply {
        try await agent.send("PUT", SettingsAPI.settings, body: Data(#"{"automatic":{"\#(one.rawValue)":\#(on)}}"#.utf8), origin: nil)
    }

    @Test("默认都开着；只改写了的那一个，重开后台还记着；不认识的、写的不是真假的不收，什么都不改")
    func keeps() async throws {
        let first = try await TestAgent.start(), names = SettingsAPI.Automatic.allCases.map(\.rawValue)
        #expect(try await first.get(SettingsAPI.settings).body["automatic"] == .object(Dictionary(uniqueKeysWithValues: names.map { ($0, .bool(true)) })))
        #expect(try await Self.turn(first, .drill, false).body["automatic"]["drill"] == .bool(false))
        for wrong in [#"{"automatic":{"check":false,"nobody":false}}"#, #"{"automatic":{"check":"no"}}"#, #"{"automatic":true}"#] {
            #expect(try await first.send("PUT", SettingsAPI.settings, body: Data(wrong.utf8), origin: nil).status == 400, "\(wrong)")
        }
        first.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: first.library)
        defer { again.stop() }
        let kept = try await again.get(SettingsAPI.settings).body["automatic"]
        #expect(kept["drill"] == .bool(false) && kept["check"] == .bool(true), "\(kept)")
    }

    @Test("自动归类关着：新存的不问；停在没问通的那几条不再写着；打开以后存的才问")
    func filing() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let camping = try await desk.create("露营")
        desk.fake.chance = { _ in 0.95 }
        try await Self.turn(desk.agent, .filing, false)
        let first = try await desk.save("100", "帐篷怎么搭")
        #expect(desk.fake.asked.isEmpty)
        #expect(try await desk.places(first).all.isEmpty)
        try await Self.turn(desk.agent, .filing, true)
        let second = try await desk.save("200", "睡袋怎么挑")
        #expect(desk.fake.asked.count == 1)
        #expect(try await desk.places(second).byAI == [camping])

        // 没问通、等他点重试的那条，关了就不再挂在侧栏底部
        try desk.agent.sql("INSERT INTO filing_queue (item_id, due, attempts, problem) VALUES (\(first), NULL, 5, '编的原因')")
        func stuck() async throws -> Int? { try await desk.agent.get(FilingAPI.stuck).body["items"].array?.count }
        #expect(try await stuck() == 1)
        try await Self.turn(desk.agent, .filing, false)
        await desk.settled()
        #expect(try await stuck() == 0)
    }

    @Test("归类、收藏原因、找提示词各管各的：归类关着，另两样照问，题目里没有分类；找提示词关着，归类照旧，那一页写着要自己点")
    func apart() async throws {
        let clock = TestClock(), agent = try await G.start(PromptModel(.init(G.boat)), clock: clock)
        let desk = try await Desk.open(reasons: true, clock: clock, agent: agent)
        defer { desk.close() }
        let painting = try await desk.create("画画")
        desk.fake.chance = { $0 == PromptSpotting.question || $0.contains("「画画」") ? 0.95 : 0.1 }
        try await Self.turn(agent, .filing, false)
        let first = try await desk.save("100", "拿去就能用：\n\(G.boat)")
        let asked = try #require(desk.fake.asked.last)
        #expect(asked.questions.last == PromptSpotting.question && asked.questions.count == 7 + 1, "\(asked.questions)")
        #expect(try await G.settled(agent, first).made == 1)
        #expect(try await desk.places(first).all.isEmpty)
        #expect(try await Page.reply(agent).off == nil)

        try await Self.turn(agent, .filing, true)
        let said = try await Page.said(agent) { try await Self.turn(agent, .prompts, false) }
        #expect(said.prompts == [], "防：开着的提示词那一页还写着会自动显示")
        #expect(try await Page.reply(agent).off == true)
        let second = try await desk.save("200", "拿去就能用：\n\(G.window)")
        #expect(desk.fake.asked.last?.questions.contains(PromptSpotting.question) == false)
        #expect(try await desk.places(second).byAI == [painting])
        #expect(try await G.gather(agent, second).phase == .done, "自己点的照旧能整理")
    }

    @Test("GitHub 项目介绍关着：新收的不写，点了照写；分类改由自动归类来问")
    func intros() async throws {
        let model = IntroModel(), agent = try await I.start([model])
        let desk = try await Desk.open(agent: agent)
        defer { desk.close() }
        try await Self.turn(agent, .intros, false)
        let item = try await I.save(agent, 1)
        await I.settle(agent)
        await desk.settled()
        #expect(model.asked.isEmpty)
        #expect(desk.fake.asked.count == 1 && desk.fake.asked[0].questions.allSatisfy { $0.contains("适合放进") }, "防：介绍关了，这个项目就哪儿都没人归类")
        #expect(try await I.project(agent, item).introState == .init(phase: .idle), "写着能自己点")
        #expect(try await I.act(agent, "fill").status == 200)
        await I.settle(agent)
        #expect(try await I.project(agent, item).intro != nil)
    }

    @Test("每日检查关着：到点、有新的都不问，单子上写着关了；点「立即检查」照看；打开马上接上")
    func check() async throws {
        let model = AssistantDesk.Listener("甲"), desk = try await AssistantDesk.start(model, model)
        let agent = desk.agent, daily = await agent.agent.assistant.daily
        defer { agent.stop() }
        func sheet() async throws -> CheckAPI.Sheet { try AssistantDesk.read(try await agent.get(CheckAPI.sheet)) }
        func look() async {
            await daily.wake()
            await daily.idle()
        }
        model.answer = { _ in .success("") }
        _ = try await agent.agent.library.createCategory("影像")
        try await Self.turn(agent, .check, false)
        _ = try await KnowledgeLibraryTests.keep(agent.agent.library, "9901", "拍夜景的三脚架怎么选")
        _ = try await agent.agent.library.updateAIModels { $0.uses[AIModelAPI.Feature.dailyCheck.rawValue] = "甲" }
        desk.clock.advance(days: 1)
        await look()
        #expect(model.asked.isEmpty)
        #expect(try await sheet() == .init(on: true, off: true))

        #expect(try await desk.post(CheckAPI.run).status == 200)
        await daily.idle()
        #expect(model.asked.count == 1, "防：关了自动的，自己点也不看")

        _ = try await KnowledgeLibraryTests.keep(agent.agent.library, "9902", "江边骑车一镜到底")
        desk.clock.advance(days: 1)
        await look()
        #expect(model.asked.count == 1)
        try await Self.turn(agent, .check, true)
        await look()
        #expect(model.asked.count == 2)
        #expect(try await sheet().off == nil)
    }

    @Test("恢复演练关着：过了一个月，备份完不自己演练；打开以后下一回备份接着演练")
    func drill() async throws {
        let setup = try await BackupSchedulerTests.setup()
        _ = try await setup.library.change(.init(automatic: ["drill": false]))
        setup.fake.pass(hours: 31 * 24)
        #expect(await BackupSchedulerTests.tick(setup) == [setup.id])
        #expect(try await BackupSchedulerTests.only(setup).drill == nil)
        _ = try await setup.library.change(.init(automatic: ["drill": true]))
        setup.fake.pass(hours: 2)
        #expect(await BackupSchedulerTests.tick(setup) == [setup.id])
        #expect(try await BackupSchedulerTests.only(setup).drill != nil)
    }
}
