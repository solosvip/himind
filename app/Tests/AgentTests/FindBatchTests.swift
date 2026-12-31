import Foundation
import Shared
import Testing
@testable import Agent

// 「找一遍」一次问一批（快速决策和技能第 18 张）：一批最多 20 条编好号一起问，答案照编号分回每一条；接口说太频繁就照它说的等着接着问；
// 一批没问通退回一条一问。桌子和假模型照 FindTests（AutoFilingTests.Desk）。
@Suite struct FindBatchTests {
    typealias Desk = AutoFilingTests.Desk
    typealias Work = Library.FindWork
    typealias Question = Library.FilingWork.Question

    private func finds(_ desk: Desk) async throws -> [JSONValue] {
        try await desk.agent.get(FindAPI.finds).body["finds"].array ?? []
    }

    private func start(_ desk: Desk, _ ids: [Int64]) async throws {
        #expect(try await desk.post(FindAPI.start, #"{"categories":\#(ids)}"#).status == 200)
    }

    private func settled(_ desk: Desk) async {
        await desk.agent.agent.categoryFinder.wake()
        await desk.agent.agent.categoryFinder.idle()
    }

    private func row(_ desk: Desk, _ category: Int64) async throws -> JSONValue? {
        try await finds(desk).first { $0["category"].int == category }
    }

    private static let camping: @Sendable (String, String) -> Double? = { content, _ in content.contains("帐篷") ? 0.95 : 0.1 }

    /// 等过几回、各等几秒（不真等）
    private actor Waits {
        var seconds: [Double] = []
        func add(_ one: Double) { seconds.append(one) }

        /// 等到等过 count 回
        func reach(_ count: Int) async throws {
            for _ in Patience() { guard seconds.count < count else { break }; try await Task.sleep(for: .milliseconds(10)) }
            try #require(seconds.count >= count, "\(Patience.ranOut)")
        }
    }

