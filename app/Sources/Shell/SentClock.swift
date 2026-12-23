import Foundation
import Synchronization

/// 记下一个请求走到哪了：什么时候真发出去的、后台回没回过话。
/// 报超时的时候，分得清是后台不回，还是请求压在窗口这边没出门、回话到了窗口还没来得及看（AgentClient.pulse）
final class SentClock: NSObject, URLSessionTaskDelegate, Sendable {
    private struct Steps {
        var sent: Date?
        var answered = false
    }
    private let steps = Mutex(Steps())

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let last = metrics.transactionMetrics.last else { return }
        let now = Steps(sent: last.requestEndDate, answered: last.responseStartDate != nil)
        steps.withLock { $0 = now }
    }

    /// 后台回过话了（哪怕窗口还没读完就到了时限）
    var answered: Bool { steps.withLock { $0.answered } }

    /// 发出去以后等满这么久了；没发出去过的是假
    func waited(_ seconds: TimeInterval, now: Date = Date()) -> Bool {
        steps.withLock { $0.sent }.map { now.timeIntervalSince($0) >= seconds } ?? false
    }
}
