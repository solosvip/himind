import Foundation
import Shared
import Testing
@testable import Agent

/// 存进来自己认出来（提示词第 05 张）：判断分类的那次提问里多答一道有没有提示词，有把握的不用点就整理好，一直验到它在「提示词」那一页的名单里。
/// 判断的是假决策模型（AutoFilingTests.Desk），整理的是假模型（PromptModel），内容全是编的。
@Suite struct PromptSpottingTests {
    typealias Desk = AutoFilingTests.Desk
    typealias G = PromptGatherTests
    typealias Page = PromptPageTests
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    /// 判断的、整理的都接好了的后台；gather、decide 是 false 的那一样没选模型
    private static func open(_ model: Model, gather: Bool = true, decide: Bool = true, reasons: Bool = false) async throws -> Desk {
        let clock = TestClock(), agent = try await G.start(model, choose: gather, clock: clock)
        return try await Desk.open(choose: decide, reasons: reasons, clock: clock, agent: agent)
    }

    /// 有没有提示词那一道答几成，别的题答几成
    private static func chance(_ prompt: Double, others: Double = 0.02) -> @Sendable (String) -> Double? {
        { $0 == PromptSpotting.question ? prompt : others }
    }

    /// 问过几回里面带着那一道
    private static func spots(_ desk: Desk) -> Int { desk.fake.asked.filter { $0.questions.contains(PromptSpotting.question) }.count }
    private static func jobs(_ desk: Desk) throws -> Int64? { try desk.agent.rows("SELECT COUNT(*) FROM prompt_jobs")[0][0].integer }
    /// 判断记录里的一栏：哪个答了几成
    private static func answers(_ text: String?) throws -> [String: JSONValue] {
        guard case .object(let found) = try JSONValue.parse(Data((text ?? "").utf8)) else { return [:] }
        return found
    }

    @Test("认出来的：什么都没点，自己整理好、在那一页里；和分类、收藏原因一回问完，那两样一条不差，发出去的字一个不多") func finds() async throws {
        let desk = try await Self.open(Model(Pick(G.boat, title: "漂在木桌上的纸船")), reasons: true)
        defer { desk.close() }
        let painting = try await desk.create("画画"), camping = try await desk.create("露营"), words = "拿去就能用：\n\(G.boat)"
        desk.fake.chance = { $0 == PromptSpotting.question || $0.contains("「画画」") || $0.contains("「好看」") ? 0.95 : 0.1 }
        let item = try await desk.save("100", words)
        #expect(desk.fake.asked.count == 1, "防：为了这一道另问一回")
        let asked = try #require(desk.fake.asked.first)
        #expect(asked.questions.count == 2 + 7 + 1 && asked.questions.last == PromptSpotting.question && asked.content == words)

        #expect(try await desk.places(item).byAI == [painting])
        let one = try await desk.agent.get("\(WindowAPI.lookup)?ids=\(item)").body["items"].array?.first
        #expect(one?["reasons"].array?.count == 1)
        let row = try #require(try desk.agent.rows("SELECT chances, reasons, prompt FROM filing_judgements").first)
        #expect(try Self.answers(row[0].text) == ["\(painting)": .double(0.95), "\(camping)": .double(0.1)])
        #expect(try Self.answers(row[1].text).count == 7 && row[2].text == "0.95", "防：多问一道，把别的回答挤错了位")

        #expect(try await G.settled(desk.agent, item) == .init(phase: .done, made: 1, missed: 0))
        let page = try await Page.reply(desk.agent)
        #expect(page.prompts.map(\.text) == [G.boat] && page.prompts.first?.item == item && page.coming.isEmpty && page.manual == nil)
    }

    @Test("说不是的、五成把握的、差一点到九成的：什么都不发生，分类照放") func unsure() async throws {
        let model = Model(Pick(G.boat)), desk = try await Self.open(model)
        defer { desk.close() }
        let camping = try await desk.create("露营")
        for (n, sure) in [0.02, 0.5, 0.89].enumerated() {
            desk.fake.chance = Self.chance(sure, others: 0.95)
            let item = try await desk.save("\(n + 1)00", "第 \(n + 1) 条，全文留言找我要")
            #expect(try await desk.places(item).all == [camping])
        }
        #expect(Self.spots(desk) == 3 && model.asked.isEmpty)
        #expect(try Self.jobs(desk) == 0)
        #expect(try await Page.reply(desk.agent).coming.isEmpty)
    }

    @Test("还没有「提示词」那一页时存的一条不问，重新抓取、内容变了也不问；从那天起存的才问，再重开记的还是头一回那天") func onlyNew() async throws {
        let model = Model(Pick(G.boat)), clock = TestClock(), secrets = MemorySecrets()
        func start(_ library: URL? = nil) async throws -> TestAgent {
            try await TestAgent.start(library: library, clock: clock, secrets: secrets, downloadMedia: false,
                                      localAskers: { id, _ in id == "fake" ? model : nil })
        }
        let before = try await Desk.open(clock: clock, agent: try await start())
        _ = try await before.create("露营")
        try await before.save("100", "以前存的，\(G.boat)")
        #expect(before.fake.asked.count == 1 && Self.spots(before) == 0)
        // 那时候的资料库里没记着从哪天起
        try await before.agent.agent.library.withKnowledge { try $0.database.execute("DELETE FROM settings WHERE key = 'prompts_since'") }
        before.agent.stop(keepLibrary: true)

        clock.advance(hours: 1)
        let desk = Desk(agent: try await start(before.agent.library), fake: before.fake, clock: clock)
        try await G.use(desk.agent, "fake")
        try await desk.save("100", "以前存的，补了一段，\(G.boat)", action: "refresh")
        #expect(desk.fake.asked.count == 2 && Self.spots(desk) == 0)
        try await desk.save("200", G.window)
        #expect(Self.spots(desk) == 1)
        desk.agent.stop(keepLibrary: true)

        clock.advance(hours: 1)
        let again = Desk(agent: try await start(before.agent.library), fake: before.fake, clock: clock)
        defer { again.close() }
        try await again.save("200", "改了一句，\(G.window)", action: "refresh")
        #expect(Self.spots(again) == 2, "防：重开一次就把那天往后挪，中间存的再也不问")
    }

