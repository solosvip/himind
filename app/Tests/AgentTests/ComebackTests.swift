import Foundation
import Shared
import Testing
@testable import Agent

/// 整队停住以后自己再来（待定第 300 张，Comeback）：不用他来点「重试」。先看怎么算，再拿排着队问 AI 的几样各走一遍。内容全是编的。
@Suite struct ComebackTests {
    typealias Failure = AIClient.Failure
    typealias Translate = AutoTranslateTests

    static let refused = Failure(message: "接口拒绝了请求（403）", brief: "接口拒绝了请求")
    static let start = Date(timeIntervalSince1970: 1_794_000_000)

    @Test("一回比一回来得稀，一直有下一回；要花钱的来得更稀；成了就从头算") func waits() {
        var back = Comeback<Never>(ComebackPace())
        #expect(back.left(Self.start) == 0 && back.next(Self.start) == nil, "重开以后马上试一回")
        func times(costly: Bool) -> [TimeInterval] {
            back.reset()
            return (0..<7).map { _ in
                back.stopped(costly: costly, Self.start)
                return back.left(Self.start)
            }
        }
        #expect(times(costly: false) == [60, 300, 900, 1800, 3600, 3600, 3600])
        #expect(times(costly: true) == [1, 2, 4, 8, 24, 24, 24].map { $0 * 3600 })
        #expect(back.next(Self.start) == Self.start.addingTimeInterval(24 * 3600) && back.next(Self.start.addingTimeInterval(25 * 3600)) == nil)
        #expect(back.over().isEmpty && back.left(Self.start) == 0)
    }

    @Test("连着两回停在同一件上的先放一边，拿别的试；别的成了、问句不相干的答得了，就是它自己的事，往后不为它停") func doubts() {
        var back = Comeback<String>(ComebackPace())
        back.stopped(on: "甲", 1, Self.refused, Self.start)
        #expect(back.aside.isEmpty)
        back.stopped(on: "甲", 1, Self.refused, Self.start)
        #expect(back.aside == [1])
        back.proved()
        #expect(back.aside.isEmpty && back.blames(1) && back.left(Self.start) == 0, "接口答得了：再给它一回，还不行就记在它头上")
        back.reset()
        for _ in 0..<2 { back.stopped(on: "甲", 1, Self.refused, Self.start) }
        back.stopped(on: "乙", 2, Self.refused, Self.start)
        let guilty = back.over()
        #expect(guilty.map(\.job) == ["甲"] && back.blames(1) && !back.blames(2), "乙只停过一回，说不准")
        back.reset()
        #expect(!back.blames(1), "换了模型、点了重试：重新来过")
    }

    // MARK: - 各队走一遍

    @Test("翻译：停住了写着几点再试，到点自己接上；后台重开的马上试一回") func translates() async throws {
        let speaker = Translate.Speaker(), clock = TestClock(), agent = try await Translate.start(speaker, clock: clock)
        speaker.fails = .init(message: "余额不足")
        try await Translate.save(agent, [FakeTweets.tweet("100", text: Translate.root, lang: "en")])
        await Translate.settle(agent)
        #expect(try await Translate.state(agent).until == clock.date.addingTimeInterval(60))
        clock.advance(seconds: 61)
        await Translate.settle(agent)
        let still = try await Translate.state(agent)
        #expect(speaker.asked.count == 2 && still.stopped == "余额不足" && still.until == clock.date.addingTimeInterval(300), "\(still)")
        await Translate.settle(agent)
        #expect(speaker.asked.count == 2, "防：还没到时候就一遍遍敲门")
        agent.stop(keepLibrary: true)

        speaker.fails = nil
        let again = try await Translate.start(speaker, choose: false, on: agent.library, clock: clock)
        defer { again.stop() }
        await Translate.settle(again)
        #expect(try await Translate.state(again) == TranslateAPI.Auto())
        #expect(try await Translate.detail(again).root.translation != nil)
    }

