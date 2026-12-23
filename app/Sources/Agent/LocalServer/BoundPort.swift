import Foundation

/// 本地接口真在哪个端口：开后台时写 0 的（检查）由系统挑，服务开起来才知道；接口里要写自己地址的（YouTube 的中转页，WindowRoutes）照它读。
/// 服务开起来以前读到的是 nil（那时还收不到请求）。
final class BoundPort: @unchecked Sendable {
    private let lock = NSLock()
    private var port: UInt16?

    var value: UInt16? {
        lock.withLock { port }
    }

    func set(_ value: UInt16) {
        lock.withLock { port = value }
    }
}
