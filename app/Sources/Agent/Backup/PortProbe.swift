import Foundation
import Network

// 自己敲一下服务器的端口（待定第 14 张）：用来分清服务器为什么连不上。
// 服务器备份用 ssh 连，ssh 说的「Connection refused」由 restic 转出来。restic 0.19 读 ssh 的输出和等 ssh 退出是两个小任务，
// 后者一关管道，前者没读到的那句就丢了：机器忙时（CI 虚拟机里撞上过）只剩 restic 自己那句「sftp 没开成、对方断开」，
// 用户填错端口也看不出是端口的事。这时 BackupRemote.knock 叫这里连一下 host:port：被拒、连不上、连上了。
enum PortProbe {
    enum Answer: Sendable, Equatable {
        /// 那台机器在，端口上没有东西在听
        case refused
        /// 找不到、到不了、等了 within 还没回话
        case unreachable
        /// 连上了（端口上有东西，只是不是 SSH，或者连上以后又断了）
        case open
    }

    static func knock(_ host: String, _ port: Int, within: Duration = .seconds(3)) async -> Answer {
        guard let number = NWEndpoint.Port(rawValue: UInt16(clamping: port)), port > 0 else { return .unreachable }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: number, using: .tcp)
        let once = Once(connection)
        return await withCheckedContinuation { continuation in
            once.reply = { continuation.resume(returning: $0) }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: once.answer(.open)
                // 被拒时 Network 先报 waiting（等网络变了再试），不报 failed：两种都看是不是被拒
                case .waiting(let error), .failed(let error): once.answer(Self.refused(error) ? .refused : .unreachable)
                default: break
                }
            }
            connection.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + Double(within.components.seconds) + Double(within.components.attoseconds) / 1e18) {
                once.answer(.unreachable)
            }
        }
    }

    private static func refused(_ error: NWError) -> Bool {
        if case .posix(let code) = error { return code == .ECONNREFUSED }
        return false
    }

    /// 只回一次话（连上、被拒、到点，谁先来算谁），回完就断开
    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private let connection: NWConnection
        private var done = false
        var reply: (@Sendable (Answer) -> Void)?

        init(_ connection: NWConnection) { self.connection = connection }

        func answer(_ answer: Answer) {
            let reply: (@Sendable (Answer) -> Void)? = lock.withLock {
                guard !done else { return nil }
                done = true
                return self.reply
            }
            guard let reply else { return }
            connection.stateUpdateHandler = nil
            connection.cancel()
            reply(answer)
        }
    }
}
