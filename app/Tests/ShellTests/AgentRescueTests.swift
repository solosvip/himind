import Darwin
import Foundation
import Testing
@testable import Shell

/// 叫卡住的后台重来（待定 33）：先发信号让它记下再退出，等不回来再叫系统强制重开（只有正式装好的）；进程号先核对是不是 himind 的后台。
@MainActor
@Suite struct AgentRescueTests {
    @MainActor final class Hands {
        var agents: Set<Int32> = [42]
        var signalled: [Int32] = []
        var kickstarts = 0
        var answers: [AgentPulse.Answer] = []

        var fake: AgentRescue.Hands {
            AgentRescue.Hands(isAgent: { self.agents.contains($0) }, signal: { self.signalled.append($0) },
                              kickstart: { Task { @MainActor in self.kickstarts += 1 } })
        }

        func ask() -> AgentPulse.Answer { answers.isEmpty ? .noAnswer : answers.removeFirst() }
    }

    /// wait：回来了的情形给得宽（一回话就停，不白等；机器忙时几毫秒的间隔会拖长），等不回来的情形给得短
    private func rescue(_ hands: Hands, pid: Int32?, managed: Bool, wait: Duration = .seconds(5)) async {
        await AgentRescue.run(pid: pid, managed: managed, wait: wait, every: .milliseconds(5), ask: { hands.ask() }, hands: hands.fake)
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(10))
    }

    @Test("发了信号它回来了：不再叫系统重开")
    func cameBack() async {
        let hands = Hands()
        hands.answers = [.unreachable, .alive(pid: 77)]
        await rescue(hands, pid: 42, managed: true)
        #expect(hands.signalled == [42])
        #expect(hands.kickstarts == 0, "防止后台已经自己重开好了，又被强制重开一回")
    }

    @Test("发了信号等不回来：正式装好的叫系统强制重开一回；检查版、裸外框不叫")
    func neverBack() async {
        let installed = Hands()
        await rescue(installed, pid: 42, managed: true, wait: .milliseconds(60))
        #expect(installed.signalled == [42])
        #expect(installed.kickstarts == 1, "防止信号没接住，后台一直卡着")
        let check = Hands()
        await rescue(check, pid: 42, managed: false, wait: .milliseconds(60))
        #expect(check.kickstarts == 0, "防止检查版去叫系统重开用户的那个后台")
    }

    @Test("时候到了、最后那一问说不准（电脑太忙没发出去）：接着问，回话了就不强制重开（防：2026-12-23 00:17 把刚开好的后台又关掉一回）")
    func unsureKeepsAsking() async {
        let busy = Hands()
        busy.answers = Array(repeating: .unsure, count: 40) + [.alive(pid: 77)]
        await rescue(busy, pid: 42, managed: true, wait: .milliseconds(1))
        #expect(busy.kickstarts == 0)
        #expect(busy.answers.isEmpty, "要一直问到说得准")
        let gone = Hands()
        gone.answers = Array(repeating: .unsure, count: 10) + [.unreachable]
        await rescue(gone, pid: 42, managed: true, wait: .milliseconds(1))
        #expect(gone.kickstarts == 1, "防止说得准是没开了还一直等")
    }

    @Test("进程号不是 himind 的后台（被别的程序接着用了）、不知道进程号：不发信号")
    func notOurs() async {
        let hands = Hands()
        hands.answers = [.alive(pid: 42)]
        await rescue(hands, pid: 9999, managed: true)
        hands.answers = [.alive(pid: 42)]
        await rescue(hands, pid: nil, managed: true)
        #expect(hands.signalled.isEmpty, "防止把进程号对不上的别人的程序关掉")
    }

    @Test("认后台：这个进程的程序是应用里的 Contents/MacOS/Agent 才算，路径经过替身也认")
    func recognizesAgent() throws {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        #expect(proc_pidpath(getpid(), &buffer, UInt32(buffer.count)) > 0)
        let me = URL(filePath: String(cString: buffer))
        let bundle = FileManager.default.temporaryDirectory.appending(path: "himind-rescue-\(UUID().uuidString).app")
        defer { try? FileManager.default.removeItem(at: bundle) }
        try FileManager.default.createDirectory(at: bundle.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
        #expect(!AgentRescue.isAgent(getpid(), bundle: bundle), "防止随便一个进程都当成后台")
        try FileManager.default.createSymbolicLink(at: bundle.appending(path: "Contents/MacOS/Agent"), withDestinationURL: me)
        #expect(AgentRescue.isAgent(getpid(), bundle: bundle), "防止 /tmp 这种替身路径对不上，认不出自己的后台")
        #expect(!AgentRescue.isAgent(-1, bundle: bundle))
    }
}
