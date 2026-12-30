import Foundation
import os
import Shared
import Synchronization
import Testing
@testable import Agent

// 沉淀没成的时候（知识库第 05 张）：哪一件先放着、隔多久再来，模型忙、密钥不对、用户停下、换了模型、归着的时候树动过各怎么办。内容全是编的。
@Suite struct SettlerStuckTests {
    typealias Model = SettleModel
    typealias Walk = SettlerTests

    static let garbled = "好的，我来看看。"

    /// 四条收藏，一条一句，各是一个主题
    static let four = (1...4).map { Model.Rule(says: "编的第\($0)句做法", topic: "编的第\($0)个问题") }
    static let items = (1...4).map { (id: "10\($0)", by: Walk.lin, says: ["编的第\($0)句做法"]) }

    @Test("归类的回答两回都认不得：这一份先放着，写清为什么、几点再来；到时候自己再来一回，归成了那几个字就没了") func comesBack() async throws {
        let clock = TestClock(), model = Model(Self.four) { kind, nth in kind == .place && nth <= 2 ? .says(Self.garbled) : .usual }
        let run = try await Walk.start(model, clock: clock)
        defer { run.stop() }
        _ = try await Walk.begin(run, Array(Self.items.prefix(2)))
        await Walk.settle(run)
        let missed = try await Walk.job(run, "101")
        #expect(missed.state == .done && missed.unplaced == .init(entries: 1, why: "无法识别 AI 的回复", until: clock.date.addingTimeInterval(3600)), "\(missed)")
        #expect(try await Walk.job(run, "102").grew?.count == 1, "不拦后面的")

        clock.advance(hours: 0.5)
        await Walk.settle(run)
        #expect(model.asked(.place).count == 3)
        clock.advance(hours: 0.6)
        await Walk.settle(run)
        let done = try await Walk.job(run, "101")
        #expect(done.state == .done && done.unplaced == nil && done.grew?.map(\.topic.name) == ["编的第1个问题"], "\(done)")
    }

