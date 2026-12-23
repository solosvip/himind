import Foundation
import Testing
@testable import Shell

/// 窗口开着时隔一会儿问后台还在不在（待定 33）：答不上来就告诉网页「正在重启」、叫后台重来；回话了就说好了。
@MainActor
@Suite struct AgentPulseTests {
    @MainActor final class Agent {
        var answers: [AgentPulse.Answer] = []
        var asked = 0
        var rescued: [Int32?] = []
        var said: [Bool] = []

        /// 问之前、问之后屏幕是不是关着（照问的先后）；没写的是开着
        var dark: [Int: Bool] = [:]
        private var looked = 0
        /// 第几回问的时候顺带做什么
        var onAsk: @MainActor (Int) -> Void = { _ in }

        func pulse(cooldown: Duration = .zero) -> AgentPulse {
            AgentPulse(every: .milliseconds(5), cooldown: cooldown, dark: {
                self.looked += 1
                return self.dark[self.looked] ?? false
            }, ask: {
                self.asked += 1
                self.onAsk(self.asked)
                return self.answers.isEmpty ? .alive(pid: 42) : self.answers.removeFirst()
            }, rescue: { pid in self.rescued.append(pid) }) { stalled in self.said.append(stalled) }
        }
    }

    private func wait(until done: @MainActor () -> Bool) async throws {
        for _ in Patience() { guard !done() else { break }; try await Task.sleep(for: .milliseconds(5)) }
        #expect(done())
    }

    @Test("一直回话：不说什么，也不去叫后台重来")
    func healthy() async throws {
        let agent = Agent()
        let pulse = agent.pulse()
        pulse.start()
        try await wait { agent.asked >= 5 }
        pulse.stop()
        #expect(agent.said.isEmpty)
        #expect(agent.rescued.isEmpty)
    }

    @Test("答不上来：告诉网页正在重启，照上回说的进程号叫它重来；再回话了说好了")
    func stallThenBack() async throws {
        let agent = Agent()
        agent.answers = [.alive(pid: 42), .noAnswer, .unreachable, .unreachable, .alive(pid: 77)]
        let pulse = agent.pulse()
        pulse.start()
        try await wait { agent.said.count == 2 }
        pulse.stop()
        #expect(agent.said == [true, false], "防止卡住了窗口一片空白什么都不说，或者好了以后提示一直挂着")
        #expect(agent.rescued == [42], "防止卡住了干等，或者每问一回都叫一回重来")
    }

    @Test("连不上（后台没开）：不归这里管，不说正在重启")
    func unreachableIsNotStall() async throws {
        let agent = Agent()
        agent.answers = [.unreachable, .unreachable, .unreachable]
        let pulse = agent.pulse()
        pulse.start()
        try await wait { agent.asked >= 5 }
        pulse.stop()
        #expect(agent.said.isEmpty, "防止后台没开（插件那边说「请打开 himind」的情形）被说成正在重启")
        #expect(agent.rescued.isEmpty)
    }

    @Test("说不准的那一回不算数：不说正在重启、不叫它重来；正说着正在重启时也不当成后台没开")
    func unsure() async throws {
        let idle = Agent()
        idle.answers = [.alive(pid: 42), .unsure, .unsure, .unsure, .alive(pid: 42)]
        let calm = idle.pulse()
        calm.start()
        try await wait { idle.asked >= 6 }
        calm.stop()
        #expect(idle.said.isEmpty && idle.rescued.isEmpty, "防：电脑一忙，把好好的后台重启")
        let down = Agent()
        down.answers = [.alive(pid: 42), .noAnswer, .unsure, .unsure, .unsure, .unsure, .alive(pid: 77)]
        let pulse = down.pulse()
        pulse.start()
        try await wait { down.said.count == 2 }
        pulse.stop()
        #expect(down.said == [true, false])
        #expect(down.answers.isEmpty, "防：说不准的凑满 3 回，就当成后台没开、把提示收了")
    }

