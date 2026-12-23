import Foundation
import Shared

// 窗口开着时隔一会儿问一回后台「还在吗」（待定 33）。AgentWatch 只管连不连得上：后台进程还在、却卡住不回话时，
// 推送那条长连接照样挂着，窗口什么都不知道，列表一片空白（2026-11-27 撞上过）。这里补上这一种：
//   问后台状态（要过资料库那一关）答不上来 → 告诉网页「正在重启」，叫后台重来（rescue：发信号让它记下卡在哪再退出，
//   等一会儿还没回来就叫系统强制重开）；之后再回话了 → 告诉网页好了，网页全部重取。
//   连不上（后台没开）不归这里管，是 AgentWatch 的「后台没开」。
// 后台自己也盯着自己（Agent 的 StallWatch，60 秒）；窗口开着时这里先发现（10 秒），用户不用等那么久。
// 几样规矩：
// - 每回答不上来都再说一回「卡住了」：后台重开后推送一连上，桥就把提示清了，这时它要是又卡住，得再说。
// - 叫后台重来，cooldown（3 分钟）里只叫一回：后台一开起来就忙过 10 秒（比如开机补活），不能一回回把它重启、停不下来；
//   这期间还卡着的，交给后台自己那 60 秒。
// - 屏幕关着时没等到回话不算数（待定 74）：合着盖子，系统隔一阵短暂醒几十秒、马上又睡，问到一半被压住，后台其实好好的；
//   这时也没人在看。真卡住了有后台自己那 60 秒。
// - 信号发给最近一回听到的进程号：问状态时后台会说，推送那条一连上也会说（met）。只靠问的话，后台刚重开、还没轮到问就又卡住时，
//   手里还是旧号，信号谁也收不到，要多等 20 秒才由系统强制重开，也留不下卡在哪（待定 222）。
// - 卡住以后一直连不上（叫它重来了也没起来）：连着 giveUp 回就不再说正在重启，交给「后台没开」。
@MainActor
final class AgentPulse {
    enum Answer: Equatable {
        /// 回话了；pid 是后台的进程号（旧后台不说）
        case alive(pid: Int32?)
        /// 连上了，但等到时候也没回话：卡住了
        case noAnswer
        /// 连不上：后台没开
        case unreachable
        /// 说不准，这一回不算数：问到一半电脑睡了，或者电脑太忙、这一问没发出去
        case unsure
    }

    private let every: Duration
    private let cooldown: Duration
    private let giveUp: Int
    private let dark: @MainActor () -> Bool
    private let ask: @MainActor () async -> Answer
    private let rescue: @MainActor (Int32?) async -> Void
    private let report: @MainActor (_ stalled: Bool) -> Void
    private var task: Task<Void, Never>?
    /// 最近一回听到的后台进程号
    private var pid: Int32?

    /// every：隔多久问一回（问本身等多久在 ask 里定）；rescue：叫卡住的后台重来，带最近一回听到的进程号；
    /// report：告诉网页卡没卡（真：正在重启；假：不再这么说，连没连上照推送那条说）；dark：屏幕是不是关着
    init(every: Duration = .seconds(10), cooldown: Duration = .seconds(180), giveUp: Int = 3, dark: @escaping @MainActor () -> Bool = { false },
         ask: @escaping @MainActor () async -> Answer, rescue: @escaping @MainActor (Int32?) async -> Void,
         report: @escaping @MainActor (_ stalled: Bool) -> Void) {
        self.every = every
        self.cooldown = cooldown
        self.giveUp = giveUp
        self.dark = dark
        self.ask = ask
        self.rescue = rescue
        self.report = report
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in await self?.run() }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    /// 推送那条说了后台的进程号（AgentWatch）
    func met(pid: Int32) {
        self.pid = pid
    }

    private func run() async {
        var stalled = false
        var gone = 0
        var rescuedAt: ContinuousClock.Instant?
        while !Task.isCancelled {
            let darkBefore = dark()
            let answer = await ask()
            if answer == .noAnswer, darkBefore || dark() {
                try? await Task.sleep(for: every)
                continue
            }
            switch answer {
            case .alive(let now):
                pid = now ?? pid
                gone = 0
                if stalled {
                    stalled = false
                    report(false)
                }
            case .noAnswer:
                stalled = true
                gone = 0
                report(true)
                if rescuedAt.map({ ContinuousClock.now - $0 >= cooldown }) ?? true {
                    rescuedAt = .now
                    await rescue(pid)
                }
            case .unsure: break
            case .unreachable:
                guard stalled else { break }  // 后台没开：不归这里管
                gone += 1
                if gone >= giveUp {
                    stalled = false
                    report(false)
                }
            }
            try? await Task.sleep(for: every)
        }
    }
}
