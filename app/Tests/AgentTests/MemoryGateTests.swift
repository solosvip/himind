import Foundation
import Shared
import Testing
@testable import Agent

// 内存统筹（本地模型统一管理第 03 张，docs/adr/0012）：两个本地模型要装进内存前问 MemoryGate。这里不起真服务：
// 「卸掉」就是记一笔、告诉它卸掉了；可用内存是假的、能调。
@Suite struct MemoryGateTests {
    static let gb: Int64 = 1_000_000_000

    /// 假的可用内存、记下卸了谁、听到的「在等谁」
    final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var free: Int64
        private var unloads: [LocalModelAPI.Key] = []
        private var preempts: [LocalModelAPI.Key] = []
        private var heard: [String?] = []
        init(free: Int64) { self.free = free }
        var available: Int64 { get { lock.withLock { free } } set { lock.withLock { free = newValue } } }
        var unloaded: [LocalModelAPI.Key] { lock.withLock { unloads } }
        var preempted: [LocalModelAPI.Key] { lock.withLock { preempts } }
        func preempt(_ key: LocalModelAPI.Key) { lock.withLock { preempts.append(key) } }
        var waits: [String?] { lock.withLock { heard } }
        func unload(_ key: LocalModelAPI.Key) { lock.withLock { unloads.append(key) } }
        func hear(_ who: String?) { lock.withLock { heard.append(who) } }
    }

    /// 语义搜索约 6 GB、转文字约 4.5 GB，留 2 GB；按意思搜时语义搜索叫「搜索」，搜完留 hold（测留满前后的，给手动拨的 ManualHold）
    static func gate(_ box: Box, hold: HoldTimer = .after(MemoryGate.searchHold)) async -> MemoryGate {
        let gate = MemoryGate(.system { box.available }, reserve: 2 * gb, hold: hold)
        for (key, work, need, urgent) in [(LocalModelAPI.Key.semantic, "语义搜索", 6 * gb, "搜索"), (.asr, "转文字", 4_500_000_000, nil)] {
            await gate.join(key, .init(work: work, need: need, unload: { [weak gate] in
                box.unload(key)
                await gate?.unloaded(key)
                return true
            }, preempt: { box.preempt(key) }, urgentWork: urgent))
        }
        await gate.watch(.asr) { box.hear($0) }
        return gate
    }

    @Test("内存够：两个一起跑，谁也不卸、谁也不等")
    func enough() async {
        let box = Box(free: 20 * Self.gb)
        let gate = await Self.gate(box)
        await gate.working(.semantic, true)
        await gate.admit(.semantic)
        #expect(await gate.wouldWait(.asr) == nil)
        await gate.working(.asr, true)
        await gate.admit(.asr)
        #expect(box.unloaded.isEmpty)
        #expect(await gate.waiting(.asr) == nil)
    }

    @Test("内存不够、另一个闲着：先卸掉闲着的，再放行（防：闲着还没到 10 分钟的白占内存，另一个干等）")
    func unloadsIdle() async {
        let box = Box(free: 3 * Self.gb)
        let gate = await Self.gate(box)
        await gate.working(.semantic, true)
        await gate.admit(.semantic)
        await gate.working(.semantic, false)
        #expect(box.unloaded.isEmpty, "没人排着：照旧闲 10 分钟再卸")
        await gate.working(.asr, true)
        #expect(await gate.wouldWait(.asr) == nil, "闲着的会被卸掉，不用等")
        await gate.admit(.asr)
        #expect(box.unloaded == [.semantic])
        #expect(box.waits.isEmpty)
    }

    @Test("内存不够、另一个在干活：排着、说清在等谁；那件活一做完就卸掉它，轮到排着的")
    func waitsForBusy() async throws {
        let box = Box(free: 3 * Self.gb)
        let gate = await Self.gate(box)
        await gate.working(.semantic, true)
        await gate.admit(.semantic)
        #expect(await gate.wouldWait(.asr) == "语义搜索", "点了「转文字」时提示条照它写")
        await gate.working(.asr, true)
        let admitted = Task { await gate.admit(.asr) }
        try await until { await gate.waiting(.asr) == "语义搜索" }
        #expect(box.unloaded.isEmpty, "防：在干活的被卸掉")
        await gate.working(.semantic, false)
        await admitted.value
        #expect(box.unloaded == [.semantic], "做完马上卸，不等 10 分钟")
        #expect(await gate.waiting(.asr) == nil)
        try await until { box.waits == ["语义搜索", nil] }
    }

    @Test("刚放行的还在往内存里装（系统报的可用内存还没降下来）：照它约占的先扣掉（防：后台重开时两个一起起来，以为装得下）")
    func justLoadedCounts() async {
        let box = Box(free: 9 * Self.gb)
        let gate = await Self.gate(box)
        await gate.working(.semantic, true)
        await gate.admit(.semantic)
        #expect(await gate.wouldWait(.asr) == "语义搜索", "9 GB 减去刚放行的 6 GB，装不下 4.5 GB 还留 2 GB")
    }

    @Test("在等谁按先后送：先送的「等语义搜索」那回慢，后来的「不用等了」也排在它后面（防：视频已经在转了还写排着）")
    func watchInOrder() async throws {
        let box = Box(free: 3 * Self.gb)
        let gate = await Self.gate(box)
        let heard = Heard()
        await gate.watch(.asr) { who in
            if who != nil { try? await Task.sleep(for: .milliseconds(100)) }
            await heard.add(who)
        }
        await gate.working(.semantic, true)
        await gate.admit(.semantic)
        let waiter = Task { await gate.admit(.asr) }
        for _ in 0..<200 where await gate.waiting(.asr) == nil { try await Task.sleep(for: .milliseconds(5)) }
        await gate.working(.semantic, false)
        await waiter.value
        for _ in 0..<200 where await heard.all.count < 2 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(await heard.all == ["语义搜索", nil])
    }

    actor Heard {
        private(set) var all: [String?] = []
        func add(_ who: String?) { all.append(who) }
    }

    @Test("别的都没装着：内存不够也放行（防：永远轮不到）")
    func aloneAlwaysFits() async {
        let box = Box(free: 1 * Self.gb)
        let gate = await Self.gate(box)
        await gate.working(.asr, true)
        #expect(await gate.wouldWait(.asr) == nil)
        await gate.admit(.asr)
        #expect(box.unloaded.isEmpty)
    }

    @Test("排着的时候被停掉（关掉本地语音识别）：不再排着，前面那个做完也不白卸")
    func cancelWhileWaiting() async throws {
        let box = Box(free: 3 * Self.gb)
        let gate = await Self.gate(box)
        await gate.working(.semantic, true)
        await gate.admit(.semantic)
        let waiting = Task { await gate.admit(.asr) }
        try await until { await gate.waiting(.asr) != nil }
        waiting.cancel()
        await waiting.value
        #expect(await gate.waiting(.asr) == nil)
        await gate.working(.semantic, false)
        #expect(box.unloaded.isEmpty, "没人排着了：做完照旧闲着，不卸")
    }

    @Test("前面那个做完、卸掉以后又来一件活：排在刚放进来的后面，等它这件做完（先来先轮，两个轮着来）")
    func takesTurns() async throws {
        let box = Box(free: 3 * Self.gb)
        let gate = await Self.gate(box)
        await gate.working(.semantic, true)
        await gate.admit(.semantic)
        await gate.working(.asr, true)
        let asr = Task { await gate.admit(.asr) }
        try await until { await gate.waiting(.asr) != nil }
        await gate.working(.semantic, false)
        await asr.value
        // 语义搜索下一条又要算：转文字这件还没做完，排着
        await gate.working(.semantic, true)
        let semantic = Task { await gate.admit(.semantic) }
        try await until { await gate.waiting(.semantic) == "转文字" }
        await gate.working(.asr, false)
        await semantic.value
        #expect(box.unloaded == [.semantic, .asr])
    }

    // MARK: 按意思搜让路（第 04 张）

    @Test("按意思搜要用、内存不够、转文字在干活：叫转文字马上停下让路、不排队，回让路的是谁；转文字重交那一段时得等搜索（防：搜一句排在一整个视频后面）")
    func searchPreempts() async throws {
        let box = Box(free: 3 * Self.gb)
        let hold = ManualHold()
        let gate = await Self.gate(box, hold: hold.timer)
        await gate.working(.asr, true)
        await gate.admit(.asr)
        #expect(await gate.makeRoom(.semantic) == ["转文字"], "网页照它弹提示条")
        #expect(box.preempted == [.asr] && box.unloaded.isEmpty, "在干活的也停，是让路不是卸掉")
        // 转文字那边轮到了要重交停下的那一段：得等搜索
        let asr = Task { await gate.admit(.asr) }
        try await until { await gate.waiting(.asr) == "搜索" }
        // 搜索算那一句：头一回要装模型，装得比留的还久
        await gate.working(.semantic, true)
        await gate.search(.semantic)
        await hold.expireAll()
        let whileLoading = await gate.waiting(.asr)
        #expect(whileLoading == "搜索", "防：留的时候到点了，搜索那一句还没算完，转文字改写成等建索引")
        await gate.searched(.semantic)
        await gate.working(.semantic, false)
        let afterSearch = await gate.waiting(.asr)
        #expect(box.unloaded.isEmpty && afterSearch == "搜索", "防：刚搜完就卸掉，一分钟里又搜要重新装")
        await hold.expireAll()
        await asr.value
        #expect(box.unloaded == [.semantic], "搜完留够了、没再搜：卸掉向量模型，轮到转文字")
        #expect(await gate.waiting(.asr) == nil)
        try await until { box.waits == ["搜索", nil] }
    }

    @Test("留着的时候又搜了：照常搜、不再叫谁让路，让路的接着等，从后来那回搜完再算（防：两回搜索中间装回来又被赶走）")
    func searchAgainKeepsWaiting() async throws {
        let box = Box(free: 3 * Self.gb)
        let hold = ManualHold()
        let gate = await Self.gate(box, hold: hold.timer)
        await gate.working(.asr, true)
        await gate.admit(.asr)
        _ = await gate.makeRoom(.semantic)
        let asr = Task { await gate.admit(.asr) }
        try await until { await gate.waiting(.asr) != nil }
        await gate.working(.semantic, true)
        await gate.search(.semantic)
        await gate.searched(.semantic)
        await gate.working(.semantic, false)
        #expect(await gate.makeRoom(.semantic) == [], "已经在内存里：不再叫谁让路，提示条不再弹")
        await gate.working(.semantic, true)
        await gate.search(.semantic)
        await gate.searched(.semantic)
        await gate.working(.semantic, false)
        await hold.expireAllButLatest()
        let stillWaiting = await gate.waiting(.asr)
        #expect(box.unloaded.isEmpty && stillWaiting == "搜索", "头一回搜完留的满了，后来那回还没满")
        await hold.expireAll()
        await asr.value
        #expect(box.unloaded == [.semantic] && box.preempted == [.asr], "只让了一回路")
    }

    @Test("留满时向量模型手上有活（建索引的一条）：等这一条算完再卸，不在中间停")
    func holdEndsWhileIndexing() async throws {
        let box = Box(free: 3 * Self.gb)
        let hold = ManualHold()
        let gate = await Self.gate(box, hold: hold.timer)
        await gate.working(.asr, true)
        await gate.admit(.asr)
        _ = await gate.makeRoom(.semantic)
        let asr = Task { await gate.admit(.asr) }
        try await until { await gate.waiting(.asr) != nil }
        await gate.working(.semantic, true)
        await hold.expireAll()
        #expect(box.unloaded.isEmpty, "防：建索引算到一半被卸掉")
        #expect(await gate.waiting(.asr) == "语义搜索", "留满了：等的是建索引这一条，不再说让搜索先用")
        await gate.working(.semantic, false)
        await asr.value
        #expect(box.unloaded == [.semantic])
    }

    @Test("内存够：按意思搜不叫谁让路，两个一起跑；另一个闲着、内存不够：照旧卸掉闲着的，不算让路（不弹提示条），搜完也不留")
    func searchWithoutYield() async throws {
        let plenty = Box(free: 20 * Self.gb)
        let both = await Self.gate(plenty)
        await both.working(.asr, true)
        await both.admit(.asr)
        #expect(await both.makeRoom(.semantic) == [])
        #expect(plenty.preempted.isEmpty && plenty.unloaded.isEmpty)

        let tight = Box(free: 3 * Self.gb)
        let idle = await Self.gate(tight)
        await idle.working(.asr, true)
        await idle.admit(.asr)
        await idle.working(.asr, false)
        #expect(await idle.makeRoom(.semantic) == [])
        #expect(tight.preempted.isEmpty && tight.unloaded == [.asr])
        await idle.working(.semantic, true)
        await idle.search(.semantic)
        await idle.searched(.semantic)
        await idle.working(.semantic, false)
        // 搜完马上点「转写」：闲着的向量模型照常先卸
        #expect(await idle.wouldWait(.asr) == nil, "防：没叫谁让路也留一分钟，提示条写搜索正在执行")
        let asr = Task { await idle.admit(.asr) }
        try await until { tight.unloaded == [.asr, .semantic] }
        asr.cancel()
        await asr.value
    }

    /// 等的是另起的任务排上、走到那一步（纯排线程）。原来等 5 秒，后台检查几条一起跑、机器又挤时偶尔轮不上（待定第 81 张），
    /// 放宽到 20 秒（和语义搜索那组检查一样）；真走不到那一步照样报
    private func until(_ done: @Sendable () async -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(20)
        while !(await done()) {
            guard ContinuousClock.now < deadline else { Issue.record("20 秒还没等到"); return }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
