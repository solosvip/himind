import Shared
import Testing
@testable import Shell

@MainActor
@Suite struct AgentBuildTests {
    @Test("状态接口能区分没有后台、旧接口、正常版本和后台故障")
    func probes() async throws {
        let agent = FakeAgent()
        let client = AgentClient(port: agent.port, configuration: agent.configuration)
        agent.setDown(true)
        #expect(try await client.buildState() == .offline)
        agent.setDown(false)
        agent.setStatus(404, "{}")
        #expect(try await client.buildState() == .legacy)
        agent.setStatus(200, "{}")
        #expect(try await client.buildState() == .legacy)
        agent.setStatus(200, #"{"build":"new","today":3}"#)
        #expect(try await client.buildState() == .build("new"))
        agent.setStatus(500, "{}")
        await #expect(throws: AgentClient.Unreachable.self) { try await client.buildState() }
    }

    @Test("问后台还在不在（待定 33）：没开是连不上；回话了带着进程号；旧后台、出错了也算回了话")
    func pulse() async throws {
        let agent = FakeAgent()
        let client = AgentClient(port: agent.port, configuration: agent.configuration)
        agent.setDown(true)
        #expect(await client.pulse(patience: 1) == .unreachable, "防：后台没开被当成卡住，叫它重来")
        agent.setDown(false)
        agent.setStatus(200, #"{"build":"new","today":3,"pid":42}"#)
        #expect(await client.pulse(patience: 1) == .alive(pid: 42))
        agent.setStatus(200, #"{"build":"old","today":3}"#)
        #expect(await client.pulse(patience: 1) == .alive(pid: nil))
        agent.setStatus(500, "{}")
        #expect(await client.pulse(patience: 1) == .alive(pid: nil), "防：资料库读坏了一回（回了话）被当成卡住、把后台重开")
    }

    @Test("旧版重启为新版后，窗口才报告后台已连接")
    func watchRepairsBeforeConnecting() async throws {
        let agent = FakeAgent()
        agent.setStatus(404, "{}")
        agent.push(.init(instance: "new", seq: 0, changed: nil))
        let client = AgentClient(port: agent.port, configuration: agent.configuration)
        let lifecycle = AgentLifecycle(expected: "new", probe: { try await client.buildState() }, start: {}, restart: {
            agent.setStatus(200, #"{"build":"new","today":0}"#)
        })
        var signals: [AgentWatch.Signal] = []
        let watch = AgentWatch(client: client, prepare: { try await lifecycle.ensureReady() }) { signals.append($0) }
        watch.start()
        defer { watch.stop(); agent.setDown(true) }
        for _ in Patience() { guard signals.isEmpty else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(signals == [.online(true)])
        #expect(try await client.buildState() == .build("new"))
    }
}
