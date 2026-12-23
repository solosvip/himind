import Foundation
import Shared
import Testing
@testable import Agent

// 普通网页的小圆钮在哪些网站上关了、整个出不出现（网页这条线第 04 张）：关是插件经 /v1/dot 交来的，恢复和总开关在设置里。
@Suite struct WebDotTests {
    static let path = PluginProtocol.Path.webDot

    func ask(_ agent: TestAgent, hide: [String] = []) async throws -> TestAgent.Reply {
        try await agent.post(Self.path, .object(["version": .int(PluginProtocol.version), "hide": .array(hide.map(JSONValue.string))]))
    }

    func put(_ agent: TestAgent, _ fields: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("PUT", SettingsAPI.settings, body: try JSONValue.object(fields).encoded(), origin: nil)
    }

    @Test("默认出现、一个都没关；网页上关一个，设置里列得出来，后关的在前；再关一次不多出一条")
    func hides() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let first = try await ask(agent)
        #expect(first.status == 200)
        #expect(first.body["on"] == .bool(true) && first.body["hidden"] == .array([]))
        _ = try await ask(agent, hide: ["sspai.com"])
        _ = try await ask(agent, hide: ["juejin.cn", "sspai.com"])
        let hidden: JSONValue = .array([.string("juejin.cn"), .string("sspai.com")])
        #expect(try await ask(agent).body["hidden"] == hidden)
        #expect(try await agent.get(SettingsAPI.settings).body["web_dot_hidden"] == hidden)
    }

    @Test("设置里恢复一个，别的照旧关着；总开关关掉，插件问到的是关（防：设置里改了，网页上照旧）")
    func restores() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await ask(agent, hide: ["sspai.com", "juejin.cn"])
        #expect(try await put(agent, ["web_dot_restore": .string("sspai.com")]).status == 200)
        #expect(try await put(agent, ["web_dot": .bool(false)]).status == 200)
        let reply = try await ask(agent)
        #expect(reply.body["on"] == .bool(false) && reply.body["hidden"] == .array([.string("juejin.cn")]))
    }

    @Test("只收插件发来的；写得不像域名的不收，什么都不记")
    func refuses() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let body = try JSONValue.object(["hide": .array([.string("sspai.com")])]).encoded()
        #expect(try await agent.send("POST", Self.path, body: body, origin: nil).status == 403)
        for wrong in ["", "a b", "https://sspai.com/", "SSPAI.com"] {
            #expect(try await ask(agent, hide: ["juejin.cn", wrong]).status == 400, "\(wrong)")
        }
        #expect(try await ask(agent).body["hidden"] == .array([]))
        #expect(try await put(agent, ["web_dot": .string("on")]).status == 400)
    }
}
