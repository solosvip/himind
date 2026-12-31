import Foundation

/// 排着队一件一件做的活共用的一圈：有人叫就开一趟，一步步做到没有能做的；做着的时候又有人叫，收工以前再看一遍；
/// 知道什么时候又有活的，到时候自己再来。
/// 等它做完的（idle）等到的一定是眼下这一趟：最后一步回来到收工，中间不停，插不进新的一趟（待定第 238 张）。
actor StepLoop {
    enum Next: Sendable {
        /// 做了一步，接着来
        case more
        /// 没有能做的了，过多少秒再看；nil 等人叫
        case rest(TimeInterval?)
    }

    private let step: @Sendable () async -> Next
    private var job: Task<Void, Never>?
    private var alarm: Task<Void, Never>?
    /// 做着的时候又有人叫
    private var again = false
    private var stopped = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(step: @escaping @Sendable () async -> Next) { self.step = step }

    /// 手上正做着
    var running: Bool { job != nil }

    /// 有活了、到时候了
    func wake() {
        guard !stopped else { return }
        alarm?.cancel()
        alarm = nil
        guard job == nil else {
            again = true
            return
        }
        job = Task(priority: .utility) { await AskAgain.$queued.withValue(true) { await run() } }
    }

    /// 停了就不再开；手上那一步收了尾才回
    func stop() async {
        stopped = true
        alarm?.cancel()
        job?.cancel()
        await job?.value
    }

    /// 眼下能做的都做完（检查用）
    func idle() async {
        guard job != nil else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func run() async {
        var wait: TimeInterval?
        repeat {
            (again, wait) = (false, nil)
            while !Task.isCancelled {
                guard case .rest(let seconds) = await step() else { continue }
                wait = seconds
                break
            }
        } while again && !Task.isCancelled
        job = nil
        if let wait, !stopped { arm(wait) }
        for waiter in waiters { waiter.resume() }
        waiters = []
    }

    private func arm(_ wait: TimeInterval) {
        alarm = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(wait, 0.05)))
            guard !Task.isCancelled else { return }
            await self?.wake()
        }
    }
}
