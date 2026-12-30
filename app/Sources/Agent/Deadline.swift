import Foundation

/// 等一件事最多等多久
enum Deadline {
    /// 到点还没回是 nil：不等了，那件事自己叫停
    static func within<T: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async throws -> T) async throws -> T? {
        let (results, out) = AsyncThrowingStream<T?, Error>.makeStream()
        let job = Task {
            do { out.yield(try await work()) } catch { out.finish(throwing: error) }
        }
        let clock = Task {
            try? await Task.sleep(for: limit)
            out.yield(nil)
        }
        defer {
            job.cancel()
            clock.cancel()
        }
        for try await first in results { return first }
        throw CancellationError()
    }
}