    @Test("翻译：有一条接口怎么都不收、说法又没见过：拿别的试出来是它自己的事，别的照翻，不为它停住整队") func finds() async throws {
        let speaker = Translate.Speaker(), clock = TestClock(), agent = try await Translate.start(speaker, clock: clock)
        defer { agent.stop() }
        speaker.fails = Self.refused
        speaker.only = [Translate.root]
        try await Translate.save(agent, [FakeTweets.tweet("100", text: Translate.root, lang: "en")])
        await Translate.settle(agent)
        #expect(try await Translate.state(agent).stopped == "接口拒绝了请求")
        for n in 2...3 { try await Translate.save(agent, [FakeTweets.tweet("\(n)00", text: "\(Translate.second) \(n)", lang: "en")], root: "\(n)00") }
        // 1 分钟、5 分钟、15 分钟：最晚第三回就拿别的试
        for wait in [61.0, 301, 901] {
            clock.advance(seconds: wait)
            await Translate.settle(agent)
        }
        let state = try await Translate.state(agent)
        #expect(state.stopped == nil && state.waiting <= 1, "\(state)")
        for id in [Int64(2), 3] { #expect(try await Translate.detail(agent, id).root.translation != nil, "第 \(id) 条") }
        // 它自己过 5 分钟、1 小时、6 小时再来，都不停住别的
        for _ in 0..<4 {
            clock.advance(hours: 7)
            await Translate.settle(agent)
        }
        try await Translate.save(agent, [FakeTweets.tweet("400", text: "\(Translate.second) 4", lang: "en")], root: "400")
        await Translate.settle(agent)
        #expect(try await Translate.detail(agent, 4).root.translation != nil)
        #expect(try await Translate.detail(agent, 1).auto == .init(phase: .failed, problem: "接口拒绝了请求"))
    }

    @Test("翻译：只有这一条、接口怎么都不收：先问句不相干的，不一遍遍把它送过去；接口通了再给它一回，还不行只记在它头上") func alone() async throws {
        let speaker = Translate.Speaker(), clock = TestClock(), agent = try await Translate.start(speaker, clock: clock)
        defer { agent.stop() }
        (speaker.fails, speaker.only) = (Self.refused, [Translate.root])
        try await Translate.save(agent, [FakeTweets.tweet("100", text: Translate.root, lang: "en")])
        func sent() -> Int { speaker.asked.filter { !$0.isEmpty }.count }
        await Translate.settle(agent)
        clock.advance(seconds: 61)
        await Translate.settle(agent)
        #expect(sent() == 2 && speaker.asked.count == 2)
        // 接口整个不通：只问不相干的那句，不碰这一条
        speaker.only = []
        for wait in [301.0, 901, 1801] {
            clock.advance(seconds: wait)
            await Translate.settle(agent)
        }
        let still = try await Translate.state(agent)
        #expect(sent() == 2 && speaker.asked.count == 5 && still.stopped == "接口拒绝了请求" && still.until != nil, "\(still)")
        // 接口好了，就这一条还是不收
        speaker.only = [Translate.root]
        clock.advance(seconds: 3601)
        await Translate.settle(agent)
        #expect(try await Translate.state(agent).stopped == nil)
        #expect(sent() == 3, "防：同一条内容一遍遍送过去，账号都可能被停")
    }

    @Test("翻译：内容不让过的不自己再来，等他点") func reviewed() async throws {
        let speaker = Translate.Speaker(), clock = TestClock(), agent = try await Translate.start(speaker, clock: clock)
        defer { agent.stop() }
        speaker.fails = .init(message: "内容审计未通过", brief: AIClient.reviewed, reach: .thisOne)
        try await Translate.save(agent, [FakeTweets.tweet("100", text: Translate.root, lang: "en")])
        await Translate.settle(agent)
        let asked = speaker.asked.count
        clock.advance(days: 2)
        await Translate.settle(agent)
        #expect(speaker.asked.count == asked)
        #expect(try await Translate.detail(agent).auto == .init(phase: .failed, problem: AIClient.reviewed))
    }

    @Test("翻译：几段里有一段内容不让过：对半分开找出来，留着原文，别的段、别的评论照翻；整条都不让过的只记在它自己头上") func parts() async throws {
        let speaker = Translate.Speaker(), agent = try await Translate.start(speaker)
        defer { agent.stop() }
        speaker.fails = .init(message: "内容审计未通过", brief: AIClient.reviewed, reach: .thisOne)
        speaker.only = [Translate.second]
        try await Translate.save(agent, Translate.thread())
        await Translate.settle(agent)
        let shown = try await Translate.detail(agent)
        #expect(shown.root.translation?.text == "译：" + Translate.root && Translate.comments(shown).count == 1, "\(shown.root)")
        #expect(try await Translate.state(agent) == TranslateAPI.Auto(), "防：一段不让过，整条没翻成，整队停住")

        speaker.only = [Translate.root]
        try await Translate.save(agent, [FakeTweets.tweet("200", text: Translate.root, lang: "en")], root: "200")
        try await Translate.save(agent, [FakeTweets.tweet("300", text: "\(Translate.second) 3", lang: "en")], root: "300")
        await Translate.settle(agent)
        #expect(try await Translate.state(agent).stopped == nil)
        #expect(try await Translate.detail(agent, 3).root.translation != nil)
        #expect(try await Translate.detail(agent, 2).root.translation == nil)
    }

    @Test("项目介绍、整理提示词：停住了到点自己接上") func writes() async throws {
        let clock = TestClock(), broken = Failure(message: "余额不足")
        let writer = GitHubIntroWritingTests.Model { _, nth in nth == 1 ? .fails(broken) : .usual }
        let intros = try await GitHubIntroWritingTests.start([writer], clock: clock)
        defer { intros.stop() }
        let project = try await GitHubIntroWritingTests.save(intros, 1)
        await GitHubIntroWritingTests.settle(intros)
        #expect(try await GitHubIntroWritingTests.state(intros).stopped == "余额不足")
        clock.advance(seconds: 61)
        await GitHubIntroWritingTests.settle(intros)
        #expect(try await GitHubIntroWritingTests.state(intros).stopped == nil)
        #expect(try await GitHubIntroWritingTests.project(intros, project).intro != nil)

        typealias Gather = PromptGatherTests
        let reader = PromptModel { _, _ in .fails(broken) }, agent = try await Gather.start(reader, clock: clock)
        defer { agent.stop() }
        let item = try await Gather.save(agent, [FakeTweets.tweet("100", text: Gather.boat)])
        #expect(try await Gather.gather(agent, item) == .init(phase: .failed, problem: "余额不足"))
        await agent.agent.promptGatherer.idle()
        reader.now(PromptModel.Pick(Gather.boat))
        clock.advance(seconds: 61)
        await agent.agent.promptGatherer.wake()
        await agent.agent.promptGatherer.idle()
        #expect(try await agent.agent.library.promptsStopped() == nil)
        #expect(try await Gather.gathering(agent, item).made == 1)
    }

    @Test("存到知识库：拆的、归的停住了到点自己接上；没选模型的一直等他选") func keeps() async throws {
        let clock = TestClock(), broken = Failure(message: "余额不足")
        let splitter = ExtractTests.Model { _, nth in nth == 1 ? .failure(broken) : .success(ExtractTests.good) }
        let run = try await ExtractTests.start(splitter, clock: clock)
        defer { run.agent.stop() }
        _ = try await ExtractTests.begin(run)
        await run.extractor.idle()
        let stuck = try await ExtractTests.job(run)
        #expect(stuck.why == "余额不足" && stuck.until == clock.date.addingTimeInterval(60), "进度窗口里写着几点再试：\(stuck)")
        clock.advance(seconds: 61)
        await run.extractor.wake()
        await run.extractor.idle()
        #expect(try await ExtractTests.job(run).state == .done && splitter.asked.count == 2)

        typealias Walk = SettlerTests
        let settler = SettleModel(Walk.rules) { kind, nth in kind == .place && nth == 1 ? .fails(broken) : .usual }
        let tree = try await Walk.start(settler, clock: clock)
        defer { tree.stop() }
        _ = try await Walk.begin(tree, [("101", Walk.lin, [Walk.warm])])
        await Walk.settle(tree)
        let held = try await Walk.job(tree, "101")
        #expect(held.why == "余额不足" && held.until == clock.date.addingTimeInterval(60), "\(held)")
        clock.advance(seconds: 61)
        await Walk.settle(tree)
        #expect(try await Walk.job(tree, "101").state == .done)
        #expect(await tree.settler.status.until == nil)
    }
}
