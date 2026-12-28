import Foundation
import Shared
import Testing
@testable import Agent

/// 圈好以后（提示词第 01 张）：再整理一遍不丢用户标过星、改过的，两条收藏并成一条、「不给其他 AI 看」都跟着走；试跑什么都不存。内容全是编的。
@Suite struct PromptKeepTests {
    typealias T = FakeTweets
    typealias G = PromptGatherTests
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    static let lamp = "一盏台灯照着雪坡，胶片颗粒"

    @Test("再整理一遍：原来的几条编号、文件夹都在；多圈少圈几个字的还是那一条；标过星、改过的没再圈出来也留着，别的拿掉，文件夹一起删") func again() async throws {
        let model = Model(Pick(G.boat, title: "漂着的纸船"), Pick(G.window, title: "窗台上的纸船"), Pick(Self.lamp, title: "雪坡上的台灯"))
        let agent = try await G.start(model)
        defer { agent.stop() }
        let item = try await G.save(agent, [T.tweet("100", text: "\(G.boat)，蓝调\n\(G.window)\n\(Self.lamp)\n一把纸伞落在水洼里")])
        #expect(try await G.gather(agent, item).made == 3)
        let before = try await G.list(agent)
        try #require(before.count == 3)
        try agent.sql("UPDATE prompts SET title = '我起的名字', edited = '[\"title\"]' WHERE id = \(before[0].id)")
        try agent.sql("UPDATE prompts SET starred_at = '2026-12-01T00:00:00Z' WHERE id = \(before[1].id)")

        model.now(Pick("一把纸伞落在水洼里", title: "水洼里的纸伞"), Pick("\(G.boat)，蓝调", title: "新起的名字"))
        #expect(try await G.gather(agent, item).made == 2)
        let after = try await G.list(agent)
        #expect(Set(after.map(\.text)) == ["一把纸伞落在水洼里", "\(G.boat)，蓝调", G.window], "\(after.map(\.text))")
        let boat = try #require(after.first { $0.id == before[0].id })
        #expect(boat.text == "\(G.boat)，蓝调" && boat.title == "我起的名字" && boat.folder == before[0].folder)
        #expect(try G.page(agent, boat).contains("# 我起的名字") && G.page(agent, boat).contains("蓝调"))
        #expect(after.contains { $0.id == before[1].id && $0.starred })
        #expect(G.files(agent, before[2]).isEmpty && !G.files(agent, before[1]).isEmpty)
    }

