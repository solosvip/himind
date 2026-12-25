import Foundation
import Shared
import Testing
@testable import Agent

// 公众号自动保存的开关（公众号这条线第 05 张）：在 himind 设置「浏览器插件」页里开关，存在资料库里；
// 插件经本地接口 /v1/autosave 来要（只读），记在自己那里，打开公众号文章时照它决定存不存。
// 收件箱里的推文（第 17 张）同一个开关页、同一个接口：插件打开推文时带上编号来问，还回它在不在收件箱里等着。
// 小红书自动保存（小红书这条线第 04 张）和公众号一样，名单里多一项 xhs；抖音自动保存（抖音这条线第 04 张）也一样，多一项 douyin。
@Suite struct PluginSettingsTests {
    static let path = PluginProtocol.Path.autoSave

    func put(_ agent: TestAgent, _ fields: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("PUT", SettingsAPI.settings, body: try JSONValue.object(fields).encoded(), origin: nil)
    }

    func autoSave(_ agent: TestAgent) async throws -> JSONValue {
        let reply = try await agent.post(Self.path, .object([:]))
        #expect(reply.status == 200)
        #expect(reply.body["status"].string == "ok")
        return reply.body["auto_save"]["wechat"]
    }

    @Test("默认关：设置里写着关，插件要到的也是关（防：用户没打开过，一装上插件就把看过的文章全存进来）") func offByDefault() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.get(SettingsAPI.settings).body["wechat_auto_save"] == .bool(false))
        #expect(try await autoSave(agent) == .bool(false))
    }

    @Test("在设置里打开：插件马上要到开；改别的不动它；关掉再开 himind 还开着；再关上插件要到关") func followsSettings() async throws {
        let agent = try await TestAgent.start()
        #expect(try await put(agent, ["wechat_auto_save": .bool(true)]).body["wechat_auto_save"] == .bool(true))
        #expect(try await autoSave(agent) == .bool(true))
        // 防：改纸、改公众号列表的排法把开关冲回关
        #expect(try await put(agent, ["paper": .string("mi"), "wechat_look": .string("cards")]).body["wechat_auto_save"] == .bool(true))
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await autoSave(again) == .bool(true), "防：重开 himind 以后开关回到关，用户以为开着、文章没存")
        #expect(try await put(again, ["wechat_auto_save": .bool(false)]).body["wechat_auto_save"] == .bool(false))
        #expect(try await autoSave(again) == .bool(false))
    }

    @Test("插件那边改不了：往 /v1/autosave 写开也还是关；只收 POST；本机别的程序读不了") func readOnly() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let tried = try await agent.post(Self.path, .object(["auto_save": .object(["wechat": .bool(true)])]))
        #expect(tried.body["auto_save"]["wechat"] == .bool(false), "防：网页里的脚本经插件把自动保存打开")
        #expect(try await agent.get(SettingsAPI.settings).body["wechat_auto_save"] == .bool(false))
        #expect(try await agent.send("GET", Self.path).status == 405)
        let local = try await agent.post(Self.path, .object(["version": .int(2)]), origin: nil)
        #expect(local.status == 403, "防：本机别的程序也能读开关（规格：读开关的接口只收插件发来的）")
    }

    @Test("网页发来的要设置一律拒收（只认插件和本机程序）") func rejectsWebPages() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post(Self.path, .object([:]), origin: "https://mp.weixin.qq.com")
        #expect(reply.status == 403)
        #expect(reply.body["auto_save"] == .null)
    }

    @Test("设置里开关写得不对拒收，什么都不改") func rejectsBadValue() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.send("PUT", SettingsAPI.settings, body: Data(#"{"wechat_auto_save": "yes"}"#.utf8), origin: nil)
        #expect(reply.status == 400)
        #expect(reply.body["error"].string == "wechat_auto_save 要写 true 或 false")
        #expect(try await autoSave(agent) == .bool(false))
    }

    @Test("收件箱里的推文（第 17 张）：默认关；开着、这一条在收件箱里等着，插件才存；存下了就不再等着；改公众号的开关不动它") func inboxTweets() async throws {
        let remote = try FakeXServer.start()
        defer { remote.stop() }
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints)
        defer { agent.stop() }
        func ask(_ member: String) async throws -> JSONValue {
            try await agent.post(Self.path, .object(["version": .int(2), "source": .string("x"), "member": .string(member)])).body
        }
        #expect(try await agent.get(SettingsAPI.settings).body["inbox_tweet_auto_save"] == .bool(false))
        #expect(try await ask("100")["auto_save"]["x"] == .bool(false), "防：一装上插件，在 X 上看的推文也存")
        #expect(try await put(agent, ["inbox_tweet_auto_save": .bool(true)]).body["inbox_tweet_auto_save"] == .bool(true))
        let switches: JSONValue = .object([
            "wechat": .bool(false), "x": .bool(true), "xhs": .bool(false), "douyin": .bool(false), "reddit": .bool(false), "youtube": .bool(false),
            "bili": .bool(false), "ins": .bool(false),
        ])
        #expect(try await ask("100")["auto_save"] == switches, "防：几个开关串了")
        #expect(try await ask("100")["waiting"] == .bool(false), "不在收件箱里的：插件不存")

        #expect(try await agent.agent.links.collect("https://x.com/tester/status/100", via: .inbox) == .waiting)
        #expect(try await ask("100")["waiting"] == .bool(true))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100")]))
        #expect(try await ask("100")["waiting"] == .bool(false), "防：存下了还说等着，插件每回打开都再存一遍")
        #expect(try await put(agent, ["wechat_auto_save": .bool(true)]).body["inbox_tweet_auto_save"] == .bool(true))
        // 问公众号的不带 waiting；编号不是数字的不问名单
        #expect(try await agent.post(Self.path, .object([:])).body["waiting"] == .null)
        #expect(try await ask("abc")["waiting"] == .null)
        let bad = try await agent.send("PUT", SettingsAPI.settings, body: Data(#"{"inbox_tweet_auto_save": 1}"#.utf8), origin: nil)
        #expect(bad.status == 400 && bad.body["error"].string == "inbox_tweet_auto_save 要写 true 或 false")
    }

    @Test("小红书自动保存（小红书这条线第 04 张）：默认关；开了插件要到的是开，和公众号的各管各的；重开后台还在；写错的不收")
    func xhs() async throws {
        let agent = try await TestAgent.start()
        let xhs = { try await agent.post(Self.path, .object([:])).body["auto_save"]["xhs"] }
        #expect(try await agent.get(SettingsAPI.settings).body["xhs_auto_save"] == .bool(false))
        #expect(try await xhs() == .bool(false), "防：一装上插件就把看过的笔记全存进来")
        #expect(try await put(agent, ["xhs_auto_save": .bool(true)]).body["xhs_auto_save"] == .bool(true))
        #expect(try await xhs() == .bool(true))
        #expect(try await autoSave(agent) == .bool(false), "防：开小红书顺带开了公众号")
        #expect(try await put(agent, ["wechat_auto_save": .bool(true)]).body["xhs_auto_save"] == .bool(true), "改别的不动它")
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await again.post(Self.path, .object([:])).body["auto_save"]["xhs"] == .bool(true), "关掉再开还在")
        let bad = try await again.send("PUT", SettingsAPI.settings, body: Data(#"{"xhs_auto_save": "on"}"#.utf8), origin: nil)
        #expect(bad.status == 400 && bad.body["error"].string == "xhs_auto_save 要写 true 或 false")
        #expect(try await put(again, ["xhs_auto_save": .bool(false)]).body["xhs_auto_save"] == .bool(false))
    }

    @Test("抖音自动保存（抖音这条线第 04 张）：默认关；开了插件要到的是开，和小红书的各管各的；重开后台还在；写错的不收")
    func douyin() async throws {
        let agent = try await TestAgent.start()
        let douyin = { try await agent.post(Self.path, .object([:])).body["auto_save"]["douyin"] }
        #expect(try await agent.get(SettingsAPI.settings).body["douyin_auto_save"] == .bool(false))
        #expect(try await douyin() == .bool(false), "防：一装上插件，推荐页刷到的全存进来")
        #expect(try await put(agent, ["douyin_auto_save": .bool(true)]).body["douyin_auto_save"] == .bool(true))
        #expect(try await douyin() == .bool(true))
        #expect(try await agent.post(Self.path, .object([:])).body["auto_save"]["xhs"] == .bool(false), "防：开抖音顺带开了小红书")
        #expect(try await put(agent, ["xhs_auto_save": .bool(true)]).body["douyin_auto_save"] == .bool(true), "改别的不动它")
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await again.post(Self.path, .object([:])).body["auto_save"]["douyin"] == .bool(true), "关掉再开还在")
        let bad = try await again.send("PUT", SettingsAPI.settings, body: Data(#"{"douyin_auto_save": "on"}"#.utf8), origin: nil)
        #expect(bad.status == 400 && bad.body["error"].string == "douyin_auto_save 要写 true 或 false")
        #expect(try await put(again, ["douyin_auto_save": .bool(false)]).body["douyin_auto_save"] == .bool(false))
    }

    @Test("Reddit、YouTube、哔哩哔哩、Instagram 自动保存（各自那条线的第 05、06、10、06 张）：默认关；开了插件要到的是开，几样各管各的；重开后台还在；写错的不收",
          arguments: [("reddit", "youtube"), ("youtube", "reddit"), ("bili", "youtube"), ("ins", "xhs")])
    func others(source: String, other: String) async throws {
        let agent = try await TestAgent.start()
        let asked = { (name: String) in try await agent.post(Self.path, .object([:])).body["auto_save"][name] }
        let key = "\(source)_auto_save"
        #expect(try await agent.get(SettingsAPI.settings).body[key] == .bool(false))
        #expect(try await asked(source) == .bool(false), "防：一装上插件，打开的全存进来")
        #expect(try await put(agent, [key: .bool(true)]).body[key] == .bool(true))
        #expect(try await asked(source) == .bool(true))
        #expect(try await asked(other) == .bool(false), "防：开一样顺带开了另一样")
        #expect(try await asked("douyin") == .bool(false), "防：开它顺带开了抖音")
        #expect(try await put(agent, ["douyin_auto_save": .bool(true)]).body[key] == .bool(true), "改别的不动它")
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await again.post(Self.path, .object([:])).body["auto_save"][source] == .bool(true), "关掉再开还在")
        let bad = try await again.send("PUT", SettingsAPI.settings, body: Data(#"{"\#(key)": "on"}"#.utf8), origin: nil)
        #expect(bad.status == 400 && bad.body["error"].string == "\(key) 要写 true 或 false")
        #expect(try await put(again, [key: .bool(false)]).body[key] == .bool(false))
    }
}