    @Test("一个分类都没有、已经放好分类又不填原因的，也为它问一回，只问这一道；内容没变不再问，整理过的不再问") func alone() async throws {
        let model = Model(Pick(G.boat)), desk = try await Self.open(model)
        defer { desk.close() }
        desk.fake.chance = Self.chance(0.1)
        try await desk.save("100", "先说两句")
        #expect(desk.fake.asked.map(\.questions) == [[PromptSpotting.question]])

        let camping = try await desk.create("露营")
        desk.fake.chance = Self.chance(0.1, others: 0.95)
        let item = try await desk.save("200", "提示词晚点补上")
        #expect(try await desk.places(item).all == [camping])
        try await desk.save("200", "提示词晚点补上", action: "refresh")
        #expect(desk.fake.asked.count == 2)
        desk.fake.chance = Self.chance(0.95)
        try await desk.save("200", "补上了：\n\(G.boat)", action: "refresh")
        #expect(desk.fake.asked.count == 3 && desk.fake.asked.last?.questions == [PromptSpotting.question])
        #expect(try await G.settled(desk.agent, item).made == 1)

        try await desk.save("200", "又改了一句：\n\(G.boat)", action: "refresh")
        #expect(desk.fake.asked.count == 3 && model.asked.count == 1, "防：整理过的又问一遍、又花一次钱")
        #expect(try await desk.places(item).all == [camping])
    }

    @Test("GitHub 的项目不问；没给「整理提示词」选模型的不问；问到一半用户选了不使用，认出来也不排") func skips() async throws {
        let model = Model(Pick(G.boat)), desk = try await Self.open(model, gather: false)
        defer { desk.close() }
        _ = try await desk.create("露营")
        desk.fake.chance = Self.chance(0.95)
        try await desk.save("100", G.boat)
        #expect(desk.fake.asked.count == 1 && Self.spots(desk) == 0)

        try await G.use(desk.agent, "fake")
        let project = try await desk.agent.post("/v1/collect", FakeGitHub.collect(id: "5001", raw: FakeGitHub.project(name: "lamp-1", id: "5001")))
        await desk.settled()
        #expect(project.status == 200 && Self.spots(desk) == 0)

        desk.fake.holding = true
        _ = try await desk.agent.post("/v1/collect", FakeTweets.collect("save", root: "200", [FakeTweets.tweet("200", text: G.window)]))
        for _ in Patience() { guard Self.spots(desk) == 0 else { break }; try await Task.sleep(for: .milliseconds(10)) }
        try await G.use(desk.agent, nil)
        desk.fake.holding = false
        await desk.settled()
        #expect(Self.spots(desk) == 1 && model.asked.isEmpty)
        #expect(try Self.jobs(desk) == 0)
        #expect(try desk.agent.rows("SELECT COUNT(*) FROM filing_queue")[0][0].integer == 0)
    }

    @Test("没给「自动归类」选模型：那一页写着不会自己认，选上以后马上就不写了") func manual() async throws {
        let desk = try await Self.open(Model(Pick(G.boat)), decide: false)
        defer { desk.close() }
        #expect(try await Page.reply(desk.agent).manual == true)
        let model = try #require(try await desk.agent.get(AIModelAPI.models).body["models"].array?.last?["id"].string)
        let said = try await Page.said(desk.agent) { try await desk.choose(model) }
        #expect(said.prompts == [], "防：在设置里选好了，开着的这一页还写着没选")
        let page = try await Page.reply(desk.agent)
        #expect(page.manual == nil && page.unset == nil)
    }

    @Test("试跑认得准不准：几种问法一回问完，不写问哪句的问正式那一道；什么都不记、不排；标了「不给其他 AI 看」的不收") func trial() async throws {
        let desk = try await Self.open(Model(Pick(G.boat)), decide: false)
        defer { desk.close() }
        let item = try await desk.save("100", "拿去用：\(G.boat)")
        func ask(_ questions: String) async throws -> TestAgent.Reply {
            try await desk.post(PromptAPI.trial, #"{"id": \#(item), "questions": [\#(questions)]}"#)
        }
        #expect(try await ask("").status == 428)
        try await desk.choose(try #require(try await desk.agent.get(AIModelAPI.models).body["models"].array?.last?["id"].string))
        desk.fake.chance = { $0 == PromptSpotting.question ? 0.96 : $0 == "能直接复制吗？" ? 0.7 : 0.2 }
        let several = try await ask(#""能直接复制吗？", "是不是教程？""#)
        #expect(several.status == 200, "\(several.body)")
        #expect(several.body["chances"] == .array([.double(0.7), .double(0.2)]) && several.body["by"].string == "假的 Jev")
        #expect(desk.fake.asked.last?.content == "拿去用：\(G.boat)")
        #expect(try await ask("").body["chances"] == .array([.double(0.96)]))
        #expect(try Self.jobs(desk) == 0)
        #expect(try desk.agent.rows("SELECT COUNT(*) FROM filing_judgements")[0][0].integer == 0)
        _ = try await desk.agent.agent.library.mark(.init(ids: [item], withheld: true))
        #expect(try await ask("").status == 409)
    }
}
