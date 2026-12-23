import Foundation
import Testing
@testable import Shell

@MainActor
@Suite struct AgentLifecycleTests {
    @MainActor final class System {
        var state: AgentLifecycle.State = .offline
        var approvalDenied = false
        var starts = 0
        var restarts = 0

        func lifecycle() -> AgentLifecycle {
            AgentLifecycle(expected: "new", attempts: 2, retry: .milliseconds(1), probe: { self.state }, start: {
                self.starts += 1
                if self.approvalDenied { throw Failure() }
                self.state = .build("new")
            }, restart: {
                self.restarts += 1
                if self.approvalDenied { throw Failure() }
                self.state = .build("new")
            })
        }
        struct Failure: Error {}
    }

    @Test("后台没开时叫起，同版直接使用，旧版和旧接口重启后才使用")
    func matchingBuildOnly() async throws {
        for initial in [AgentLifecycle.State.offline, .build("old"), .legacy, .build("new")] {
            let system = System()
            system.state = initial
            let lifecycle = system.lifecycle()
            try await lifecycle.ensureReady()
            #expect(system.state == .build("new"))
            // 再次连接不会再重启一个已经匹配的后台。
            let repairs = system.starts + system.restarts
            try await lifecycle.ensureReady()
            #expect(system.starts + system.restarts == repairs)
        }
    }

    @Test("系统尚未授权时不报告已连接；用户允许后同一窗口能重试恢复")
    func deniedApproval() async throws {
        for initial in [AgentLifecycle.State.offline, .legacy] {
            let system = System()
            system.state = initial
            system.approvalDenied = true
            let lifecycle = system.lifecycle()
            await #expect(throws: System.Failure.self) { try await lifecycle.ensureReady() }
            #expect(system.state == initial)
            system.approvalDenied = false
            try await lifecycle.ensureReady()
            #expect(system.state == .build("new"))
        }
    }

    @Test("重启后仍旧版：报错且不无限重启")
    func staleAfterRestart() async {
        var repairs = 0
        let lifecycle = AgentLifecycle(expected: "new", attempts: 1, retry: .milliseconds(1), probe: { .build("old") },
                                       start: {}, restart: { repairs += 1 })
        for _ in 0..<2 {
            await #expect(throws: (any Error).self) { try await lifecycle.ensureReady() }
        }
        #expect(repairs == 1)
    }

    @Test("后台用户关不掉（待定 33）：连上以后后台不见了，窗口照样再登记一回、接着用；还在的不重复登记")
    func agentGoneAfterConnected() async throws {
        let system = System()
        let window = system.lifecycle()
        try await window.ensureReady()
        #expect(system.starts == 1)
        system.state = .offline  // 被系统设置关了又打开、登记丢了：窗口不干等，自己再登记
        try await window.ensureReady()
        #expect(system.starts == 2)
        try await window.ensureReady()
        #expect(system.starts == 2, "防止后台好好的还一遍遍登记")
    }
}
