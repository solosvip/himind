import Foundation
import Shared
import Testing
@testable import Agent

/// 自动放分类、新建分类以后找一遍：接口不通时怎么等、怎么停、怎么自己接上（待定第 300 张）。底子是 AutoFilingTests 那一套，内容全是编的。
@Suite struct AutoFilingTroubleTests {
    typealias Desk = AutoFilingTests.Desk
    typealias Refusal = FakeDecisionServer.Refusal

    static let broke = Refusal(status: 402, said: "Insufficient credits")

    private func stuck(_ desk: Desk) async throws -> JSONValue { try await desk.agent.get(FilingAPI.stuck).body }

    private func filed(_ desk: Desk, _ item: Int64, _ category: Int64) async throws -> Bool { try await desk.places(item).all == [category] }

    @Test("接口一时不通：整队等着，不记在哪一条上，到点自己接着归；要等几个钟头的写额度用完、几点再试、还剩几条") func waits() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let camping = try await desk.create("露营")
        desk.fake.chance = { _ in 0.99 }
        desk.fake.busy = 1
        let first = try await desk.save("100", "帐篷怎么搭"), second = try await desk.save("200", "睡袋怎么挑")
        #expect(desk.fake.refused == 1 && desk.fake.asked.isEmpty, "防：第一条说太频繁了，后面的照样一条条敲门")
        #expect(try await stuck(desk)["stopped"] == .null, "一会儿就好的不打扰他")
        #expect(try desk.agent.rows("SELECT SUM(attempts) FROM filing_queue")[0][0].integer == 0)
        desk.clock.advance(seconds: 8)
        await desk.settled()
        let both = try await (filed(desk, first, camping), filed(desk, second, camping))
        #expect(both == (true, true))

