import Foundation
import Shared
import Testing
@testable import Agent

// 分类换图标（待定第 32 张，Shared 的 CategoryAPI.icon）：只记用户自己挑的，没挑过的空着（网页照名字自动配）。
// 从本地接口像外框那样来换上、改回自动配、改名、删了再撤，再看回话和核心库。
@Suite struct CategoryIconRoutesTests {
    private func post(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    private func create(_ agent: TestAgent, _ name: String) async throws -> Int64 {
        try #require(try await post(agent, CategoryAPI.categories, #"{"name":"\#(name)"}"#).body["id"].int)
    }

    private func icons(_ agent: TestAgent) async throws -> [JSONValue] {
        try await agent.get(CategoryAPI.categories).body["categories"].array?.map { $0["icon"] } ?? []
    }

    @Test("换上、改回自动配：回话照新的样子；改名、排顺序不动挑过的；关掉后台再开还在") func pick() async throws {
        let agent = try await TestAgent.start()
        let writing = try await create(agent, "写作方法")
        let tools = try await create(agent, "AI 工具")
        // 新建的没挑过：不写 icon（网页照名字自动配）
        #expect(try await icons(agent) == [.null, .null])
        let picked = try await post(agent, CategoryAPI.icon, #"{"id":\#(writing),"icon":"note"}"#)
        #expect(picked.status == 200)
        #expect(picked.body == .object(["id": .int(writing), "name": .string("写作方法"), "initials": .string("xzff"), "icon": .string("note")]))
        // 防：改名把挑过的冲掉（改名只该换名字；没挑过的网页自己照新名字配）
        let renamed = try await post(agent, CategoryAPI.rename, #"{"id":\#(writing),"name":"写作"}"#)
        #expect(renamed.body["icon"] == .string("note"))
        let ordered = try await post(agent, CategoryAPI.order, #"{"ids":[\#(tools),\#(writing)]}"#)
        #expect(ordered.body["categories"].array?.map { $0["icon"] } == [.null, .string("note")])

        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await icons(again) == [.null, .string("note")])
        let auto = try await post(again, CategoryAPI.icon, #"{"id":\#(writing),"icon":null}"#)
        #expect(auto.status == 200 && auto.body["icon"] == .null)
        #expect(try again.rows("SELECT icon FROM categories WHERE id = \(writing)") == [[.null]])
    }

    @Test("删掉挑过图标的分类再撤销：图标跟着回来") func undoRemove() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let writing = try await create(agent, "写作方法")
        _ = try await post(agent, CategoryAPI.icon, #"{"id":\#(writing),"icon":"note"}"#)
        let removed = try await post(agent, CategoryAPI.remove, #"{"id":\#(writing)}"#)
        #expect(try await icons(agent) == [])
        let undone = try await post(agent, TrashAPI.undo, #"{"undo": \#(removed.body["undo"].int ?? 0)}"#)
        #expect(undone.status == 200, "\(undone.body)")
        // 防：撤销放回了分类、却把用户挑的图标丢了，侧栏变回自动配的那个
        #expect(try await icons(agent) == [.string("note")])
    }

    @Test("写错了不改，原话说清哪里不对；没有这个分类回 404；只给窗口") func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let writing = try await create(agent, "写作方法")
        let message = "icon 要图标名（英文字母、数字，最多 40 个字），或 null 改回自动配"
        let long = String(repeating: "a", count: CategoryAPI.maxIcon + 1)
        for (body, status, error) in [
            (#"{"id":\#(writing)}"#, 400, message),
            (#"{"id":\#(writing),"icon":""}"#, 400, message),
            (#"{"id":\#(writing),"icon":"\#(long)"}"#, 400, message),
            (#"{"id":\#(writing),"icon":"../x"}"#, 400, message),
            (#"{"id":\#(writing),"icon":"笔"}"#, 400, message),
            (#"{"id":\#(writing),"icon":3}"#, 400, message),
            (#"{"id":\#(writing),"icon":"note","name":"x"}"#, 400, "不认识的一项：name"),
            (#"{"id":999,"icon":"note"}"#, 404, "此分类不存在，可能已被删除"),
        ] {
            let reply = try await post(agent, CategoryAPI.icon, body)
            #expect(reply.status == status, "\(body)")
            #expect(reply.body["error"].string == error, "\(body)")
        }
        #expect(try await icons(agent) == [.null])
        // 防：插件（或冒充插件的网页脚本）改掉分类的图标
        let body = Data(#"{"id":\#(writing),"icon":"note"}"#.utf8)
        #expect(try await agent.send("POST", CategoryAPI.icon, body: body).status == 403)
        #expect(try await agent.send("POST", CategoryAPI.icon, body: body, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.send("GET", CategoryAPI.icon, origin: nil).status == 405)
        #expect(try await icons(agent) == [.null])
    }
}
