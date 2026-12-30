import Foundation
import Testing
@testable import Agent

// 慢慢下的各个网站轮到谁（HostTurns，规格「慢慢下」）：补下载和几条一起导出共用这一份。
// 同一网站一次一个、两个之间隔着、每 restEvery 个歇一次，谁下的都接着数；不同网站互不等；排着、隔着的时候取消马上停。sleep 都换成假的。
@Suite struct HostTurnsTests {
    @Test("同一网站：前一个没下完后一个排着；下完以后谁来都先隔一下（导出的第一个也隔），下够 restEvery 个歇一次，补下载和导出接着数")
    func sameHost() async throws {
        let sleeps = TurnSleeps()
        let turns = HostTurns(pace: BackfillPace(restEvery: 3, random: BackfillPace.hours, sleep: { host, seconds in sleeps.add(seconds) }))
        let latch = TurnLatch()
        let order = TurnLog()
        let backfill = Task { try await turns.run("x.com") { await latch.wait(); order.add("补下载"); return ((), true) } }
        try await waitUntil { latch.entered }
        let export = Task { try await turns.run("x.com") { order.add("导出"); return ((), true) } }
        try await Task.sleep(for: .milliseconds(100))
        // 防：补下载和导出同时敲同一个网站
        #expect(order.all.isEmpty, "前一个没下完，后一个不下")
        latch.open()
        try await backfill.value
        try await export.value
        #expect(order.all == ["补下载", "导出"])
        #expect(sleeps.all == [3600], "导出的第一个也先隔：要隔多久记在网站上")
        _ = try await turns.run("x.com") { ((), true) }
        _ = try await turns.run("x.com") { ((), true) }
        // 第 3 个下完歇一次（从 500～800 里取的）；三个是补下载、导出混着数的
        #expect(sleeps.all == [3600, 3600, 1_800_000])
    }

    @Test("连不上、过一会儿再试同一件的不算数：不往下数，下一个不用隔")
    func uncounted() async throws {
        let sleeps = TurnSleeps()
        let turns = HostTurns(pace: BackfillPace(random: BackfillPace.hours, sleep: { _, seconds in sleeps.add(seconds) }))
        _ = try await turns.run("x.com") { ((), false) }
        _ = try await turns.run("x.com") { ((), true) }
        #expect(sleeps.all.isEmpty)
    }

    @Test("不同网站互不等：一个网站正隔着、歇着，另一个照样马上下")
    func otherHosts() async throws {
        // 隔、歇都是一小时：机器忙、下一个过了好几秒才排上，a.com 照样还隔着（不用最短的 1 秒：过了 1 秒就不用隔了，待定第 47 张）
        let turns = HostTurns(pace: BackfillPace(random: { _ in 3600 }, sleep: { _, _ in try await Task.sleep(for: .seconds(3600)) }))
        _ = try await turns.run("a.com") { ((), true) }
        let waiting = Task { try await turns.run("a.com") { ((), true) } }
        let other = try await turns.run("b.com") { ("b.com 下好了", true) }
        #expect(other == "b.com 下好了")
        waiting.cancel()
        await #expect(throws: CancellationError.self) { try await waiting.value }
    }

    @Test("排着、隔着的时候取消：马上不等了、不下；网站让给下一个，隔着时取消的那一下下一个不补等")
    func cancel() async throws {
        let sleeps = TurnSleeps()
        // 隔的那一下一直等着（像是隔着时点了暂停、取消导出）
        let turns = HostTurns(pace: BackfillPace(random: BackfillPace.hours, sleep: { _, seconds in
            sleeps.add(seconds)
            try await Task.sleep(for: .seconds(3600))
        }))
        let latch = TurnLatch()
        let order = TurnLog()
        let holder = Task { try await turns.run("x.com") { await latch.wait(); return ((), false) } }
        try await waitUntil { latch.entered }
        let queued = Task { try await turns.run("x.com") { order.add("排着的那个"); return ((), true) } }
        try await Task.sleep(for: .milliseconds(50))
        queued.cancel()
        // 防：取消导出时补下载正在下一个大视频，取消要等它下完才生效
        await #expect(throws: CancellationError.self) { try await queued.value }
        latch.open()
        try await holder.value
        _ = try await turns.run("x.com") { ((), true) }
        let gapped = Task { try await turns.run("x.com") { order.add("隔着的那个"); return ((), true) } }
        try await waitUntil { sleeps.all.count == 1 }
        gapped.cancel()
        await #expect(throws: CancellationError.self) { try await gapped.value }
        _ = try await turns.run("x.com") { order.add("下一个"); return ((), true) }
        #expect(order.all == ["下一个"], "取消了的都没下")
        #expect(sleeps.all.count == 1, "下一个不补等，网站也没被占着")
    }

    @Test("网站闲着的时间比要隔的还长：下一个不用再等（排空了又来活不白等）")
    func idle() async throws {
        let sleeps = TurnSleeps()
        let turns = HostTurns(pace: BackfillPace(gap: 0.05...0.05, random: { $0.lowerBound }, sleep: { _, seconds in sleeps.add(seconds) }))
        _ = try await turns.run("x.com") { ((), true) }
        try await Task.sleep(for: .milliseconds(200))
        _ = try await turns.run("x.com") { ((), true) }
        #expect(sleeps.all.isEmpty)
    }

    private func waitUntil(_ done: @Sendable () -> Bool) async throws {
        for _ in Patience() { guard !done() else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(done(), "等太久了")
    }
}

/// 记下叫等了几回、等多久（不真等）
private final class TurnSleeps: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [Double] = []
    func add(_ seconds: Double) { lock.withLock { list.append(seconds) } }
    var all: [Double] { lock.withLock { list } }
}

private final class TurnLog: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [String] = []
    func add(_ text: String) { lock.withLock { list.append(text) } }
    var all: [String] { lock.withLock { list } }
}

/// 让一个 work 停在里面，等放了再往下（看「前一个没下完」）
private final class TurnLatch: @unchecked Sendable {
    private let lock = NSLock()
    private var isEntered = false
    private var isOpen = false
    var entered: Bool { lock.withLock { isEntered } }
    func open() { lock.withLock { isOpen = true } }
    func wait() async {
        lock.withLock { isEntered = true }
        while !lock.withLock({ isOpen }) { try? await Task.sleep(for: .milliseconds(5)) }
    }
}