        desk.fake.busyWait = "36000s"
        desk.fake.busy = 1
        let third = try await desk.save("300", "营地灯怎么选")
        let shown = try await stuck(desk)
        #expect(shown["stopped"].string == "所选模型的额度已用完" && shown["waiting"].int == 1 && shown["until"].string != nil, "\(shown)")
        desk.clock.advance(hours: 10.1)
        await desk.settled()
        #expect(try await filed(desk, third, camping))
        #expect(try await stuck(desk)["stopped"] == .null)
    }

    @Test("余额用完：整队停住，写为什么、几点再试、还剩几条；充了钱到点自己接上；点重试、改模型设置马上接上") func broke() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let camping = try await desk.create("露营")
        desk.fake.chance = { _ in 0.99 }
        desk.fake.refuses = Self.broke
        let first = try await desk.save("100", "帐篷怎么搭")
        try await desk.save("200", "睡袋怎么挑")
        let shown = try await stuck(desk)
        #expect(desk.fake.asked.count == 1, "防：停住了还一条条问")
        #expect(shown["stopped"].string == "所选模型的账户余额不足" && shown["waiting"].int == 2 && shown["items"].array?.isEmpty == true, "\(shown)")
        // 没充：一回比一回隔得久；同一条连着两回以后换别的试，再后来只问不相干的
        for wait in [61.0, 301, 901, 1801] {
            desk.clock.advance(seconds: wait)
            await desk.settled()
        }
        #expect(desk.fake.asked.count == 5 && desk.fake.asked.last?.content == "一加一等于二。", "\(desk.fake.asked.map(\.content))")
        desk.fake.refuses = nil
        desk.clock.advance(seconds: 3601)
        await desk.settled()
        #expect(try await filed(desk, first, camping))
        #expect(try await stuck(desk)["stopped"] == .null)
        #expect(try desk.agent.rows("SELECT COUNT(*) FROM filing_queue")[0][0].integer == 0)

        // 不等到点，点「重试」
        desk.fake.refuses = Self.broke
        let third = try await desk.save("300", "营地灯怎么选")
        desk.fake.refuses = nil
        await desk.settled()
        #expect(try await !filed(desk, third, camping), "还没到点")
        #expect(try await desk.post(FilingAPI.retry, "").status == 200)
        await desk.settled()
        #expect(try await filed(desk, third, camping))
    }

    @Test("有一条接口怎么都不收：别的照归，只有它没归；内容不让过的问一回就放下，不一遍遍送") func one() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let camping = try await desk.create("露营")
        desk.fake.chance = { _ in 0.99 }
        // 说法没见过，像整个接口不行
        desk.fake.refuses = Refusal(status: 403, said: "Forbidden by rule 17", only: "河灯")
        let odd = try await desk.save("100", "河灯怎么放")
        let good = try await desk.save("200", "睡袋怎么挑")
        for wait in [61.0, 301, 901] {
            desk.clock.advance(seconds: wait)
            await desk.settled()
        }
        #expect(try await filed(desk, good, camping))
        #expect(try await stuck(desk)["stopped"] == .null)
        let later = try await desk.save("300", "营地灯怎么选")
        #expect(try await filed(desk, later, camping), "防：为一条停住整队")
        #expect(try await !filed(desk, odd, camping))

        // 认得出是内容不让过
        desk.fake.refuses = Refusal(status: 403, said: "内容审核未通过", only: "纸船")
        let refused = try await desk.save("400", "纸船怎么折")
        func sent() -> Int { desk.fake.asked.filter { $0.content == "纸船怎么折" }.count }
        for _ in 0..<3 {
            desk.clock.advance(days: 1)
            await desk.settled()
        }
        #expect(sent() == 1)
        let shown = try await stuck(desk)
        #expect(shown["items"].array?.compactMap { $0["id"].int }.contains(refused) == true && shown["stopped"] == .null)
    }

    @Test("找一遍：余额用完不停下，那一行写为什么、几点再试，到点接着找；内容不让过的跳过") func finds() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        _ = try await desk.save("100", "河灯怎么放")
        let tent = try await desk.save("101", "帐篷怎么搭")
        let camping = try await desk.create("露营"), finder = desk.agent.agent.categoryFinder, naps = Naps()
        desk.fake.judge = { content, _ in content.contains("帐篷") ? 0.95 : 0.1 }
        desk.fake.refuses = Self.broke
        await finder.tune(pause: { seconds in
            await naps.nap(seconds) { desk.fake.refuses = nil }
        })
        #expect(try await desk.post(FindAPI.start, #"{"categories":[\#(camping)]}"#).status == 200)
        await finder.wake()
        for _ in Patience() { if await naps.seconds.isEmpty { try await Task.sleep(for: .milliseconds(10)) } else { break } }
        func row() async throws -> JSONValue? { try await desk.agent.get(FindAPI.finds).body["finds"].array?.first { $0["category"].int == camping } }
        let waiting = try #require(try await row())
        #expect(waiting["state"].string == "finding" && waiting["problem"] == .null, "防：停在那等他点")
        #expect(waiting["waiting"]["why"].string == "refused" && waiting["waiting"]["problem"].string == "所选模型的账户余额不足", "\(waiting)")
        await naps.wake()
        await finder.idle()
        let done = try #require(try await row())
        #expect(done["state"].string == "done" && done["found"].array?.compactMap { $0["id"].int } == [tent])
        #expect(await naps.seconds == [60])

        desk.fake.refuses = Refusal(status: 403, said: "内容审核未通过", only: "河灯")
        let river = try await desk.create("河边")
        #expect(try await desk.post(FindAPI.start, #"{"categories":[\#(river)]}"#).status == 200)
        await finder.wake()
        await finder.idle()
        #expect(try desk.agent.rows("SELECT state FROM category_finds WHERE category_id = \(river)").first?[0].text == "done", "防：一条不让过，后面的都不找了")
    }

    /// 等的时候停在这，检查看完了再放它醒
    private actor Naps {
        private(set) var seconds: [Double] = []
        private var held: CheckedContinuation<Void, Never>?

        func nap(_ time: Double, then: @Sendable () -> Void) async {
            seconds.append(time)
            await withCheckedContinuation { held = $0 }
            then()
        }

        func wake() {
            held?.resume()
            held = nil
        }
    }
}
