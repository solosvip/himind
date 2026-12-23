import Foundation
import Shared
import Testing
@testable import Agent

// 分类说明（快速决策和技能第 05 张，Shared 的 CategoryAPI.note）：收什么、不收什么，用户写、AI 照着分。
// 从本地接口像外框那样来写上、改、删掉，再看回话和核心库；判断时带没带上在 AutoFilingTests。
@Suite struct CategoryNoteRoutesTests {
    private func post(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    private func create(_ agent: TestAgent, _ name: String) async throws -> Int64 {
        try #require(try await post(agent, CategoryAPI.categories, #"{"name":"\#(name)"}"#).body["id"].int)
    }

    private func notes(_ agent: TestAgent) async throws -> [JSONValue] {
        try await agent.get(CategoryAPI.categories).body["categories"].array?.map { $0["note"] } ?? []
    }

    @Test("写上、改名换图标不动它、关掉后台再开还在、写空的是删掉") func write() async throws {
        let agent = try await TestAgent.start()
        let tools = try await create(agent, "AI 工具")
        #expect(try await notes(agent) == [.null])
        let written = try await post(agent, CategoryAPI.note, #"{"id":\#(tools),"note":"  收好用的软件\n不收写代码的 \n"}"#)
        #expect(written.status == 200)
        #expect(written.body["note"] == .string("收好用的软件\n不收写代码的"), "头尾的空白去掉，中间的换行留着")
        _ = try await post(agent, CategoryAPI.rename, #"{"id":\#(tools),"name":"工具"}"#)
        // 防：改名、换图标把写好的说明冲掉
        #expect(try await post(agent, CategoryAPI.icon, #"{"id":\#(tools),"icon":"note"}"#).body["note"] == .string("收好用的软件\n不收写代码的"))

        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await notes(again) == [.string("收好用的软件\n不收写代码的")])
        #expect(try await post(again, CategoryAPI.note, #"{"id":\#(tools),"note":"  "}"#).body["note"] == .null)
        #expect(try again.rows("SELECT note FROM categories WHERE id = \(tools)") == [[.null]])
    }

    @Test("连同子分类一起删掉再撤销：两个的说明都跟着回来") func undoRemove() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let prompts = try await create(agent, "提示词")
        let image = try #require(try await post(agent, CategoryAPI.categories, #"{"name":"图片","parent":\#(prompts)}"#).body["id"].int)
        _ = try await post(agent, CategoryAPI.note, #"{"id":\#(prompts),"note":"写给 AI 的话"}"#)
        _ = try await post(agent, CategoryAPI.note, #"{"id":\#(image),"note":"画图用的"}"#)
        let removed = try await post(agent, CategoryAPI.remove, #"{"id":\#(prompts),"children":true}"#)
        #expect(try await notes(agent) == [])
        _ = try await post(agent, TrashAPI.undo, #"{"undo": \#(removed.body["undo"].int ?? 0)}"#)
        #expect(try await notes(agent) == [.string("写给 AI 的话"), .string("画图用的")])
    }

    @Test("写错了不改，原话说清哪里不对；没有这个分类回 404；只给窗口") func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let tools = try await create(agent, "AI 工具")
        let long = String(repeating: "字", count: CategoryAPI.maxNote + 1)
        for (body, status, error) in [
            (#"{"id":\#(tools)}"#, 400, "note 要说明的文字，或 null 删掉说明"),
            (#"{"id":\#(tools),"note":3}"#, 400, "note 要说明的文字，或 null 删掉说明"),
            (#"{"id":\#(tools),"note":"\#(long)"}"#, 400, "分类说明最多 300 个字"),
            (#"{"id":999,"note":"x"}"#, 404, "此分类不存在，可能已被删除"),
        ] {
            let reply = try await post(agent, CategoryAPI.note, body)
            #expect(reply.status == status && reply.body["error"].string == error, "\(body)")
        }
        // 防：插件（或冒充插件的网页脚本）改掉说明，让 AI 照它的话分
        let body = Data(#"{"id":\#(tools),"note":"什么都收"}"#.utf8)
        #expect(try await agent.send("POST", CategoryAPI.note, body: body, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await notes(agent) == [.null])
    }
}