    @Test("重开好了又卡住：再说一回正在重启（防：推送一连上桥就清了提示，又卡住时窗口一片空白）")
    func stallsAgain() async throws {
        let agent = Agent()
        agent.answers = [.alive(pid: 42), .noAnswer, .noAnswer, .alive(pid: 77), .noAnswer, .alive(pid: 78)]
        let pulse = agent.pulse()
        pulse.start()
        try await wait { agent.said.count == 5 }
        pulse.stop()
        #expect(agent.said == [true, true, false, true, false])
        #expect(agent.rescued == [42, 42, 77])
    }

    @Test("叫过一回重来，过一会儿又卡：冷却里不再叫，只说正在重启（防：后台一开起来就忙，窗口一回回把它重启、停不下来）")
    func cooldown() async throws {
        let agent = Agent()
        agent.answers = [.alive(pid: 42), .noAnswer, .alive(pid: 77), .noAnswer, .noAnswer, .alive(pid: 77)]
        let pulse = agent.pulse(cooldown: .seconds(60))
        pulse.start()
        try await wait { agent.said.count == 5 }
        pulse.stop()
        #expect(agent.said == [true, false, true, true, false])
        #expect(agent.rescued == [42])
    }

    @Test("卡住以后一直连不上：连着 3 回就不再说正在重启，交给「后台没开」（防：后台起不来时一直写正在重新启动）")
    func givesUp() async throws {
        let agent = Agent()
        agent.answers = [.alive(pid: 42), .noAnswer, .unreachable, .unreachable, .unreachable, .unreachable, .unreachable]
        let pulse = agent.pulse()
        pulse.start()
        try await wait { agent.answers.isEmpty }
        pulse.stop()
        #expect(agent.said == [true, false])
        #expect(agent.rescued == [42])
    }

    @Test("屏幕关着时没等到回话不算数：问之前关着、问完时关着都一样；屏幕开着再没等到才叫它重来（防：合着盖子系统短暂醒着时，把好好的后台重启）", arguments: [1, 2])
    func darkScreen(moment: Int) async throws {
        let agent = Agent()
        agent.answers = [.noAnswer, .alive(pid: 42), .noAnswer, .alive(pid: 77)]
        agent.dark = [moment: true]
        let pulse = agent.pulse()
        pulse.start()
        try await wait { agent.said.count == 2 }
        pulse.stop()
        #expect(agent.said == [true, false], "只有后一回（屏幕开着）算数")
        #expect(agent.rescued == [42])
    }

    @Test("卡住以后屏幕关了：回话了照样说好了（防：屏幕一关就什么都不听，正在重启一直挂着）")
    func answersInTheDark() async throws {
        let agent = Agent()
        agent.answers = [.alive(pid: 42), .noAnswer]
        for look in 4...2000 { agent.dark[look] = true }
        let pulse = agent.pulse()
        pulse.start()
        try await wait { agent.said.count == 2 }
        pulse.stop()
        #expect(agent.said == [true, false])
    }

    @Test("后台重开了、还没轮到问就又卡住：信号发给推送里听到的新进程号（防：发给旧号，谁也收不到，待定 222）")
    func signalsTheNewPid() async throws {
        let agent = Agent()
        agent.answers = [.alive(pid: 41), .noAnswer]
        let pulse = agent.pulse()
        agent.onAsk = { if $0 == 2 { pulse.met(pid: 42) } }  // 头一回问到的是 41；第二回问之前后台重开过，推送说了 42
        pulse.start()
        try await wait { agent.said.count == 2 }
        pulse.stop()
        #expect(agent.rescued == [42])
    }

    @Test("一开始就答不上来、还不知道进程号：也说正在重启，叫重来时不带进程号")
    func stallBeforeKnowingPid() async throws {
        let agent = Agent()
        agent.answers = [.noAnswer]
        let pulse = agent.pulse()
        pulse.start()
        try await wait { agent.said == [true, false] }
        pulse.stop()
        #expect(agent.rescued == [nil])
    }
}