    @Test("25 条问两回，第一回 20 条：答案照编号分回每一条，找到的是对的那几条") func batches() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        var tents: [Int64] = []
        for at in 0..<25 {
            let id = try await desk.save("\(300 + at)", at % 5 == 0 ? "帐篷怎么搭，第 \(at) 回" : "今天的午饭，第 \(at) 回")
            if at % 5 == 0 { tents.append(id) }
        }
        let camping = try await desk.create("露营")
        desk.fake.judge = Self.camping
        try await start(desk, [camping])
        await settled(desk)
        let done = try #require(try await row(desk, camping))
        #expect(done["state"].string == "done" && done["asked"].int == 25)
        #expect(done["found"].array?.compactMap { $0["id"].int }.sorted() == tents)
        // 防：还是一条一问；一批装超了
        #expect(desk.fake.asked.map(\.questions.count) == [20, 5])
        let first = try #require(desk.fake.asked.first?.content)
        #expect(first.contains("【第 20 条】\n今天的午饭，第 19 回") && !first.contains("【第 21 条】"))
    }

    @Test("接着找的和刚开始找的一起问：各问各没问过的那几条，分类按出现的先后编号") func mixed() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        for at in 0..<3 { _ = try await desk.save("\(400 + at)", "帐篷第 \(at) 顶") }
        let camping = try await desk.create("露营"), travel = try await desk.create("旅行")
        desk.fake.judge = { _, _ in 0.1 }
        let finder = desk.agent.agent.categoryFinder
        await finder.tune(items: 1)
        desk.fake.holding = true
        try await start(desk, [camping])
        for _ in Patience() { guard desk.fake.asked.isEmpty else { break }; try await Task.sleep(for: .milliseconds(10)) }
        try #require(!desk.fake.asked.isEmpty, "\(Patience.ranOut)")
        _ = try await desk.post(FindAPI.stop, #"{"categories":[\#(camping)]}"#)
        desk.fake.holding = false
        await settled(desk)
        #expect(try await row(desk, camping)?["asked"].int == 1)

        await finder.tune(items: 20)
        try await start(desk, [camping, travel])
        await settled(desk)
        // 第一条只有旅行没问过；后两条两个分类都没问过
        #expect(desk.fake.asked.last?.questions == [
            "第 1 条收藏的内容适合放进分类 1「旅行」吗？",
            "第 2 条收藏的内容适合放进分类 2「露营」吗？", "第 2 条收藏的内容适合放进分类 1「旅行」吗？",
            "第 3 条收藏的内容适合放进分类 2「露营」吗？", "第 3 条收藏的内容适合放进分类 1「旅行」吗？",
        ])
        #expect(desk.fake.asked.count == 2)
        for category in [camping, travel] {
            #expect(try desk.agent.rows("SELECT state FROM category_finds WHERE category_id = \(category)").first?[0].text == "done")
        }
    }

    @Test("暂时不通：照它说的等几秒接着问，等的时候那几行写着等到几点；没说的越等越久；一天的额度用完也等着；点「查找」马上醒") func waits() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let tent = try await desk.save("500", "帐篷怎么搭")
        _ = try await desk.save("501", "今天的午饭")
        let waits = Waits()
        let finder = desk.agent.agent.categoryFinder
        await finder.tune(pause: { await waits.add($0) })
        desk.fake.judge = Self.camping

        let camping = try await desk.create("露营")
        desk.fake.busy = 2
        try await start(desk, [camping])
        await settled(desk)
        let done = try #require(try await row(desk, camping))
        #expect(done["state"].string == "done" && done["found"].array?.compactMap { $0["id"].int } == [tent])
        let said = await waits.seconds
        #expect(desk.fake.refused == 2 && said == [8, 61], "接口说 7 秒，多等一秒；等了又说 7 秒，就等久一点；不停下")

        // 没说等多久：30 秒、1 分、2 分……
        desk.fake.busyWait = nil
        desk.fake.busy = 3
        let travel = try await desk.create("旅行")
        try await start(desk, [travel])
        await settled(desk)
        #expect(try await row(desk, travel)?["state"].string == "done")
        let unsaid = await waits.seconds.dropFirst(2)
        #expect(Array(unsaid) == [30, 60, 120])

        // 一天的额度用完了（要等好几个小时）：不停下，那几行写着等到几点、为什么；用户点「查找」「继续」马上醒过来再问
        await finder.tune(pause: { seconds in
            await waits.add(seconds)
            try? await Task.sleep(for: .seconds(seconds))
        })
        desk.fake.busyWait = "36000s"
        desk.fake.busy = 1
        let gear = try await desk.create("装备")
        try await start(desk, [gear])
        try await waits.reach(6)
        let waiting = try #require(try await row(desk, gear))
        #expect(waiting["state"].string == "finding" && waiting["waiting"]["why"].string == "busy")
        let until = try #require(waiting["waiting"]["until"].string.flatMap { ISO8601DateFormatter().date(from: $0) })
        #expect(abs(until.timeIntervalSince(desk.clock.date) - 36001) < 5, "等到几点照接口说的")
        try await start(desk, [gear])
        await settled(desk)
        let woke = try #require(try await row(desk, gear))
        #expect(woke["state"].string == "done" && woke["waiting"] == .null, "防：点了还要白等十个小时")
        await finder.stop()
    }

    @Test("服务出错、网断了也等着接着问；密钥不对这种等也没用的停下，写包装过的一句、不带接口的原话") func plain() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        _ = try await desk.save("700", "帐篷怎么搭")
        let waits = Waits()
        await desk.agent.agent.categoryFinder.tune(pause: { seconds in
            await waits.add(seconds)
            try? await Task.sleep(for: .seconds(seconds))
        })
        desk.fake.most = 0
        let camping = try await desk.create("露营")
        try await start(desk, [camping])
        await settled(desk)
        let stopped = try #require(try await row(desk, camping))
        #expect(stopped["problem"].string == "所选模型不接受这次的请求，请到设置的「模型」里检查模型名")
        #expect(await waits.seconds.isEmpty)

        desk.fake.stop()
        desk.fake.most = 1000
        try await start(desk, [camping])
        try await waits.reach(1)
        let offline = try #require(try await row(desk, camping))
        #expect(offline["state"].string == "finding" && offline["waiting"]["why"].string == "offline" && offline["problem"] == .null)
        #expect(await waits.seconds == [30])
        await desk.agent.agent.categoryFinder.stop()
    }

    @Test("哪些算暂时不通、给用户的那句不带原话") func failures() {
        #expect(AIClient.brief(status: 401) == "所选模型的密钥不对，请到设置的「模型」里检查")
        #expect(AIClient.brief(status: 503) == "所选模型的服务暂时出错")
        #expect(AIClient.offline.contains(.notConnectedToInternet) && !AIClient.offline.contains(.cannotFindHost), "找不到地址多半是写错了，不算暂时的")
        let said = AIClient.Failure(message: "请求过于频繁或额度已用完（429）。接口返回：Rate limit", brief: "所选模型的额度用完了", temporary: .busy, wait: 7)
        #expect(said.plain == "所选模型的额度用完了" && CategoryFinder.wait(said, after: 0) == 8)
        #expect(CategoryFinder.wait(.init(message: "x", temporary: .busy, wait: 10 * 24 * 3600), after: 0) == CategoryFinder.longestWait)
        #expect((0..<7).map { CategoryFinder.wait(.init(message: "x", temporary: .server), after: $0) } == [30, 60, 120, 300, 600, 600, 600])
    }

    @Test("一批没问通退回一条一问，这一趟往后都一条一问；一条也不通才停下") func single() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        for at in 0..<3 { _ = try await desk.save("\(600 + at)", "帐篷第 \(at) 顶") }
        desk.fake.judge = Self.camping
        desk.fake.most = 1
        let camping = try await desk.create("露营")
        try await start(desk, [camping])
        await settled(desk)
        #expect(try await row(desk, camping)?["state"].string == "done")
        // 三道一起问的那回回了 400，不记进 asked
        #expect(desk.fake.asked.map(\.questions.count) == [1, 1, 1])

        desk.fake.most = 0
        let travel = try await desk.create("旅行")
        try await start(desk, [travel])
        await settled(desk)
        let stopped = try #require(try await row(desk, travel))
        #expect(stopped["state"].string == "stopped" && stopped["asked"].int == 0 && stopped["problem"].string?.isEmpty == false)
    }

    // MARK: - 一批怎么拼（不经后台）

    private static func work(_ item: Int64, _ material: String?, _ categories: [Int64]) -> Work {
        Work(item: item, categories: categories, material: material,
             questions: categories.map { Question(category: $0, parent: nil, text: "这条收藏的内容适合放进「\($0)」这个分类吗？") })
    }

    private static let places: [Int64: FindBatch.Place] = [1: .init(place: "「露营」", note: "搭帐篷、营地"), 2: .init(place: "「提示词」下面的「写作」")]

    @Test("拼一批：没字的不编号，分类说明在开头写一回，答案照编号分回去；只有一条照原来一条一问的样子") func pack() {
        let batch = FindBatch([Self.work(7, "帐篷", [1, 2]), Self.work(8, nil, [2]), Self.work(9, "写作课", [2])], places: Self.places)
        #expect(batch.material == """
            下面是 2 条收藏，每条以「【第几条】」开头。要判断的分类：
            分类 1：「露营」。分类说明：搭帐篷、营地
            分类 2：「提示词」下面的「写作」。

            【第 1 条】
            帐篷

            【第 2 条】
            写作课
            """)
        #expect(batch.questions == ["第 1 条收藏的内容适合放进分类 1「露营」吗？", "第 1 条收藏的内容适合放进分类 2「提示词」下面的「写作」吗？",
                                    "第 2 条收藏的内容适合放进分类 2「提示词」下面的「写作」吗？"])
        #expect(batch.answers([0.9, nil, 0.3]) == [[0.9, nil], [], [0.3]])
        #expect(batch.answers([0.9]) == nil, "数目对不上")

        let one = FindBatch([Self.work(8, nil, [2]), Self.work(9, "写作课", [2])], places: Self.places)
        #expect(one.material == "写作课" && one.questions == ["这条收藏的内容适合放进「2」这个分类吗？"])
        #expect(one.answers([0.8]) == [[], [0.8]])
    }

    @Test("一批装几条：最多 20 条；题数不超过模型一次能问的；字数不超过 2.4 万；第一条再长也装") func fits() {
        let short = Self.work(1, "短", [1, 2])
        #expect(FindBatch.fits([], next: Self.work(1, String(repeating: "长", count: 30_000), [1]), questions: 1))
        #expect(FindBatch.fits(Array(repeating: short, count: 19), next: short, questions: 1000))
        #expect(!FindBatch.fits(Array(repeating: short, count: 20), next: short, questions: 1000))
        #expect(FindBatch.fits(Array(repeating: short, count: 7), next: short, questions: 16))
        #expect(!FindBatch.fits(Array(repeating: short, count: 8), next: short, questions: 16))
        let big = Self.work(1, String(repeating: "字", count: 4000), [1])
        #expect(FindBatch.fits(Array(repeating: big, count: 5), next: big, questions: 1000))
        #expect(!FindBatch.fits(Array(repeating: big, count: 6), next: big, questions: 1000))
        #expect(FindBatch.fits(Array(repeating: big, count: 6), next: Self.work(2, nil, [1]), questions: 1000), "没字的不占字数、不占题数")
    }

    @Test("读出接口要等几秒：Retry-After 秒数和时间、retry-after-ms、谷歌的 retryDelay、那句话里的 retry in；读不出是 nil") func retryAfter() throws {
        let url = try #require(URL(string: "https://example.com"))
        let headers = { (fields: [String: String]) in HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: fields) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(RetryAfter.seconds(headers(["Retry-After": "12"]), nil, body: Data()) == 12)
        #expect(RetryAfter.seconds(headers(["retry-after-ms": "1500"]), nil, body: Data()) == 1.5)
        let later = DateFormatter()
        later.locale = Locale(identifier: "en_US_POSIX")
        later.timeZone = TimeZone(identifier: "GMT")
        later.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        #expect(RetryAfter.seconds(headers(["Retry-After": later.string(from: now.addingTimeInterval(30))]), nil, body: Data(), now: now) == 30)
        let google = try JSONValue.parse(Data(#"{"error":{"details":[{"retryDelay":"11.400s"}]}}"#.utf8))
        #expect(RetryAfter.seconds(nil, google, body: Data()) == 11.4)
        #expect(RetryAfter.seconds(nil, nil, body: Data("… on Free Tier). Please retry in 11.4s.".utf8)) == 11.4)
        #expect(RetryAfter.inWords("Rate limit reached. Please try again in 20ms.") == 0.02)
        #expect(RetryAfter.inWords("Retry after 3 seconds") == 3)
        #expect(RetryAfter.seconds(headers([:]), nil, body: Data("Too Many Requests".utf8)) == nil)
    }
}