    @Test("两条收藏并成一条：提示词连着留下的那条，字一样的只留一条、标过星的优先；并的时候有一边正在整理，合起来重来一遍") func merges() async throws {
        let model = Model(Pick(G.boat), Pick(G.window))
        let agent = try await G.start(model)
        defer { agent.stop() }
        let one = T.tweet("100", text: G.boat), two = T.tweet("101", text: "\(G.window)\n\(G.boat)", conversation: "100", replyTo: "100")
        let kept = try await G.save(agent, [one]), other = try await G.save(agent, [two])
        #expect(try await G.gather(agent, kept).made == 1)
        #expect(try await G.gather(agent, other).made == 2)
        let doubled = try await G.list(agent).filter { $0.text == G.boat }
        let starred = try #require(doubled.first { $0.item == other })
        try agent.sql("UPDATE prompts SET starred_at = '2026-12-01T00:00:00Z' WHERE id = \(starred.id)")
        try await G.save(agent, [one, two], "refresh")
        let merged = try await G.list(agent)
        #expect(merged.count == 2 && merged.allSatisfy { $0.item == kept }, "\(merged)")
        #expect(merged.first { $0.text == G.boat }?.id == starred.id, "防：标过星的那条被没标的顶掉")
        for one in doubled where one.id != starred.id { #expect(G.files(agent, one).isEmpty) }

        // 正在问的那条被并掉了：问完不存在它名下，合起来的那条重新整理
        let late = T.tweet("200", text: Self.lamp), later = T.tweet("201", text: "一把纸伞落在水洼里", conversation: "200", replyTo: "200")
        let first = try await G.save(agent, [late]), second = try await G.save(agent, [later])
        let picks = [Pick(Self.lamp), Pick("一把纸伞落在水洼里")]
        model.holding = true
        model.now { _, _ in .waits(picks) }
        #expect(try await G.ask(agent, second).status == 200)
        for _ in Patience() { guard try await G.gathering(agent, second).phase != .finding else { break }; try await Task.sleep(for: .milliseconds(10)) }
        try await G.save(agent, [late, later], "refresh")
        model.holding = false
        #expect(try await G.settled(agent, first).made == 2)
        #expect(try await G.list(agent).filter { $0.item == first }.map(\.text) == [Self.lamp, "一把纸伞落在水洼里"])
    }

    @Test("标了「不给其他 AI 看」的收藏，提示词跟着标；收藏删了照样标着，同一条再收进来也照原来的") func withheld() async throws {
        let agent = try await G.start(Model(Pick(G.boat), Pick(G.window)))
        defer { agent.stop() }
        func marks() throws -> [Int64?] { try agent.rows("SELECT withheld FROM prompts ORDER BY id").map { $0[0].integer } }
        let open = T.tweet("100", text: G.boat), shut = T.tweet("200", text: G.window)
        let first = try await G.save(agent, [open]), second = try await G.save(agent, [shut])
        #expect(try await G.post(agent, MarkAPI.mark, #"{"ids": [\#(second)], "withheld": true}"#).status == 200)
        try await G.gather(agent, first)
        try await G.gather(agent, second)
        #expect(try marks() == [0, 1])
        #expect(try await G.post(agent, MarkAPI.mark, #"{"ids": [\#(first)], "withheld": true}"#).status == 200)
        #expect(try marks() == [1, 1])
        try await G.purge(agent, first)
        #expect(try marks() == [1, 1])
        let back = try await G.save(agent, [open])
        #expect(try agent.rows("SELECT withheld FROM items WHERE id = \(back)") == [[.integer(1)]], "防：删了再收进来，又给别的 AI 看了")
    }

    @Test("试跑：没放出来的时候也能用，借别的功能选的模型；圈了什么、说了什么都回，什么都不存；标了「不给其他 AI 看」的不收") func trial() async throws {
        let model = Model(Pick(G.boat, category: "没有的分类", title: "漂着的纸船", more: ["slots": Model.words("木桌")]))
        let agent = try await G.start(model, choose: false, prompts: false)
        defer { agent.stop() }
        let item = try await G.save(agent, [T.tweet("100", text: "拿去用\n\(G.boat)")])
        #expect(try await G.post(agent, PromptAPI.trial, #"{"id": \#(item)}"#).status == 428)
        let choice = JSONValue.object(["feature": .string("translate"), "model": .string("fake")])
        #expect(try await agent.post(AIModelAPI.use, choice, origin: nil).status == 200)
        let reply = try await G.post(agent, PromptAPI.trial, #"{"id": \#(item), "feature": "translate"}"#)
        #expect(reply.status == 200, "\(reply.body)")
        let found = reply.body["found"].array ?? []
        #expect(found.count == 1 && found[0]["prompt"]["text"].string == G.boat && found[0]["slots"].array?.first?.string == "木桌", "\(reply.body)")
        #expect(reply.body["turns"].array?.count == 2 && reply.body["turns"].array?.last?["complaint"].string?.contains("没有的分类") == true)
        #expect(try agent.rows("SELECT COUNT(*) FROM prompts") == [[.integer(0)]] && agent.rows("SELECT COUNT(*) FROM prompt_jobs") == [[.integer(0)]])
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "提示词").path))

        #expect(try await G.post(agent, MarkAPI.mark, #"{"ids": [\#(item)], "withheld": true}"#).status == 200)
        #expect(try await G.post(agent, PromptAPI.trial, #"{"id": \#(item), "feature": "translate"}"#).status == 409)
        #expect(try await G.post(agent, PromptAPI.trial, #"{"id": 99, "feature": "translate"}"#).status == 404)
        #expect(try await G.post(agent, PromptAPI.trial, #"{"feature": "translate"}"#).status == 400)
        #expect(model.asked.count == 2)
    }
}
