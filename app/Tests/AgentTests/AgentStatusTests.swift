import Foundation
import Testing
@testable import Agent

@Suite struct AgentStatusTests {
    @Test("后台状态：今天只数今天新存的，重新抓取不加一，跨天重算")
    func dailyCount() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let path = "/v1/agent/status"
        #expect(try await agent.get(path).status == 200)
        #expect(try await agent.get(path).body["today"].int == 0)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100")]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect("refresh", root: "100", [FakeTweets.tweet("100")]))
        #expect(try await agent.get(path).body["today"].int == 1)
        // 上海时间 09:00，走到次日零点：按资料库的时区分天，不按 UTC 分。
        clock.advance(hours: 15)
        #expect(try await agent.get(path).body["today"].int == 0)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "200", [FakeTweets.tweet("200")]))
        let status = try await agent.get(path)
        #expect(status.body["today"].int == 1)
        #expect(status.body["build"].string?.isEmpty == false)
    }

    @Test("后台状态只给本机程序，插件与网页读不到")
    func nativeOnly() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for origin in [TestAgent.pluginOrigin, "https://evil.example"] {
            #expect(try await agent.get("/v1/agent/status", origin: origin).status == 403)
        }
        #expect(try await agent.send("POST", "/v1/agent/status", origin: nil).status == 405)
    }

    @Test("后台状态带着进程号：外框发现它不回话时照这个给它发信号（待定 33）")
    func pid() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.get("/v1/agent/status").body["pid"].int == Int64(ProcessInfo.processInfo.processIdentifier))
        #expect(try await agent.get("/v1/events").body["pid"].int == Int64(ProcessInfo.processInfo.processIdentifier),
                "推送也说：窗口一连上就知道，不用等问（防：后台刚重开就卡住，信号发给旧号，待定 222）")
    }

    @Test("让资料库卡住的接口：只有检查开了才有；开了以后资料库真的卡那么久，卡完照常")
    func stallSwitch() async throws {
        let plain = try await TestAgent.start()
        #expect(try await plain.send("POST", "/v1/agent/stall?seconds=1", origin: nil).status == 404, "防止用户的后台也能被弄卡")
        plain.stop()
        let agent = try await TestAgent.start(stallSwitch: true)
        defer { agent.stop() }
        #expect(try await agent.send("POST", "/v1/agent/stall?seconds=1", origin: TestAgent.pluginOrigin).status == 403, "防止插件、网页能把后台弄卡")
        #expect(try await agent.send("POST", "/v1/agent/stall?seconds=999", origin: nil).status == 400)
        // 从叫它卡住之前算起：接口等资料库卡上了才回话，紧跟着要的状态一定等卡完；回话在路上耽搁多久都不影响（同时跑的检查多时会耽搁）
        let start = Date()
        #expect(try await agent.send("POST", "/v1/agent/stall?seconds=1", origin: nil).status == 200)
        #expect(try await agent.get("/v1/agent/status").status == 200)
        #expect(Date().timeIntervalSince(start) > 0.9, "防止开关说卡了其实没卡，检查以为后台能发现卡住")
    }
}
