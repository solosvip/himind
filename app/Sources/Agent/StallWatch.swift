import Foundation

// 后台自己盯着自己（待定 33）：后台崩了、被强制退出，系统照启动配置里的 KeepAlive 马上再开起来；
// 缺的是「卡住不回话」——进程还在，系统不管，窗口和插件却什么都拿不到（2026-11-27：存菜单栏设置时发通知等主线程，
// 主线程没回来，资料库一直占着，窗口里的列表一片空白）。
//
// 单独一条线（不在主线程，也不在资料库那条线上），每 every 问一回主线程和资料库「还在吗」；
// 哪一个连着 limit 没回话，就说一声卡住了（onStall：正式的记一笔、留下各条线停在哪，然后退出，系统再开起来）。
// 没回话的不再追着问，免得问的越堆越多；说过一回卡住以后什么都不问了。
// 窗口那边先发现（问后台 10 秒没回音）时也从这里说（report）：先自己查一遍，confirm 秒里主线程、资料库都回了话就是没卡住，
// 不退（待定 207：电脑很忙时慢的是窗口，后台好好的）；有一块没回，走同一条路记一笔再退出，记的秒数是这时最久没回话的那一块等了多久。
// limit 定 60 秒：大批导入、备份、载模型这种正常的忙不该占着主线程和资料库，就算占着一会儿也到不了 60 秒。
final class StallWatch: @unchecked Sendable {
    struct Probe: Sendable {
        let name: String
        /// 问一回；答了就调 answer（在哪条线上调都行）
        let ask: @Sendable (_ answer: @escaping @Sendable () -> Void) -> Void

        /// 主线程：系统的通知、打开窗口都在这里（资料库那一块在 Library+Liveness）
        static let mainThread = Probe(name: "主线程") { answer in DispatchQueue.main.async { answer() } }
    }

    struct Stall: Sendable, Equatable {
        /// 卡住的是哪一块：主线程、资料库，或者窗口那边说的原因
        let part: String
        let seconds: Int
    }

    private let queue = DispatchQueue(label: "himind.stall-watch")
    private let probes: [Probe]
    private let every: TimeInterval
    private let limit: TimeInterval
    private let confirm: TimeInterval
    private let now: @Sendable () -> TimeInterval
    private let onStall: @Sendable (Stall) -> Void
    /// 问了还没回话的：哪一块、什么时候问的（只在 queue 上碰）
    private var waiting: [String: TimeInterval] = [:]
    private var stalled = false
    private var timer: DispatchSourceTimer?

    /// now：秒，只往前走；默认不算睡眠的那段（合上盖子睡了一夜，醒来不能当成卡了一夜）
    /// confirm：别处说卡住了，自己查一遍等多久
    init(probes: [Probe], every: TimeInterval = 10, limit: TimeInterval = 60, confirm: TimeInterval = 5,
         now: @escaping @Sendable () -> TimeInterval = StallWatch.awakeSeconds, onStall: @escaping @Sendable (Stall) -> Void) {
        self.probes = probes
        self.every = every
        self.limit = limit
        self.confirm = confirm
        self.now = now
        self.onStall = onStall
    }

    /// 开机以来醒着的秒数（mach 时钟睡眠时停走）
    static func awakeSeconds() -> TimeInterval { TimeInterval(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000 }

    func start() {
        queue.sync {
            guard timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: every, leeway: .seconds(1))
            timer.setEventHandler { [weak self] in self?.check() }
            timer.resume()
            self.timer = timer
        }
    }

    /// 走一步（检查里手动调；正式的由 start 里的计时器每 every 调一回）
    func tick() { queue.sync { check() } }

    /// 别处发现卡住了（窗口那边说的，part 是原因）：没在等回话的几块各问一回，confirm 秒后还有没回的才算
    func report(_ part: String) {
        queue.async {
            guard !self.stalled else { return }
            for probe in self.probes where self.waiting[probe.name] == nil { self.send(probe) }
            self.queue.asyncAfter(deadline: .now() + self.confirm) { self.settle(part) }
        }
    }

    private func settle(_ part: String) {
        guard !stalled else { return }
        let time = now()
        // 只看等了一阵的：平时那一问正赶在这时候刚问出去，还没来得及回，不是卡住
        guard let longest = waiting.values.map({ time - $0 }).filter({ $0 >= confirm / 2 }).max() else {
            AgentLog.write("\(part)：自己查过，主线程和资料库都回话，没卡住，不退")
            return
        }
        say(Stall(part: part, seconds: Int(longest.rounded())))
    }

    /// 收到这个信号（窗口发的，待定 33）就当别处说卡住了，part 是原因；返回的要一直留着，丢了就不听了。
    /// 写在这里不写在 main.swift：那里的闭包被当成主线程上的，信号来时不在主线程，运行时会直接让后台崩掉（2026-11-27 全链路检查撞上）
    func reportOnSignal(_ number: Int32, part: String) -> DispatchSourceSignal {
        Darwin.signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: queue)
        source.setEventHandler { [weak self] in self?.report(part) }
        source.resume()
        return source
    }

    private func check() {
        guard !stalled else { return }
        let time = now()
        for probe in probes {
            if let since = waiting[probe.name] {
                if time - since >= limit { return say(Stall(part: probe.name, seconds: Int((time - since).rounded()))) }
                continue
            }
            send(probe)
        }
    }

    private func send(_ probe: Probe) {
        let name = probe.name
        waiting[name] = now()
        probe.ask { [weak self] in self?.queue.async { [weak self] in self?.waiting[name] = nil } }
    }

    private func say(_ stall: Stall) {
        guard !stalled else { return }
        stalled = true
        timer?.cancel()
        timer = nil
        onStall(stall)
    }
}
