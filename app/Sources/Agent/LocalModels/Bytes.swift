import Synchronization

/// 下了多少字节（下载在别的线程里报）：设置页那一步的进度（ModelSetup），下 uv 时这一个源报过多少（ModelRuntime.fetchUV）
final class Bytes: Sendable {
    private let value = Atomic<Int64>(0)
    @Sendable func add(_ n: Int64) { value.add(n, ordering: .relaxed) }
    func reset() { value.store(0, ordering: .relaxed) }
    var current: Int64 { value.load(ordering: .relaxed) }
    /// 拿走记下的、清零
    func take() -> Int64 { value.exchange(0, ordering: .relaxed) }
}
