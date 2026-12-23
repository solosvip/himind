import Foundation
import Shared
import Testing
@testable import Agent

// 新建分类以后在「尚未归类」里找一遍（快速决策和技能第 15 张）：用 AutoFilingTests 那一套，从新建分类验到「尚未归类」顶上那一行拿到的（FindAPI）。
// 先存的几条是「以前的收藏」：那时一个分类都没有，自动放分类没问过它们。
@Suite struct FindTests {
    typealias Desk = AutoFilingTests.Desk

    private func finds(_ desk: Desk) async throws -> [JSONValue] {
        try await desk.agent.get(FindAPI.finds).body["finds"].array ?? []
    }

    @discardableResult private func start(_ desk: Desk, _ ids: [Int64], again: Bool? = nil) async throws -> TestAgent.Reply {
        let extra = again.map { #","again":\#($0)"# } ?? ""
        return try await desk.post(FindAPI.start, #"{"categories":\#(ids)\#(extra)}"#)
    }

    /// 等在找的都找完、停下
    private func settled(_ desk: Desk) async {
        await desk.agent.agent.categoryFinder.wake()
        await desk.agent.agent.categoryFinder.idle()
    }

    /// 等假模型收到第几条
    private func waitAsked(_ desk: Desk, _ count: Int) async throws {
        for _ in Patience() { guard desk.fake.asked.count < count else { break }; try await Task.sleep(for: .milliseconds(10)) }
        try #require(desk.fake.asked.count >= count, "\(Patience.ranOut)")
    }

    /// 那一行找到的是哪几条
    private func found(_ one: JSONValue?) -> [Int64] { one?["found"].array?.compactMap { $0["id"].int } ?? [] }

    /// 先存三条以前的：两条和露营有关（一条拿得准、一条拿不准），一条无关
    private func old(_ desk: Desk) async throws -> (tent: Int64, lamp: Int64, lunch: Int64) {
        (try await desk.save("100", "帐篷怎么搭"), try await desk.save("101", "露营灯推荐"), try await desk.save("102", "今天的午饭"))
    }

    private static let camping: @Sendable (String, String) -> Double? = { content, _ in
        content.contains("帐篷") ? 0.95 : content.contains("露营") ? 0.6 : 0.1
    }

    @Test("新建分类记一行等用户点：写着要看几条，一条都不发；没选模型不记、点了也不找；尚未归类一条都没有不出现") func offers() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        _ = try await old(desk)
        let camping = try await desk.create("露营")
        let rows = try await finds(desk)
        #expect(rows.count == 1)
        #expect(rows.first?["category"].int == camping && rows.first?["state"].string == "offered")
        #expect(rows.first?["asked"].int == 0 && rows.first?["total"].int == 3)
        // 防：没点就把以前的收藏发出去了
        #expect(desk.fake.asked.isEmpty)

        try await desk.choose(nil)
        _ = try await desk.create("旅行")
        #expect(try await finds(desk).map { $0["category"].int } == [camping])
        let refused = try await start(desk, [camping])
        #expect(refused.status == 409)
        #expect(desk.fake.asked.isEmpty)

        let empty = try await Desk.open()
        defer { empty.close() }
        _ = try await empty.create("露营")
        #expect(try await finds(empty).isEmpty)
    }

    @Test("点了查找：一条只问新分类这一道；够有把握的列出来、不放进去，拿不准的写可能是；放进去就不列，撤销又回来；点 × 不再出现")
    func finds() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let (tent, lamp, lunch) = try await old(desk)
        let tools = try await desk.create("AI 工具"), camping = try await desk.create("露营")
        desk.fake.judge = Self.camping
        #expect(try await start(desk, [camping]).status == 200)
        await settled(desk)
        let row = try #require(try await finds(desk).first { $0["category"].int == camping })
        #expect(row["state"].string == "done" && row["asked"].int == 3 && row["total"].int == 3)
        #expect(found(row) == [tent])
        // 防：问了别的分类；三条一条一问（第 18 张：一次问一批）
        #expect(desk.fake.asked.count == 1)
        #expect(desk.fake.asked.first?.questions == (1...3).map { "第 \($0) 条收藏的内容适合放进分类 1「露营」吗？" })
        #expect(desk.fake.asked.first?.content?.hasPrefix("下面是 3 条收藏，每条以「【第几条】」开头。要判断的分类：\n分类 1：「露营」。") == true)
        // 防：找到的直接放进去了
        #expect(try await desk.places(tent).all.isEmpty)
        let items = try await desk.agent.get("\(WindowAPI.lookup)?ids=\(lamp),\(lunch)").body["items"].array ?? []
        let maybe = Dictionary(uniqueKeysWithValues: items.map { ($0["id"].int ?? 0, $0["maybe_categories"].array?.compactMap(\.int) ?? []) })
        #expect(maybe == [lamp: [camping], lunch: []])

        let filed = try await desk.file(tent, camping, add: true)
        #expect(try await finds(desk).allSatisfy { $0["category"].int != camping })
        try await desk.post(TrashAPI.undo, #"{"undo":\#(try #require(filed.body["undo"].int))}"#)
        #expect(found(try await finds(desk).first { $0["category"].int == camping }) == [tent])
        let closed = try await desk.post(FindAPI.close, #"{"categories":[\#(camping)]}"#).body["finds"].array ?? []
        #expect(closed.map { $0["category"].int } == [tools])
        _ = tools
    }

    @Test("一条都没找到就不出现；在别的分类里的、废纸篓里的、说过不是的、没字的不问；改了说明再问一句，点了从头找") func skips() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let (tent, lamp, lunch) = try await old(desk)
        let blank = try await desk.save("103", "")
        let travel = try await desk.create("旅行")
        // 这里看一条一条的事（哪条问、哪条不问），一批一条；一次问一批在 FindBatchTests
        await desk.agent.agent.categoryFinder.tune(items: 1)
        desk.fake.judge = { _, _ in 0.1 }
        try await start(desk, [travel])
        await settled(desk)
        #expect(try await finds(desk).isEmpty)
        // 防：没字的也发出去了
        #expect(desk.fake.asked.count == 3)
        _ = blank

        let camping = try await desk.create("露营")
        _ = try await desk.file(lamp, travel, add: true)
        try await desk.post(TrashAPI.trash, #"{"ids":[\#(lunch)],"trashed":true}"#)
        try await desk.post(FilingAPI.refuse, #"{"id":\#(tent),"category":\#(camping)}"#)
        #expect(try await finds(desk).first?["total"].int == 1)
        desk.fake.judge = Self.camping
        try await start(desk, [camping])
        await settled(desk)
        #expect(desk.fake.asked.count == 3)
        #expect(try await finds(desk).isEmpty)

        // 改了说明：再问一句要不要找，点了照新说明从头问（还尚未归类、有字的只剩帐篷那一条）；没改的不问
        desk.fake.judge = { _, _ in 0.1 }
        try await desk.post(CategoryAPI.note, #"{"id":\#(travel),"note":"出门玩的攻略"}"#)
        #expect(try await finds(desk).map { $0["state"].string } == ["offered"])
        try await start(desk, [travel])
        await settled(desk)
        #expect(desk.fake.asked.count == 4 && desk.fake.asked.last?.questions.first?.contains("分类说明：出门玩的攻略") == true)
        try await desk.post(CategoryAPI.note, #"{"id":\#(travel),"note":"出门玩的攻略"}"#)
        #expect(try await finds(desk).isEmpty)
        try await start(desk, [travel], again: true)
        await settled(desk)
        #expect(desk.fake.asked.count == 5)
    }

    @Test("中途停下：问完手上这条就不问了，写着看过几条；接着找不重问；没问通停下写为什么，接着找从那一条问") func stops() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        _ = try await old(desk)
        let camping = try await desk.create("露营")
        desk.fake.judge = Self.camping
        await desk.agent.agent.categoryFinder.tune(items: 1)
        // 第一条卡着不答，停下以后再放开（防：以前靠每条等 0.3 秒赶在问完前停下，CI 里机器一忙停下晚到，三条都问完了，v0.4.486 的 CI 撞到过）
        desk.fake.holding = true
        try await start(desk, [camping])
        try await waitAsked(desk, 1)
        let stopped = try await desk.post(FindAPI.stop, #"{"categories":[\#(camping)]}"#)
        #expect(stopped.body["finds"].array?.first?["state"].string == "stopped")
        desk.fake.holding = false
        await settled(desk)
        let row = try #require(try await finds(desk).first)
        #expect(row["state"].string == "stopped" && row["problem"] == .null)
        let asked = try #require(row["asked"].int)
        #expect(asked == 1 && desk.fake.asked.count == 1, "手上那条答完照记，后面的不问了")

        desk.fake.most = 0
        try await start(desk, [camping])
        await settled(desk)
        let failed = try #require(try await finds(desk).first)
        #expect(failed["state"].string == "stopped" && failed["problem"].string?.isEmpty == false && failed["asked"].int == asked)

        desk.fake.most = 1000
        try await start(desk, [camping])
        await settled(desk)
        #expect(try await finds(desk).first?["state"].string == "done")
        // 防：接着找又从头问；没问通的那条没再问
        let contents = desk.fake.asked.filter { $0.questions.count == 1 }.compactMap(\.content)
        #expect(Set(contents) == ["帐篷怎么搭", "露营灯推荐", "今天的午饭"] && contents.count == 3)
    }

    @Test("分类删了：找也停下，那一行没了；新建完马上删了也没了；以前建的分类也能点了找；写错了回 400，插件不能调") func removed() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        _ = try await old(desk)
        let camping = try await desk.create("露营")
        desk.fake.judge = Self.camping
        await desk.agent.agent.categoryFinder.tune(items: 1)
        desk.fake.holding = true
        try await start(desk, [camping])
        try await waitAsked(desk, 1)
        try await desk.post(CategoryAPI.remove, #"{"id":\#(camping)}"#)
        desk.fake.holding = false
        await settled(desk)
        #expect(try await finds(desk).isEmpty)
        #expect(desk.fake.asked.count == 1, "删了以后后面的不问了")
        #expect(try desk.agent.rows("SELECT COUNT(*) FROM category_finds").first?[0].integer == 0)

        let gone = try await desk.create("马上删")
        try await desk.post(CategoryAPI.remove, #"{"id":\#(gone)}"#)
        #expect(try await finds(desk).isEmpty)

        desk.fake.judge = { _, _ in 0.1 }
        try await desk.choose(nil)
        let earlier = try await desk.create("以前建的")
        try await desk.choose(try #require(try await desk.agent.get(AIModelAPI.models).body["models"].array?.last?["id"].string))
        #expect(try await finds(desk).isEmpty)
        try await start(desk, [earlier])
        await settled(desk)
        #expect(try await finds(desk).isEmpty, "一条都没找到")
        #expect(try desk.agent.rows("SELECT state FROM category_finds WHERE category_id = \(earlier)").first?[0].text == "done")

        let body = #"{"categories":[\#(earlier)]}"#
        #expect(try await desk.agent.send("POST", FindAPI.start, body: Data(body.utf8), origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await desk.agent.send("GET", FindAPI.start, body: Data(), origin: nil).status == 405)
        for wrong in [#"{"categories":[]}"#, #"{"categories":[0]}"#, #"{"categories":[1],"again":"是"}"#, #"{"categories":[1],"more":1}"#, "{}"] {
            #expect(try await desk.post(FindAPI.start, wrong).status == 400, "\(wrong)")
        }
        #expect(try await desk.post(FindAPI.stop, #"{"categories":"1"}"#).status == 400)
    }

    @Test("三边消息样例：后台写出来的和样例一样，网页发的后台收得下") func samples() async throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
        let written = try #require(samples["finds"])
        let decoded = try WindowAPI.decoder.decode(FindAPI.Finds.self, from: JSONSerialization.data(withJSONObject: written))
        #expect(decoded.finds.map(\.state) == [.offered, .finding, .stopped, .done])
        #expect(decoded.finds[2].problem == "所选模型的密钥不对或没有权限，请到设置的「模型」里检查" && decoded.finds[3].found.first?.id == 7)
        #expect(decoded.finds[1].waiting == FindAPI.Waiting(until: Date(timeIntervalSince1970: 1_797_321_600), why: .busy))
        let again = try WindowAPI.decoder.decode(FindAPI.Finds.self, from: WindowAPI.encoder.encode(decoded))
        #expect(again == decoded, "防：后台写出来的字段名和读的对不上")
        let web = try #require(((samples["webToShell"] as? [String: Any])?["startFind"] as? [String: Any])?["body"] as? String)
        let start = try WindowAPI.decoder.decode(FindAPI.Start.self, from: Data(web.utf8))
        #expect(start == FindAPI.Start(categories: [3], again: true))
        #expect(WindowAPI.forwarded.isSuperset(of: FindAPI.paths))
    }
}
