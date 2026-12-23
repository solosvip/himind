import Foundation
import Shared
import Testing
@testable import Agent

// 为什么收（快速决策和技能第 14 张）：AI 有把握的记上、用户动过的不再改，原因表增删改排，撤销、合并、从备份找回都跟着，没同意以前一道原因题都不发。
@Suite struct ReasonTests {
    typealias Desk = AutoFilingTests.Desk

    private func table(_ desk: Desk) async throws -> [String: Int64] {
        let list = try await desk.agent.get(ReasonAPI.reasons).body["reasons"].array ?? []
        return Dictionary(uniqueKeysWithValues: list.compactMap { one in one["name"].string.flatMap { name in one["id"].int.map { (name, $0) } } })
    }

    private func names(_ desk: Desk) async throws -> [String] {
        try await desk.agent.get(ReasonAPI.reasons).body["reasons"].array?.compactMap { $0["name"].string } ?? []
    }

    /// 窗口拿到的：记着哪几个原因
    private func reasons(_ desk: Desk, _ item: Int64) async throws -> [Int64] {
        try await desk.agent.get("\(WindowAPI.lookup)?ids=\(item)").body["items"].array?.first?["reasons"].array?.compactMap(\.int) ?? []
    }

    @discardableResult private func mark(_ desk: Desk, _ item: Int64, _ reason: Int64, _ add: Bool) async throws -> TestAgent.Reply {
        try await desk.post(ReasonAPI.mark, #"{"id":\#(item),"reason":\#(reason),"add":\#(add)}"#)
    }

    private func undo(_ desk: Desk, _ reply: TestAgent.Reply) async throws {
        #expect(try await desk.post(TrashAPI.undo, #"{"undo":\#(try #require(reply.body["undo"].int))}"#).status == 200)
    }

    @Test("原因表先放七个；新存的一条，有把握的记上、最多三个、照原因表的顺序；没把握就空着，不写「可能是」；和分类一回问完") func fills() async throws {
        let desk = try await Desk.open(reasons: true)
        defer { desk.close() }
        #expect(try await names(desk) == ["写作参考", "照着做", "好工具", "长知识", "选题灵感", "好看", "有共鸣"])
        let table = try await table(desk), tools = try await desk.create("AI 工具")
        desk.fake.chance = { text in
            if text.contains("「AI 工具」") { return 0.95 }
            if text.contains("「好工具」") { return 0.99 }
            if text.contains("「写作参考」") { return 0.93 }
            return text.contains("「长知识」") ? 0.8 : 0.1
        }
        let item = try await desk.save("100", "一个能写代码的新软件")
        #expect(try await reasons(desk, item) == [try #require(table["写作参考"]), try #require(table["好工具"])])
        #expect(try await desk.places(item).all == [tools])
        #expect(try desk.agent.rows("SELECT COUNT(*) FROM filing_judgements")[0][0].integer == 1)

        // 防：有的模型觉得哪个都沾边，一排七个全写上
        desk.fake.chance = { text in text.contains("「有共鸣」") ? 0.99 : text.contains("原因会是") ? 0.95 : 0.1 }
        let all = try await desk.save("101", "什么都沾边的一条")
        #expect(try await reasons(desk, all) == [table["写作参考"], table["照着做"], table["有共鸣"]].compactMap(\.self))
        desk.fake.chance = { _ in 0.85 }
        let vague = try await desk.save("102", "随便一句话")
        #expect(try await reasons(desk, vague).isEmpty)
    }

    @Test("用户动过的那一条，AI 不再改；撤销到没动过的样子，重新抓取又能填；亲手放进分类的也问原因") func touched() async throws {
        let desk = try await Desk.open(reasons: true)
        defer { desk.close() }
        let camping = try await desk.create("露营"), table = try await table(desk)
        let tool = try #require(table["好工具"]), pretty = try #require(table["好看"]), write = try #require(table["写作参考"])
        desk.fake.chance = { $0.contains("「好工具」") ? 0.95 : 0.1 }
        let item = try await desk.save("100", "帐篷怎么搭")
        #expect(try await reasons(desk, item) == [tool])
        _ = try await desk.file(item, camping, add: true)

        let added = try await mark(desk, item, pretty, true)
        #expect(try await reasons(desk, item) == [tool, pretty])
        desk.fake.chance = { $0.contains("「写作参考」") ? 0.95 : 0.1 }
        try await desk.save("100", "帐篷怎么搭，补了一段", action: "refresh")
        // 防：用户加的被 AI 重新抓取以后换掉
        #expect(try await reasons(desk, item) == [tool, pretty])

        try await undo(desk, added)
        #expect(try await reasons(desk, item) == [tool])
        try await desk.save("100", "帐篷怎么搭，又补了一段", action: "refresh")
        #expect(try await reasons(desk, item) == [write])

        // 去掉也算动过；撤销照原样回来
        let gone = try await mark(desk, item, write, false)
        #expect(try await reasons(desk, item).isEmpty)
        try await desk.save("100", "帐篷怎么搭，第三回", action: "refresh")
        #expect(try await reasons(desk, item).isEmpty)
        try await undo(desk, gone)
        #expect(try await reasons(desk, item) == [write])
        // 本来就是那样：什么都不变，也没有撤销编号
        let same = try await mark(desk, item, write, true)
        #expect(same.body["changed"].array?.isEmpty == true && same.body["undo"].int == nil)
    }

    @Test("原因表：加的排最后、以后的收藏也拿它问；改名以前记上的跟着；删掉说得出几条用着它、撤销全回来；重名、空的、太长的不收") func edits() async throws {
        let desk = try await Desk.open(reasons: true)
        defer { desk.close() }
        let made = try await desk.post(ReasonAPI.reasons, #"{"name":"  送人用 "}"#), gift = try #require(made.body["id"].int)
        #expect(try await names(desk).last == "送人用")
        desk.fake.chance = { $0.contains("「送人用」") ? 0.95 : 0.1 }
        let item = try await desk.save("100", "一个好看的杯子")
        #expect(try await reasons(desk, item) == [gift])

        #expect(try await desk.post(ReasonAPI.rename, #"{"id":\#(gift),"name":"送礼"}"#).body["items"].int == 1)
        #expect(try await names(desk).last == "送礼")
        #expect(try await reasons(desk, item) == [gift])
        #expect(try await desk.post(ReasonAPI.rename, #"{"id":\#(gift),"name":"好看"}"#).status == 409)
        for (name, status) in [("", 400), ("   ", 400), (String(repeating: "长", count: 13), 400), ("好看", 409)] {
            #expect(try await desk.post(ReasonAPI.reasons, #"{"name":"\#(name)"}"#).status == status)
        }

        let ids = try await table(desk), order = [gift] + ids.values.filter { $0 != gift }.sorted()
        #expect(try await desk.post(ReasonAPI.order, #"{"ids":\#(order)}"#).status == 200)
        #expect(try await names(desk).first == "送礼")
        // 防：别处刚加、刚删了一个，照旧名单排把它弄丢
        #expect(try await desk.post(ReasonAPI.order, #"{"ids":\#(Array(order.dropLast()))}"#).status == 409)

        let removed = try await desk.post(ReasonAPI.remove, #"{"id":\#(gift)}"#)
        #expect(removed.body["changed"].array?.compactMap(\.int) == [item])
        #expect(try await reasons(desk, item).isEmpty)
        #expect(try await desk.post(ReasonAPI.remove, #"{"id":\#(gift)}"#).status == 404)
        try await undo(desk, removed)
        #expect(try await names(desk).first == "送礼")
        #expect(try await reasons(desk, item) == [gift])
        // 防：删掉以后编号给了新加的，以前问过它就不再问
        _ = try await desk.post(ReasonAPI.remove, #"{"id":\#(gift)}"#)
        #expect(try #require(try await desk.post(ReasonAPI.reasons, #"{"name":"摆着看"}"#).body["id"].int) > gift)
    }

    @Test("没同意把原因发给这一家以前：一道原因题都不发，分类照常；打开要同意；关掉就不问；插件不能调") func agreement() async throws {
        let desk = try await Desk.open(choose: false, reasons: true)
        defer { desk.close() }
        #expect(try await desk.agent.get(ReasonAPI.reasons).body["filling"] == .bool(false))
        #expect(try await desk.post(ReasonAPI.filling, #"{"on":true}"#).status == 409)

        // 以前同意过「仅用于归类」的：只记着 agreed
        let model = #"{"name":"网上的","url":"https://decide.example/v1","model":"jev-1","key":"k","format":"typesafe"}"#
        let id = try #require(try await desk.post(AIModelAPI.models, model).body["models"].array?.last?["id"].string)
        _ = try await desk.agent.agent.library.updateAIModels { stored in
            stored.agreed = ["decide.example"]
            stored.uses[AIModelAPI.Feature.quickDecide.rawValue] = id
        }
        let before = try await desk.agent.get(ReasonAPI.reasons).body
        #expect(before["filling"] == .bool(false) && before["to_agree"].string == id)
        #expect(try await desk.post(ReasonAPI.filling, #"{"on":true}"#).status == 409)
        let after = try await desk.post(ReasonAPI.filling, #"{"on":true,"agree":true}"#).body
        #expect(after["filling"] == .bool(true) && after["to_agree"].string == nil)
        #expect(try await desk.post(ReasonAPI.filling, #"{"on":false}"#).body["filling"] == .bool(false))
        // 同意过的，再打开不用再问
        #expect(try await desk.post(ReasonAPI.filling, #"{"on":true}"#).body["filling"] == .bool(true))

        // 关着：分类照问，原因一道都不发
        let near = try #require(try await desk.agent.get(AIModelAPI.models).body["models"].array?.first?["id"].string)
        try await desk.choose(near)
        _ = try await desk.post(ReasonAPI.filling, #"{"on":false}"#)
        let camping = try await desk.create("露营")
        desk.fake.chance = { _ in 0.95 }
        let item = try await desk.save("100", "帐篷怎么搭")
        #expect(try await desk.places(item).all == [camping])
        #expect(try await reasons(desk, item).isEmpty)
        #expect(!desk.fake.asked.contains { "\($0)".contains("原因会是") })
        #expect(try await desk.agent.get(ReasonAPI.reasons, origin: TestAgent.pluginOrigin).status == 403)
    }

    @Test("三边消息样例：原因表写出来和样例一样，网页发的七条后台都收得下，外框放行") func samples() async throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
        let table = try WindowAPI.decoder.decode(ReasonAPI.Reasons.self, from: JSONSerialization.data(withJSONObject: try #require(samples["reasonTable"])))
        #expect(table == ReasonAPI.Reasons(reasons: [.init(id: 1, name: "写作参考", items: 12), .init(id: 3, name: "好工具")], filling: false, toAgree: "m1"))
        #expect(try WindowAPI.decoder.decode(ReasonAPI.Reasons.self, from: WindowAPI.encoder.encode(table)) == table)

        let desk = try await Desk.open(reasons: true)
        defer { desk.close() }
        let web = try #require(samples["webToShell"] as? [String: [String: Any]])
        // 先排顺序（样例照刚装好的七个写），再加、改、删
        for name in ["requestReasons", "orderReasons", "createReason", "renameReason", "markReason", "fillReasons", "removeReason"] {
            let sent = try #require(web[name]), path = try #require(sent["path"] as? String), method = sent["method"] as? String ?? ""
            #expect(WindowAPI.forwarded.contains(path), "防：后台加了路，外框没放行")
            let body = (sent["body"] as? String).map { Data($0.utf8) } ?? Data()
            #expect(try await desk.agent.send(method, path, body: body, origin: nil).status == 200, "\(name)")
            #expect(try await desk.agent.send(method, path, body: body, origin: "https://x.com").status == 403, "\(name)")
        }
    }
}
