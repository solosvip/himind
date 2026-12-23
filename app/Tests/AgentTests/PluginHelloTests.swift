import Foundation
import Shared
import Testing
@testable import Agent

// 插件报到（插件跟着himind走第 02 张）：插件装上、Chrome 启动、之后每两分钟说一声自己在、是哪一版。
// 后台记下来过、记下版本，回应用里那份插件的版本；设置「浏览器插件」页把两边的版本都拿到。
// 插件为了新版重新加载过、读到的还旧（第 03 张），报到时说 stuck，设置页照它请用户重新安装。
@Suite struct PluginHelloTests {
    static func hello(_ plugin: String?, stuck: JSONValue? = nil) -> JSONValue {
        var body: [String: JSONValue] = ["version": .int(PluginProtocol.version)]
        if let plugin { body["plugin"] = .string(plugin) }
        if let stuck { body["stuck"] = stuck }
        return .object(body)
    }

    @Test("报到：回好、带上应用里那份的版本；记下来过和插件的版本，设置页拿得到两边的版本") func hello() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock, bundledPlugin: "0.4.6")
        defer { agent.stop() }
        let before = try await agent.get(SettingsAPI.plugin)
        #expect(before.body["version"] == .null, "防：没报到过就写出一个版本")
        #expect(before.body["bundled"].string == "0.4.6", "防：插件还没来，设置页就不知道 himind 带的是哪一版")

        let reply = try await agent.post(PluginProtocol.Path.hello, Self.hello("0.4.5"))
        #expect(reply.status == 200)
        #expect(reply.body["status"].string == "ok")
        #expect(reply.body["plugin"].string == "0.4.6", "防：插件不知道 himind 带的新版本，没法自己更新（第 03 张）")
        let after = try await agent.get(SettingsAPI.plugin)
        #expect(after.body["seen_at"].string == "2026-11-10T01:00:00Z", "防：装上插件、没看推特之前设置页一直写没连上")
        #expect(after.body["version"].string == "0.4.5")
        #expect(after.body["saved_at"] == .null, "防：报到算成存下了一条")

        // 插件更新了再报到：版本跟着换（同一秒里不受「隔 30 秒才记来过」管）
        _ = try await agent.post(PluginProtocol.Path.hello, Self.hello("0.4.6"))
        #expect(try await agent.get(SettingsAPI.plugin).body["version"].string == "0.4.6", "防：插件更新以后设置页还写旧版本")
        let decoded = try WindowAPI.decoder.decode(SettingsAPI.Plugin.self, from: try await agent.get(SettingsAPI.plugin).data)
        #expect(decoded.version == "0.4.6" && decoded.bundled == "0.4.6")
    }

    @Test("没打包的后台（开发时直接跑）：报到照样回好，不带插件版本；设置页也不写 himind 带的版本") func unbundled() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post(PluginProtocol.Path.hello, Self.hello("0.4.5"))
        #expect(reply.status == 200)
        #expect(reply.body["plugin"] == .null, "防：没打包时回一个编出来的版本，插件照它乱更新")
        #expect(try await agent.get(SettingsAPI.plugin).body["bundled"] == .null)
    }

    @Test("只收插件发来的：网页、本机程序发的拒收，也不算来过；没说版本、版本写法不对的拒收") func refused() async throws {
        let agent = try await TestAgent.start(bundledPlugin: "0.4.6")
        defer { agent.stop() }
        #expect(try await agent.post(PluginProtocol.Path.hello, Self.hello("0.4.5"), origin: nil).status == 403)
        #expect(try await agent.post(PluginProtocol.Path.hello, Self.hello("0.4.5"), origin: "https://x.com").status == 403)
        #expect(try await agent.get(SettingsAPI.plugin).body["seen_at"] == .null, "防：网页冒充插件报到，设置页写已连接")

        #expect(try await agent.post(PluginProtocol.Path.hello, Self.hello(nil)).status == 400)
        for bad in ["", "v0.4.5", "0.4.5.1.2", "0..4", "0.4.5; rm -rf", String(repeating: "1", count: 40)] {
            #expect(try await agent.post(PluginProtocol.Path.hello, Self.hello(bad)).status == 400, "防：记下乱写的版本：\(bad)")
        }
        #expect(try await agent.get(SettingsAPI.plugin).body["version"] == .null)
    }

    @Test("插件更新不了（第 03 张）：报到说 stuck，设置页拿得到；下回不说了就跟着没了") func stuck() async throws {
        let agent = try await TestAgent.start(bundledPlugin: "0.4.7")
        defer { agent.stop() }
        #expect(try await agent.get(SettingsAPI.plugin).body["stuck"] == .null, "防：没报到过就叫用户重新安装")
        let reply = try await agent.post(PluginProtocol.Path.hello, Self.hello("0.4.6", stuck: .bool(true)))
        #expect(reply.status == 200 && reply.body["plugin"].string == "0.4.7")
        #expect(try await agent.get(SettingsAPI.plugin).body["stuck"] == .bool(true), "防：插件更新不了，设置页不叫用户重新安装")

        // 重新安装好了：报到不再说 stuck
        _ = try await agent.post(PluginProtocol.Path.hello, Self.hello("0.4.7"))
        let status = try await agent.get(SettingsAPI.plugin)
        #expect(status.body["stuck"] == .null, "防：已经装好了，设置页还叫用户重新安装")
        #expect(status.body["version"].string == "0.4.7")

        // 写法不对的 stuck 不当真；网页冒充的不记
        _ = try await agent.post(PluginProtocol.Path.hello, Self.hello("0.4.6", stuck: .string("true")))
        #expect(try await agent.get(SettingsAPI.plugin).body["stuck"] == .null)
        _ = try await agent.post(PluginProtocol.Path.hello, Self.hello("0.4.6", stuck: .bool(true)), origin: "https://x.com")
        #expect(try await agent.get(SettingsAPI.plugin).body["stuck"] == .null, "防：网页冒充插件，叫用户重新安装")
    }

    @Test("Chrome 认的版本写法：1 到 4 段数字") func versions() {
        for good in ["1", "0.4", "0.4.5", "1.2.3.4"] { #expect(PluginProtocol.pluginVersion(good) == good) }
        for bad in [nil, "", "a", "1.", ".1", "1.2.3.4.5", "1.-2"] { #expect(PluginProtocol.pluginVersion(bad) == nil) }
    }
}
