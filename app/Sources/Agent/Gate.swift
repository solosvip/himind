/// 同时最多几件
actor Gate {
    private var free: Int
    private var queue: [CheckedContinuation<Void, Never>] = []

    init(_ most: Int) { free = most }

    func run<T: Sendable>(_ work: @Sendable () async -> T) async -> T {
        if free > 0 { free -= 1 } else { await withCheckedContinuation { queue.append($0) } }
        let result = await work()
        if queue.isEmpty { free += 1 } else { queue.removeFirst().resume() }
        return result
    }
}
