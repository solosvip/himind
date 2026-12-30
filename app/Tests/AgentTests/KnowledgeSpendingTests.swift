import Foundation
import Shared
import Testing
@testable import Agent

// 知识库问 AI 花了多少的账本，和设置「统计」里「知识库」那一组（知识库第 08 张）。用假的模型，内容全是编的。
@Suite struct KnowledgeSpendingTests {
    typealias Run = SettlerTests.Run

    static func knowledge(_ run: Run) async throws -> StatsAPI.Knowledge? { try await run.library.stats().knowledge }

    /// 这几个模型一共被问了几回、收到多少字
    static func heard(_ models: SettleModel...) -> (asks: Int, characters: Int) {
        let questions = models.flatMap { model in [.split, .place, .verify, .write].flatMap { model.asked($0) } }
        return (questions.count, questions.reduce(0) { $0 + $1.count })
    }

    @Test("记账：同一天、同一种活、同一个模型往一行里加；有一回没报花了多少，原来记着的钱不动；没问过的不记") func adds() async throws {
        try await KnowledgeLibraryTests.library().withKnowledge { store in
            let book = KnowledgeSpending(store.database)
            #expect(try book.total(since: "2026-11-01") == .init())
            try book.add(.init(asks: 1, sent: 100, got: 10), .split, model: "甲", on: "2026-11-09")
            try book.add(.init(asks: 2, sent: 200, got: 20, cost: 250), .split, model: "甲", on: "2026-11-09")
            try book.add(.init(asks: 1, sent: 50, got: 5), .split, model: "甲", on: "2026-11-09")
            try book.add(.init(asks: 1, sent: 7, got: 3, cost: 40, worth: 900), .settle, model: "甲", on: "2026-11-09")
            try book.add(.init(asks: 1, sent: 6, got: 2), .split, model: "乙", on: "2026-11-10")
            try book.add(.init(), .split, model: "乙", on: "2026-11-11")
            #expect(try book.tree(since: "2026-11-01") == (40, 900), "读收藏、写进树的才算，拆条目的不算")
            try book.add(.init(asks: 1, sent: 1, got: 1, worth: 100), .study, model: "甲", on: "2026-11-01")
            try book.add(.init(asks: 1, sent: 1, got: 1), .study, model: "甲", on: "2026-11-01")
            #expect(try book.tree(since: "2026-11-01") == (40, 1_000) && book.tree(since: "2026-11-10") == (nil, nil))
            try store.database.execute("DELETE FROM kb_spent WHERE work = 'study'")
            let rows = try store.database.rows("SELECT day, work, model, asks, sent, got, cost FROM kb_spent ORDER BY day, work DESC")
                .map { row in row.prefix(3).map { $0.text ?? "" } + row.dropFirst(3).map { $0.integer.map(String.init) ?? "没报" } }
            #expect(rows == [["2026-11-09", "split", "甲", "4", "350", "35", "250"], ["2026-11-09", "settle", "甲", "1", "7", "3", "40"],
                             ["2026-11-10", "split", "乙", "1", "6", "2", "没报"]])
            #expect(try book.total(since: "2026-11-10") == .init(asks: 6, recent: 1, sent: 363, got: 40, cost: 290))
        }
    }

    @Test("日子照资料库的时区记；最近 30 天和统计里那排柱子是同一段：29 天前那天算，再早一天不算") func recent() async throws {
        let library = try Library(root: try StatsTests.root(), now: { StatsTests.at("2026-12-02 00:30:00") }, timeZone: StatsTests.zone)
        try await library.knowledgeSpent(.init(asks: 1, sent: 1, got: 1), .split, model: "甲")
        let days = try await library.withKnowledge { store in
            let book = KnowledgeSpending(store.database)
            for (day, asks) in [("2026-11-03", 10), ("2026-11-02", 100)] { try book.add(.init(asks: asks, sent: 1, got: 1), .settle, model: "甲", on: day) }
            return try store.database.rows("SELECT day FROM kb_spent WHERE work = 'split'").map { $0[0].text }
        }
        // 上海零点半，按世界时间还是前一天
        #expect(days == ["2026-12-02"])
        let knowledge = try await library.stats().knowledge
        #expect(knowledge?.asks == 111 && knowledge?.recentAsks == 11, "\(String(describing: knowledge))")
    }

    @Test("一次都没拆过没有这一组。拆一条、长到树上：几个主题、条目都数得对，问了几回、多少字、多少钱和那一件记的一样；重拆、彻底删掉收藏，花了的不变少")
    func wholeWay() async throws {
        let run = try await SettlerTests.start(SettleModel(SettlerTests.rules, online: true, cost: 1200), online: true)
        defer { run.stop() }
        #expect(try await Self.knowledge(run) == nil, "只加了一根主干，还没拆过")
        let job = try await SettlerTests.keep(run, "101", [SettlerTests.warm, SettlerTests.finer])
        let spent = try #require(job.spent), heard = Self.heard(run.model)
        #expect(run.model.asked == "拆归查写" && spent.asks == 4 && spent.sent == heard.characters && spent.cost == 0.0048, "\(spent)")
        #expect(try await Self.knowledge(run) == .init(topics: 1, trunks: 1, entries: 1, items: 1, waiting: 0, asks: 4, recentAsks: 4, sent: spent.sent,
                                                       got: spent.got, cost: 0.0048))

        // 重拆：那一件从头记，账本接着加
        let again = try #require(try await SettlerTests.keep(run, "101", [SettlerTests.warm, SettlerTests.finer]).spent)
        let after = try #require(try await Self.knowledge(run))
        #expect(again.asks < after.asks && after.asks == Self.heard(run.model).asks && after.sent == Self.heard(run.model).characters, "\(again) \(after)")

        let item = try #require(try await run.library.extractItem("x/101"))
        _ = try await run.library.trash(.init(ids: [item], trashed: true))
        _ = try await run.library.purge(.init(ids: [item]))
        #expect(try await run.library.listedExtracts().isEmpty)
        #expect(try await Self.knowledge(run) == after)
    }

    @Test("拆到一半后台关了再开：问过几回就记几回，关的时候正问着的那一回也记，不多不少") func restarts() async throws {
        let first = SettleModel(SettlerTests.rules) { kind, nth in kind == .split && nth == 2 ? .hangs : .usual }
        let run = try await SettlerTests.start(first)
        _ = try await SettlerTests.begin(run, [("101", SettlerTests.lin, [SettlerTests.warm]), ("102", SettlerTests.mu, [SettlerTests.finer])])
        try await ExtractTests.until("问到第二条") { first.asked(.split).count == 2 }
        await run.settler.wake()
        await run.settler.idle()
        await run.extractor.stop()
        await run.settler.stop()
        let half = try #require(try await Self.knowledge(run)), heard = Self.heard(first)
        #expect(half.asks == heard.asks && half.sent == heard.characters && half.entries == 1, "\(first.asked) \(half)")
        run.stop(keepLibrary: true)

        let again = try await SettlerTests.start(on: run.agent.library)
        defer { again.stop() }
        try await ExtractTests.until("开起来自己接着拆完第二条") { try await Self.knowledge(again)?.entries == 2 }
        await SettlerTests.settle(again)
        let whole = try #require(try await Self.knowledge(again)), all = Self.heard(first, again.model)
        #expect(whole.asks == all.asks && whole.sent == all.characters && whole.cost == nil, "\(again.model.asked) \(whole)")
    }

    @Test("没成的那几回问了就算；设置里的试跑也算，知识库里一份不多") func missedAndTried() async throws {
        let model = SettleModel(SettlerTests.rules) { kind, _ in kind == .split ? .fails(.init(message: "太频繁了", temporary: .busy, wait: 600)) : .usual }
        let run = try await SettlerTests.start(model)
        defer { run.stop() }
        let job = try await SettlerTests.keep(run, "101", [SettlerTests.warm])
        #expect(job.state == .queued && job.spent?.asks == 1, "\(job)")
        #expect(try await Self.knowledge(run)?.asks == 1)

        model.now { _, _ in .usual }
        let begun = try await run.agent.post(KnowledgeAPI.extractTry, .object(["key": .string("x/101"), "body": .string("只拆做法。")]), origin: nil)
        let id = try #require(begun.body["id"].string)
        try await ExtractTests.until("试跑做完") {
            let seen = try await run.agent.send("GET", "\(KnowledgeAPI.extractTry)?id=\(id)&wait=1", origin: nil)
            return seen.body["state"].string != "running"
        }
        let heard = Self.heard(model), knowledge = try #require(try await Self.knowledge(run))
        #expect(knowledge.asks == 2 && knowledge.asks == heard.asks && knowledge.sent == heard.characters, "\(knowledge)")
        #expect(knowledge.topics == 0 && knowledge.trunks == 0 && knowledge.entries == 0, "有一根主干，底下还没有主题")
    }
}
