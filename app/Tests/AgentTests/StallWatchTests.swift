import Foundation
import Testing
@testable import Agent

/// 后台自己盯着自己（待定 33）：时间是假的，一下一下手动走，每一步都看它说没说「卡住了」。
@Suite struct StallWatchTests {
    /// 一个能控制答不答的「还在吗」：hold 为真时只记下有人问，不答；放开时把攒着的一起答了
    final class FakePart: @unchecked Sendable {
        let name: String
        private let lock = NSLock()
        private var waiting: [@Sendable () -> Void] = []
        private(set) var asked = 0
        var hold = false
        /// 被问到的那一下要做的（拨钟）：等检查自己看见再拨，机器一忙就晚了
        var whenAsked: @Sendable () -> Void = {}

        init(_ name: String) { self.name = name }

        var probe: StallWatch.Probe {
            StallWatch.Probe(name: name) { answer in
                self.whenAsked()
                self.lock.lock()
                self.asked += 1
                if self.hold { self.waiting.append(answer); self.lock.unlock(); return }
                self.lock.unlock()
                answer()
            }
        }

        func release() {
            lock.lock()
            hold = false
            let answers = waiting
            waiting = []
            lock.unlock()
            answers.forEach { $0() }
        }
    }

    final class Clock: @unchecked Sendable {
        var seconds: TimeInterval = 0
    }

    /// 它说过的「卡住了」
    final class Said: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [StallWatch.Stall] = []
        func append(_ stall: StallWatch.Stall) { lock.withLock { list.append(stall) } }
        var all: [StallWatch.Stall] { lock.withLock { list } }
    }

    private func watch(_ parts: [FakePart], clock: Clock, limit: TimeInterval = 60, confirm: TimeInterval = 0.02) -> (StallWatch, Said) {
        let said = Said()
        let watch = StallWatch(probes: parts.map(\.probe), limit: limit, confirm: confirm, now: { clock.seconds }) { said.append($0) }
        return (watch, said)
    }

    @Test("都按时回话：走多久都不说卡住")
    func healthy() {
        let main = FakePart("主线程"), library = FakePart("资料库")
        let clock = Clock()
        let (watch, said) = watch([main, library], clock: clock)
        for step in 0...30 {
            clock.seconds = Double(step * 10)
            watch.tick()
        }
        #expect(said.all.isEmpty)
        #expect(library.asked == 31, "防止只问一回就不问了：卡住发生在后来也要看得出")
    }

    @Test("资料库连着 60 秒没回话：说一回是资料库卡住，之后不再说也不再问")
    func libraryStalls() {
        let main = FakePart("主线程"), library = FakePart("资料库")
        library.hold = true
        let clock = Clock()
        let (watch, said) = watch([main, library], clock: clock)
        for step in 0...5 {
            clock.seconds = Double(step * 10)
            watch.tick()
        }
        #expect(said.all.isEmpty, "防止还没到 60 秒就当卡住（大批导入、载模型时正常的忙）")
        #expect(library.asked == 1, "防止没回话的还一直问，问的越堆越多")
        clock.seconds = 60
        watch.tick()
        #expect(said.all == [StallWatch.Stall(part: "资料库", seconds: 60)])
        clock.seconds = 70
        watch.tick()
        #expect(said.all.count == 1, "防止卡住说了好几回，记好几笔、退好几回")
        #expect(main.asked == 7, "防止说过卡住以后还在问")
    }

    @Test("慢了但在 60 秒内回了话：不算卡住，接着从头算")
    func slowButAlive() {
        let library = FakePart("资料库")
        library.hold = true
        let clock = Clock()
        let (watch, said) = watch([library], clock: clock)
        watch.tick()
        clock.seconds = 50
        watch.tick()
        library.release()
        library.hold = true
        clock.seconds = 60
        watch.tick()
        clock.seconds = 110
        watch.tick()
        #expect(said.all.isEmpty, "防止回过话的还按第一次问的时间算")
        clock.seconds = 120
        watch.tick()
        #expect(said.all == [StallWatch.Stall(part: "资料库", seconds: 60)])
    }

    /// 等它自己查完（confirm 是真的时间）
    private func settle(_ said: Said) async throws {
        for _ in Patience() { guard said.all.isEmpty else { break }; try await Task.sleep(for: .milliseconds(5)) }
    }

    @Test("真收到信号、资料库也真卡着：说一回卡住，原因写给的那句（防：信号来了后台直接崩掉，什么都没记下）")
    func reportsOnSignal() async throws {
        let library = FakePart("资料库")
        library.hold = true
        let clock = Clock()
        let (watch, said) = watch([library], clock: clock)
        watch.tick()
        clock.seconds = 7
        // 检查里用 SIGUSR2，不和正式的 SIGUSR1 混
        let source = watch.reportOnSignal(SIGUSR2, part: "窗口发现没有响应")
        defer { source.cancel() }
        // 系统登记「听这个信号」要一小会儿，登记好以前发的就丢了（Linux 上回回丢）：没听到就再发一回，听到几回也只说一回
        for _ in Patience() {
            guard said.all.isEmpty else { break }
            kill(getpid(), SIGUSR2)
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(said.all.map(\.part) == ["窗口发现没有响应"])
    }

    @Test("窗口说后台没回应、真有一块没回：只说一回，原因写窗口那边说的，秒数是这时最久没回话的那一块等了多久")
    func reportedFromWindow() async throws {
        let main = FakePart("主线程"), library = FakePart("资料库")
        library.hold = true
        let clock = Clock()
        let (watch, said) = watch([main, library], clock: clock)
        watch.tick()
        clock.seconds = 7
        watch.report("窗口发现没有响应")
        watch.report("窗口发现没有响应")
        try await settle(said)
        try await Task.sleep(for: .milliseconds(60))
        #expect(said.all == [StallWatch.Stall(part: "窗口发现没有响应", seconds: 7)], "防止只说一个写死的秒数，回头看不出卡了多久")
    }

    @Test("窗口说后台没回应、平时那一问还没轮到：当场问一回，没回的算卡住（防：非得等到下一回例行的问才发现）")
    func asksRightAway() async throws {
        let library = FakePart("资料库")
        library.hold = true
        let clock = Clock()
        library.whenAsked = { clock.seconds = 5 }
        let (watch, said) = watch([library], clock: clock)
        watch.report("窗口发现没有响应")
        try await settle(said)
        #expect(said.all == [StallWatch.Stall(part: "窗口发现没有响应", seconds: 5)])
    }

    @Test("窗口说后台没回应、自己查过都回话：不说卡住，接着盯；以后真卡住了照样发现（防：2026-12-23 电脑一忙，好好的后台被叫退两回）")
    func fineAfterAll() async throws {
        let library = FakePart("资料库")
        let clock = Clock()
        let (watch, said) = watch([library], clock: clock, confirm: 0.1)
        watch.report("窗口发现没有响应")
        watch.tick()
        watch.tick()  // 走两步：上面问的都答完了再往下
        // 查到一半，平时那一问刚好问出去、还没来得及回：也不算
        clock.seconds = 5
        library.hold = true
        watch.tick()
        try await Task.sleep(for: .milliseconds(300))
        #expect(said.all.isEmpty)
        clock.seconds = 65
        watch.tick()
        #expect(said.all == [StallWatch.Stall(part: "资料库", seconds: 60)], "防：误报过一回，以后就不盯了")
    }
}
