import Foundation
import Shared
import Testing
@testable import Agent

// 拿不准的写「可能是…」（快速决策和技能第 13 张）：用 AutoFilingTests 那一套，从存一条验到窗口拿到的那一份（WindowAPI.Item.maybeCategories）。
@Suite struct MaybeFilingTests {
    typealias Desk = AutoFilingTests.Desk

    private func maybe(_ desk: Desk, _ item: Int64) async throws -> [Int64] {
        let one = try await desk.agent.get("\(WindowAPI.lookup)?ids=\(item)").body["items"].array?.first
        return one?["maybe_categories"].array?.compactMap(\.int) ?? []
    }

    private func deny(_ desk: Desk, _ item: Int64, _ category: Int64) async throws -> TestAgent.Reply {
        try await desk.post(FilingAPI.refuse, #"{"id":\#(item),"category":\#(category)}"#)
    }

    @Test("拿不准的留在尚未归类，写可能是哪两个、把握大的在前；把握低的不提；子分类和上一层都拿不准只写子分类") func ranks() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let prompts = try await desk.create("提示词"), image = try await desk.create("图片", under: prompts)
        let tools = try await desk.create("AI 工具"), coding = try await desk.create("AI 编程"), camping = try await desk.create("露营")
        desk.fake.chance = { text in
            if text.contains("「图片」") { return 0.6 }
            if text.contains("「提示词」") { return 0.85 }
            if text.contains("「AI 工具」") { return 0.55 }
            if text.contains("「AI 编程」") { return 0.7 }
            return 0.3
        }
        let item = try await desk.save("100", "一个能写代码、也能出图的新软件")
        #expect(try await maybe(desk, item) == [coding, image])
        // 防：「可能是」被当成放进去了
        let places = try await desk.places(item)
        #expect(places.all.isEmpty && places.byAI.isEmpty)
        // 防：什么都拿不准的也硬写两个
        desk.fake.chance = { _ in 0.49 }
        #expect(try await maybe(desk, try await desk.save("101", "随便一句话")).isEmpty)
        _ = (tools, camping)
    }

    @Test("放进任何一个分类就不再写，撤销又回来；AI 有把握放了一个，别的拿不准的也不写") func filed() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let tools = try await desk.create("AI 工具"), camping = try await desk.create("露营")
        desk.fake.chance = { $0.contains("AI 工具") ? 0.7 : 0.1 }
        let item = try await desk.save("100", "一个新软件")
        #expect(try await maybe(desk, item) == [tools])
        let filed = try await desk.file(item, camping, add: true)
        #expect(try await maybe(desk, item).isEmpty)
        try await desk.post(TrashAPI.undo, #"{"undo":\#(try #require(filed.body["undo"].int))}"#)
        #expect(try await maybe(desk, item) == [tools])

        desk.fake.chance = { $0.contains("AI 工具") ? 0.95 : 0.7 }
        let sure = try await desk.save("101", "另一个新软件")
        #expect(try await desk.places(sure).all == [tools])
        #expect(try await maybe(desk, sure).isEmpty)
    }

    @Test("点「不是」：不再提，重新抓取、再问一次也不提、AI 也不放；撤销又回来；说过的、在里面的、没有的什么都不变") func deny() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let tools = try await desk.create("AI 工具")
        desk.fake.chance = { _ in 0.7 }
        let item = try await desk.save("100", "一个新软件")
        let denied = try await deny(desk, item, tools)
        #expect(denied.status == 200 && denied.body["changed"].array == [.int(item)])
        #expect(try await maybe(desk, item).isEmpty)
        #expect(try await deny(desk, item, tools).body["changed"].array == [])
        try await desk.post(TrashAPI.undo, #"{"undo":\#(try #require(denied.body["undo"].int))}"#)
        #expect(try await maybe(desk, item) == [tools])

        _ = try await deny(desk, item, tools)
        desk.fake.chance = { _ in 0.99 }
        try await desk.save("100", "一个新软件，内容改过了", action: "refresh")
        #expect(try await maybe(desk, item).isEmpty)
        #expect(try await desk.places(item).all.isEmpty)

        let other = try await desk.save("101", "别的软件")
        #expect(try await desk.places(other).all == [tools])
        for (id, category) in [(other, tools), (item, 999), (999, tools)] {
            let reply = try await deny(desk, id, category)
            #expect(reply.status == 200 && reply.body["changed"].array == [] && reply.body["undo"] == .null, "\(id) \(category)")
        }
    }

    @Test("分类删了跟着没了、撤销删除又回来；进了废纸篓不写；写错了回 400，插件不能调") func follows() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let tools = try await desk.create("AI 工具"), camping = try await desk.create("露营")
        desk.fake.chance = { _ in 0.7 }
        let item = try await desk.save("100", "一个新软件")
        // 一样的把握照侧栏的顺序
        #expect(try await maybe(desk, item) == [tools, camping])
        let removed = try await desk.post(CategoryAPI.remove, #"{"id":\#(tools)}"#)
        #expect(try await maybe(desk, item) == [camping])
        try await desk.post(TrashAPI.undo, #"{"undo":\#(try #require(removed.body["undo"].int))}"#)
        #expect(try await maybe(desk, item) == [tools, camping])

        let body = #"{"id":\#(item),"category":\#(tools)}"#
        #expect(try await desk.agent.send("POST", FilingAPI.refuse, body: Data(body.utf8), origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await desk.post(FilingAPI.refuse, #"{"id":\#(item)}"#).status == 400)
        #expect(try await desk.post(FilingAPI.refuse, #"{"id":\#(item),"category":0}"#).status == 400)
        // 防：一条判断记坏了，整页列表都打不开
        let other = try await desk.save("101", "另一个软件")
        try desk.agent.sql("UPDATE filing_judgements SET chances = '坏了' WHERE item_id = \(other)")
        #expect(try await maybe(desk, other).isEmpty)
        #expect(try await maybe(desk, item) == [tools, camping])

        try await desk.post(TrashAPI.trash, #"{"ids":[\#(item)],"trashed":true}"#)
        #expect(try await maybe(desk, item).isEmpty)
    }
}
