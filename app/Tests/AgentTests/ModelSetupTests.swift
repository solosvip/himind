import Foundation
import Shared
import Testing
@testable import Agent

// 本地模型那一行现在什么样（ModelSetup.model）：正问着的时候刚好下完，说的也得对得上（待定第 250 张）。
// 直接用 ModelSetup，用它的那一层换成能停住的（SlowUser），把「刚好」摆成每回都碰上。整条下载从接口走一遍在 LocalModelTests。
@Suite struct ModelSetupTests {
    /// 试一回、问「服务起着没有」时能先停住
    actor SlowUser: ModelUser {
        private(set) var checking = false
        private(set) var asked = false
        private var holdNext = false
        private var check: CheckedContinuation<Void, Never>?
        private var ask: CheckedContinuation<Void, Never>?

        func check(_ paths: ModelSetup.Paths) async throws {
            await withCheckedContinuation {
                check = $0
                checking = true
            }
        }

        var running: Bool {
            get async {
                if holdNext {
                    holdNext = false
                    await withCheckedContinuation {
                        ask = $0
                        asked = true
                    }
                }
                return false
            }
        }

        func holdNextAsk() { holdNext = true }
        func passCheck() { check?.resume() }
        func answer() { ask?.resume() }
        func stop() async {}
        func turnedOn() async {}
        func removed() async {}
        var extraBytes: Int64 { get async { 0 } }
    }

    @Test("设置页正问着、刚好下完：说的是下好了、开着（防：闪一下「没打开」，用户以为要自己再开）")
    func finishesWhileAsked() async throws {
        let fake = try FakeModelServer.start()
        defer { fake.stop() }
        let root = TestTemp.root.appending(path: "himind-setup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try Library(root: root, now: { TestAgent.now }), user = SlowUser()
        let recipe = ModelRecipe(key: .semantic, name: "语义搜索", memory: 1, downloads: fake.sources().downloads, venv: "向量服务", staging: "uv",
                                 installPackages: "安装库", fetchModel: "下载模型", log: "向量服务.log", awake: "himind checks")
        let setup = ModelSetup(library: library, recipe: recipe, download: FileDownload(network: Downloads.offlineNetwork, retryAfter: .milliseconds(10)),
                               turns: RuntimeTurns(), user: user)

        try await setup.act(.download)
        try await PhoneInboxTests.waitUntil { await user.checking }
        await user.holdNextAsk()
        async let answer = setup.model()
        try await PhoneInboxTests.waitUntil { await user.asked }
        await user.passCheck()
        try await PhoneInboxTests.waitUntil { try await setup.model().state == .ready }
        await user.answer()
        let said = try await answer
        #expect(said.state == .ready && said.on, "\(said)")
    }
}
