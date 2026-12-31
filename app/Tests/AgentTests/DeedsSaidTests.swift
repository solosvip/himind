import Foundation
import Shared
import Testing
@testable import Agent

/// 照他的话挑出最像的几样，跟在材料后面递给模型（助手第 16 张）。话在 Samples/AssistantSaid.json，全是编的。
/// 防：himind 里明明有这一样，弱的模型想不起来，去搜收藏、说做不到；问内容的话被带去翻设置。
@Suite struct DeedsSaidTests {
    typealias Desk = AssistantDesk
    private struct Said: Decodable { let asks: [String: String], others: [String] }

    private static func said() throws -> Said {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/AssistantSaid.json")
        return try JSONDecoder().decode(Said.self, from: Data(contentsOf: file))
    }

    @Test("叫它做事的话，要的那一样都在递过去的几样里；问内容的一样都不递") func picks() throws {
        let said = try Self.said()
        for (one, want) in said.asks {
            let near = Deeds.near(one)
            #expect(near.count <= 4 && near.contains { $0.contains(Deeds.knows(want) ? "\"act\":\"\(want)\"" : want) }, "\(one)：\(near)")
        }
        for one in said.others { #expect(Deeds.hint(one) == nil, "\(one)：\(Deeds.near(one))") }
        #expect(Deeds.hint("") == nil && Deeds.hint("？！") == nil)
        #expect(Deeds.sayings.keys.allSatisfy { Deeds.named($0) != nil }, "\(Deeds.sayings.keys.filter { Deeds.named($0) == nil })")
    }

    @Test("递过去的写在材料外面；他只标注了几处、没写话的不递") func hands() async throws {
        let model = Desk.Listener("甲"), desk = try await AssistantEditTests.desk(model)
        defer { desk.agent.stop() }
        try await desk.say("我写过哪些报告")
        let sent = try #require(model.asked.last?.last?.content), at = try #require(sent.range(of: "最像的几样"))
        let end = try #require(sent.range(of: "</资料", options: .backwards))
        #expect(end.upperBound < at.lowerBound && sent[at.upperBound...].contains(#"{"act":"写过的报告"}"#))
        try await desk.say("晚上喝咖啡睡得着吗")
        #expect(model.asked.last?.last?.content.contains("最像的几样") == false)
    }

    @Test("替他点的格子里有 category 的，不当成改分类；只写了 go 的也是单子") func reads() throws {
        for order in [#"{"act":"分类排前后","category":"影像","before":"设计"}"#, #"{"act":"停用分类","category":"影像"}"#] {
            #expect(AssistantOrder(#"{"do":[\#(order)]}"#) == .order([.act(try JSONValue.parse(Data(order.utf8)))]))
        }
        #expect(AssistantOrder(#"{"go":"知识库"}"#) == .order([.go("知识库", .here)]))
        #expect(AssistantOrder.shown(#"{"go":"知识库"}"#).isEmpty)
    }

    @Test("说了在浏览器里、在访达里，单子上没写的照他说的；带去的是哪一页时不管") func opens() async throws {
        let model = Desk.Listener("甲"), desk = try await AssistantEditTests.desk(model)
        defer { desk.agent.stop() }
        for (said, place, how) in [("在浏览器里打开那条", "x/9701", AssistantAPI.Going.How.browser), ("在访达里给我看看那条", "x/9701", .finder), ("打开那条", "x/9701", .here),
                                   ("浏览器插件在哪儿设", "设置/收集", .here)] {
            model.plays(#"{"do":[{"go":"\#(place)"}]}"#, "打开了。")
            let line = try await desk.say(said)
            #expect(line.deeds?.first?.going?.how == how, "\(said)")
            let told = model.asked.last?.last?.content ?? ""
            #expect(told.contains(how == .here ? (place == "x/9701" ? "在 himind 里打开了" : "带他去了") : "做好了：在"), "\(told)")
        }
    }

    @Test("清空废纸篓没说哪个平台：有东西的都备上，写着各几条；都空着的说空的") func empties() async throws {
        let model = Desk.Listener("甲"), desk = try await AssistantEditTests.desk(model)
        defer { desk.agent.stop() }
        model.plays(#"{"do":[{"act":"清空废纸篓"}]}"#, "备好了。")
        let deed = try #require(try await desk.say("废纸篓清空吧").deeds?.first)
        #expect(deed.title == "清空废纸篓" && deed.detail == "1 条，彻底删除后找不回来" && deed.state == .waiting)
        #expect(try await desk.post(AssistantAPI.deed, ["id": .int(deed.id), "choice": .string("run")]).status == 200)
        await desk.agent.agent.assistant.idle()
        #expect(try desk.agent.rows("SELECT id FROM items WHERE trashed_at IS NOT NULL").isEmpty)
        model.plays(#"{"do":[{"act":"清空废纸篓"}]}"#, "是空的。")
        #expect(try await desk.say("废纸篓清空吧").deeds == nil)
        #expect(model.asked.last?.last?.content.contains("每个平台的废纸篓都是空的") == true)
    }

    @Test("挑错了一样：说有这一格的是哪一样") func beside() async throws {
        let model = Desk.Listener("甲"), desk = try await AssistantEditTests.desk(model)
        defer { desk.agent.stop() }
        model.plays(#"{"do":[{"act":"收藏原因","name":"以后要用"}]}"#, "好。")
        try await desk.say("加一个收藏原因，叫以后要用")
        let told = model.asked.last?.last?.content ?? ""
        #expect(told.contains("「收藏原因」没有 name 这一格") && told.contains(#"{"act":"新建收藏原因","name":"……"}"#), "\(told)")
    }

    @Test("看到的太长：先把长句子缩短，每一项都还在；做到哪一步写成中文；空的说空的") func shortens() throws {
        let deed = try #require(Deeds.named("拆解方向"))
        let rows = (1...8).map { JSONValue.object(["name": .string("方向\($0)"), "body": .string(String(repeating: "说", count: 900))]) }
        let text = DeedDigest.text(.object(["directions": .array(rows)]), deed, has: nil, .gmt)
        #expect(text.count <= DeedDigest.longest && (1...8).allSatisfy { text.contains("方向\($0)") }, "\(text.count)")
        #expect(text.contains("没有列全") && !text.contains("后面还有"))
        let state = DeedDigest.text(.object(["job": .object(["state": .string("waiting")])]), try #require(Deeds.named("整理到哪了")), has: nil, .gmt)
        #expect(state.contains("排着队") && !state.contains("waiting"))
    }

    @Test("他说「换回去」：写上编号就退回原样；退不回去的说清楚") func takesBack() async throws {
        let model = Desk.Listener("甲"), desk = try await AssistantEditTests.desk(model)
        defer { desk.agent.stop() }
        func quality() async throws -> Int64? { try await desk.agent.get(SettingsAPI.settings).body["image_quality"].int }
        let was = try #require(try await quality())
        model.plays(#"{"do":[{"act":"改图片质量","image_quality":75}]}"#, "改成 75 了。")
        let deed = try #require(try await desk.say("图片质量改成 75").deeds?.first)
        #expect(try await quality() == 75 && was != 75)
        #expect(model.asked.last?.last?.content.contains(#"{"undo":"d\#(deed.id)"}"#) == true)
        model.plays(#"{"do":[{"undo":"d\#(deed.id)"}]}"#, "换回去了。")
        let line = try await desk.say("算了换回去")
        #expect(line.answer == "换回去了。" && line.deeds == nil)
        let before = try #require(model.asked.dropLast().last), after = try #require(model.asked.last)
        #expect(before.contains { $0.content.contains("退回去写 d\(deed.id)") } && after.contains { $0.content.contains("已经撤销") }, "没有会话的，写在前面说过的里")
        #expect(try await quality() == was)
        model.plays(#"{"do":[{"undo":"d\#(deed.id)"}]}"#, "退不了。")
        try await desk.say("再退一次")
        #expect(model.asked.last?.last?.content.contains("退不回去了") == true)
        guard case .broken = AssistantOrder(#"{"do":[{"undo":"x41"}]}"#) else { return #expect(Bool(false), "编号写错了") }
    }

    @Test("排分类：排到谁前面、谁后面；本来就是的不动") func orders() async throws {
        let model = Desk.Listener("甲"), desk = try await AssistantEditTests.desk(model)
        defer { desk.agent.stop() }
        func names() async throws -> [String] {
            let reply = try await desk.agent.get(CategoryAPI.categories).body
            return (reply["categories"].array ?? []).filter { $0["parent"].int == nil && $0["source"] == .null }.compactMap { $0["name"].string }
        }
        #expect(try await names() == ["影像", "设计", "AI"])
        model.plays(#"{"do":[{"act":"分类排前后","category":"影像","before":"设计"}]}"#, "本来就是。")
        #expect(try await desk.say("影像排到设计前面").deeds == nil)
        #expect(model.asked.last?.last?.content.contains("现在就是这样") == true)
        model.plays(#"{"do":[{"act":"分类排前后","category":"AI","before":"设计"}]}"#, "好了。")
        #expect(try await desk.say("AI 排到设计前面").deeds?.first?.state == .done)
        #expect(try await names() == ["影像", "AI", "设计"])
        model.plays(#"{"do":[{"act":"分类排前后","category":"影像","after":"设计"}]}"#, "好了。")
        try await desk.say("影像排到设计后面")
        #expect(try await names() == ["AI", "设计", "影像"])
    }
}