    @Test("连着三件一样都没做成：整队停住，后面的不问，写明在等用户；换个模型，没成的也马上重新来") func stopsAll() async throws {
        let bad = Model(Self.four) { kind, _ in kind == .place ? .says(Self.garbled) : .usual }, good = Model(Self.four, name: "另一个假的模型")
        let run = try await Walk.start(bad, others: [good])
        defer { run.stop() }
        _ = try await Walk.begin(run, Self.items)
        await Walk.settle(run)
        #expect(bad.asked(.place).count == 6, "三份各问两回，第四份没问")
        let held = try await Walk.job(run, "104")
        #expect(held.state == .settling && held.why == "连续 3 次沉淀失败：无法识别 AI 的回复" && held.waits == nil, "\(held)")
        #expect(try await Walk.job(run, "101").unplaced?.entries == 1)

        try await Walk.use(run, "knowledgeSettle", "fake1")
        try await ExtractTests.until("换了模型接着归") { try await Walk.topics(run).count == 4 }
        await Walk.settle(run)
        #expect(good.asked(.place).count == 4)
        for item in Self.items { #expect(try await Walk.job(run, item.id).state == .done) }
    }

    @Test("模型忙：写着几点接着做，问成过的不重问；点重试马上接上，到点了自己也接上") func busy() async throws {
        let busy = AIClient.Failure(message: "太频繁了", temporary: .busy, wait: 600), soon = AIClient.Failure(message: "太频繁了", temporary: .busy, wait: 0.2)
        let model = Model(SettlerTests.rules) { kind, nth in
            if kind == .verify, nth == 1 { return .fails(busy) }
            return kind == .write && nth == 1 ? .fails(soon) : .usual
        }
        let run = try await Walk.start(model)
        defer { run.stop() }
        let ids = try await Walk.begin(run, [("101", Walk.lin, [Walk.warm])])
        await Walk.settle(run)
        let held = try await Walk.job(run, "101")
        #expect(held.state == .settling && held.waits == "模型繁忙，稍后自动继续" && (held.until?.timeIntervalSinceNow ?? 0) > 500 && held.unplaced == nil, "\(held)")
        #expect(model.asked == "拆归查")

        try await Walk.press(run, KnowledgeAPI.extractRetry, ids[0])
        try await ExtractTests.until("到点了自己写完") { try await Walk.job(run, "101").state == .done }
        #expect(model.asked == "拆归查查写写", "\(model.asked)")
    }

    @Test("密钥不对：整队停住写清原因，改好点重试接上") func wrongKey() async throws {
        let model = Model(SettlerTests.rules) { kind, _ in kind == .place ? .fails(.init(message: "密钥不对")) : .usual }
        let run = try await Walk.start(model)
        defer { run.stop() }
        let ids = try await Walk.begin(run, [("101", Walk.lin, [Walk.warm])])
        await Walk.settle(run)
        let held = try await Walk.job(run, "101")
        #expect(held.state == .settling && held.why == "密钥不对" && held.unplaced == nil && model.asked == "拆归", "\(held)")
        model.now { _, _ in .usual }
        try await Walk.press(run, KnowledgeAPI.extractRetry, ids[0])
        await Walk.settle(run)
        #expect(try await Walk.job(run, "101").state == .done && model.asked == "拆归归查写")
    }

    @Test("归到一半换了模型：原来那个模型没归成的不算数，不拿它的原因停住整队，照新选的再归") func switched() async throws {
        let holding = OSAllocatedUnfairLock(initialState: true)
        let old = Model(SettlerTests.rules) { kind, _ in
            guard kind == .place else { return .usual }
            while holding.withLock({ $0 }), !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
            return .fails(.init(message: "密钥不对"))
        }
        let new = Model(SettlerTests.rules, name: "另一个假的模型")
        let run = try await Walk.start(old, others: [new])
        defer { run.stop() }
        _ = try await Walk.begin(run, [("101", Walk.lin, [Walk.warm])])
        try await ExtractTests.until("正在归") { old.asked == "拆归" }
        try await Walk.use(run, "knowledgeSettle", "fake1")
        holding.withLock { $0 = false }
        try await ExtractTests.until("照新选的归完") { try await Walk.job(run, "101").state == .done }
        #expect(old.asked == "拆归" && new.asked == "归查写", "\(old.asked) \(new.asked)")
    }

    @Test("正归着时点停下：这一问作废，不再往下问；点重试接着归。后来又存一条，停下的照旧停着") func stops() async throws {
        let model = Model(SettlerTests.rules) { kind, nth in kind == .place && nth == 1 ? .hangs : .usual }
        let run = try await Walk.start(model)
        defer { run.stop() }
        let ids = try await Walk.begin(run, [("101", Walk.lin, [Walk.warm])])
        // 拆好的一存进去归类就醒了，这件活过一会儿才记成拆完：归那一问可能先到，等状态翻过来
        try await ExtractTests.until("正在归") { model.asked == "拆归" ? try await Walk.job(run, "101").state == .settling : false }
        let now = try await Walk.job(run, "101")
        #expect(now.state == .settling && now.waits == nil && now.why == nil, "\(now)")
        try await Walk.press(run, KnowledgeAPI.extractCancel, ids[0])
        await Walk.settle(run)
        #expect(try await Walk.job(run, "101").state == .canceled && model.asked == "拆归")

        try await Walk.keep(run, "102", [Walk.finer], by: Walk.mu)
        #expect(try await Walk.topic(run).sources.map(\.key) == ["x/102"])
        try await Walk.press(run, KnowledgeAPI.extractRetry, ids[0])
        await Walk.settle(run)
        #expect(try await Walk.job(run, "101").state == .done)
        #expect(Set(try await Walk.topic(run).sources.map(\.key)) == ["x/101", "x/102"])
    }

    @Test("正文没写成：归好的照旧在树上，主题那一页写着上次没写成；那一页上点重试只重写它") func unwritten() async throws {
        let model = Model(SettlerTests.rules) { kind, _ in kind == .write ? .says(Self.garbled) : .usual }
        let run = try await Walk.start(model)
        defer { run.stop() }
        let job = try await Walk.keep(run, "101", [Walk.warm])
        let topic = try await Walk.topic(run)
        #expect(job.state == .done && job.grew?.count == 1 && model.asked == "拆归查写写写", "\(job) \(model.asked)")
        #expect(topic.claims.count == 1 && topic.paragraphs.isEmpty && topic.trouble == "正文未通过核对，稍后自动重试", "\(topic.trouble ?? "没写")")

        model.now { _, _ in .usual }
        try await Walk.press(run, KnowledgeAPI.extractRetry, topic.id)
        await Walk.settle(run)
        let again = try await Walk.topic(run)
        #expect(again.trouble == nil && again.paragraphs.count == 2 && model.asked == "拆归查写写写写")
        let gone = try await run.agent.post(KnowledgeAPI.extractRetry, .object(["id": .string("n00000000")]), origin: nil)
        #expect(gone.status == 404 && gone.body["error"].string == "找不到这个主题，可能已被删除", "\(gone.body)")
    }

    @Test("归着的时候用户把那个主题删了：照新的样子重新归一回，不算没成") func movedMeanwhile() async throws {
        let library = Mutex<Library?>(nil), model = Model(SettlerTests.rules)
        let run = try await Walk.start(model)
        defer { run.stop() }
        try await Walk.keep(run, "101", [Walk.warm])
        library.withLock { $0 = run.library }
        let topic = try await Walk.topic(run).id
        model.now { kind, nth in
            if kind == .place, nth == 2, let library = library.withLock({ $0 }) {
                let at = await library.now()
                _ = try? await library.withKnowledge { try $0.change(.init(op: .remove, id: topic), at: at).reply }
            }
            return .usual
        }
        let job = try await Walk.keep(run, "102", [Walk.finer], by: Walk.mu)
        #expect(job.state == .done && job.unplaced == nil && job.grew?.map(\.topic.name) == ["手冲发酸怎么调"], "\(job)")
        #expect(model.asked(.place).count == 3 && model.asked(.place)[1] != model.asked(.place)[2])
    }

    @Test("用户刚加了主干：归好接着就写，不用歇；正改着主题：归照旧，写先歇着，歇够了再写") func restsWhileEditing() async throws {
        let clock = TestClock(), run = try await Walk.start(clock: clock, pace: .init(rest: 120))
        defer { run.stop() }
        let first = try await Walk.keep(run, "101", [Walk.warm])
        #expect(first.state == .done && run.model.asked == "拆归查写", "\(first)")

        let topic = try #require(first.grew?.first?.topic.id)
        try await Walk.change(run, .init(op: .create, to: topic, text: "我试过，磨细有用。", kind: .paragraph))
        let job = try await Walk.keep(run, "102", [Walk.finer], by: Walk.mu)
        #expect(job.state == .settling && job.waits == "已归入知识树，等待更新正文" && job.grew?.count == 1 && run.model.asked == "拆归查写拆归查", "\(job)")
        clock.advance(seconds: 121)
        await Walk.settle(run)
        #expect(try await Walk.job(run, "102").state == .done && run.model.asked == "拆归查写拆归查写")
    }

    @Test("没选沉淀用的模型：拆完就是做完，选上以后自己接着归") func noModel() async throws {
        let run = try await Walk.start()
        defer { run.stop() }
        try await Walk.use(run, "knowledgeSettle", nil)
        let job = try await Walk.keep(run, "101", [Walk.warm])
        #expect(job.state == .done && job.waits == nil && job.why == nil && run.model.asked == "拆", "\(job)")
        try await Walk.use(run, "knowledgeSettle", "fake0")
        await Walk.settle(run)
        #expect(run.model.asked == "拆归查写")
    }
}
