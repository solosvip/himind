import Foundation
import Shared
import Testing
@testable import Shell

// 一直问后台有没有新东西（第 1 段第 05 张工单）：连上、有新的、记不全、后台关了又开，各告诉网页什么
@MainActor
@Suite struct AgentWatchTests {
    final class Signals {
        var all: [AgentWatch.Signal] = []
        /// 听到的进程号
        var met: [Int32] = []
    }

    func waitFor(_ signals: Signals, count: Int) async throws {
        for _ in Patience() { guard signals.all.count < count else { break }; try await Task.sleep(for: .milliseconds(20)) }
        #expect(signals.all.count >= count, "没等到第 \(count) 个：\(signals.all)")
    }

    @Test("连上、有新的、记不全、后台关了又开") func lifecycle() async throws {
        let agent = FakeAgent()
        let signals = Signals()
        let watch = AgentWatch(client: AgentClient(port: agent.port, configuration: agent.configuration), retry: .milliseconds(50)) {
            signals.all.append($0)
        }
        watch.start()
        defer { watch.stop() }

        agent.push(.init(instance: "a", seq: 0, changed: nil))  // 第一次来，后台说全部重取
        try await waitFor(signals, count: 1)
        #expect(signals.all == [.online(true)])  // 防：连上时说两遍要重取

        agent.push(.init(instance: "a", seq: 0, changed: []))  // 等了一会儿没新的
        agent.push(.init(instance: "a", seq: 2, changed: [7, 8]))
        try await waitFor(signals, count: 2)
        #expect(signals.all.last == .changed([7, 8]))
        // 第二次来带着上次的编号
        let second = agent.requests.dropFirst().first?.url?.query() ?? ""
        #expect(second == "after=0&instance=a")

        agent.push(.init(instance: "a", seq: 9, changed: nil))  // 太久没问，记不全了
        try await waitFor(signals, count: 3)
        #expect(signals.all.last == .changed(nil))

        agent.setDown(true)
        try await waitFor(signals, count: 4)
        #expect(signals.all.last == .online(false))
        try await Task.sleep(for: .milliseconds(200))
        #expect(signals.all.count == 4)  // 一直连不上只说一次

        let before = agent.requests.count  // 关着的时候来问的不记
        agent.setDown(false)
        agent.push(.init(instance: "b", seq: 0, changed: nil))
        try await waitFor(signals, count: 5)
        #expect(signals.all.last == .online(true))
        // 防：重连时还拿旧后台的编号来问
        #expect(agent.requests.dropFirst(before).first?.url?.query() == "after=0")
    }

    @Test("后台一连上就听到它的进程号，重开过的听到新的（防：后台刚重开就卡住，信号发给旧号、谁也收不到，待定 222）")
    func hearsPid() async throws {
        let agent = FakeAgent()
        let signals = Signals()
        let watch = AgentWatch(client: AgentClient(port: agent.port, configuration: agent.configuration), retry: .milliseconds(50),
                               met: { signals.met.append($0) }) { signals.all.append($0) }
        watch.start()
        defer { watch.stop() }
        agent.push(.init(instance: "a", seq: 0, changed: nil, pid: 41))
        try await waitFor(signals, count: 1)
        #expect(signals.met == [41])
        agent.setDown(true)
        try await waitFor(signals, count: 2)
        agent.setDown(false)
        agent.push(.init(instance: "b", seq: 0, changed: nil, pid: 42))
        try await waitFor(signals, count: 3)
        #expect(signals.met == [41, 42])
        agent.push(.init(instance: "b", seq: 1, changed: [7]))  // 旧后台不说进程号
        try await waitFor(signals, count: 4)
        #expect(signals.met == [41, 42], "没说的不能当成换了号")
    }

    /// 登记开机启动时系统说要允许（检查里换成一个开关）
    final class Approval {
        var granted = false
        var asked = 0
    }

    @Test("分类名单变了：告诉网页再要一遍；连收藏一起变的两样都说；没说变的不说（待定第 140 张）") func categories() async throws {
        let agent = FakeAgent()
        let signals = Signals()
        let watch = AgentWatch(client: AgentClient(port: agent.port, configuration: agent.configuration), retry: .milliseconds(50)) {
            signals.all.append($0)
        }
        watch.start()
        defer { watch.stop() }
        agent.push(.init(instance: "a", seq: 0, changed: nil))
        try await waitFor(signals, count: 1)
        agent.push(.init(instance: "a", seq: 1, changed: [], categories: true))
        agent.push(.init(instance: "a", seq: 2, changed: [7]))
        agent.push(.init(instance: "a", seq: 4, changed: [8], categories: true))
        try await waitFor(signals, count: 5)
        #expect(signals.all == [.online(true), .categories, .changed([7]), .changed([8]), .categories])
        // 提示词那一页（提示词第 02 张）：变了的几条；空的是只有在来的那几条走到别处了，也要说
        agent.push(.init(instance: "a", seq: 5, changed: [], prompts: [3, 5]))
        agent.push(.init(instance: "a", seq: 6, changed: [8], prompts: []))
        try await waitFor(signals, count: 8)
        #expect(Array(signals.all.dropFirst(5)) == [.prompts([3, 5]), .changed([8]), .prompts([])])
        // 和助手说的话变了（助手第 05 张）
        agent.push(.init(instance: "a", seq: 7, changed: [], assistant: true))
        try await waitFor(signals, count: 9)
        #expect(signals.all.last == .assistant)
    }

    @Test("后台要用户在系统设置里允许：说一回要允许，一直试；允许了自己连上；没开、要允许换了一种再说一回（待定 07）") func approval() async throws {
        let agent = FakeAgent()
        let signals = Signals()
        let approval = Approval()
        let watch = AgentWatch(client: AgentClient(port: agent.port, configuration: agent.configuration), retry: .milliseconds(50), prepare: {
            approval.asked += 1
            if !approval.granted { throw BackgroundService.ApprovalRequired() }
        }) { signals.all.append($0) }
        watch.start()
        defer { watch.stop() }

        try await waitFor(signals, count: 1)
        #expect(signals.all == [.approval], "防：要允许时只说「后台没开」，用户不知道去哪里点")
        // 等它又试过几回再看（不按固定的时间等：别的测试一起跑、机器忙时 50 毫秒一回会拖慢，待定第 53 张）
        for _ in Patience() { guard approval.asked < 3 else { break }; try await Task.sleep(for: .milliseconds(20)) }
        #expect(approval.asked >= 3, "防：要允许以后不再试，允许了也接不上")
        #expect(signals.all == [.approval], "防：一直要允许时每回都说一遍")

        approval.granted = true
        agent.push(.init(instance: "a", seq: 0, changed: nil))
        try await waitFor(signals, count: 2)
        #expect(signals.all.last == .online(true), "允许了：下一回就连上")

        agent.setDown(true)
        try await waitFor(signals, count: 3)
        #expect(signals.all.last == .online(false))
        approval.granted = false  // 用户又在系统设置里关掉了
        try await waitFor(signals, count: 4)
        #expect(signals.all.last == .approval, "防：先说了没开，换成要允许时不再说")
    }
}
