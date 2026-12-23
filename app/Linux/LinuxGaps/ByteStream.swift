// URLSession.bytes(for:)：一边收一边读。Linux 的 Foundation 只有等收完的 data(for:)，这里用任务的回调接一个。
import Foundation
import FoundationNetworking

extension URLSession {
    public struct AsyncBytes: AsyncSequence, Sendable {
        public typealias Element = UInt8
        let chunks: AsyncThrowingStream<Data, any Error>

        public struct AsyncIterator: AsyncIteratorProtocol {
            var chunks: AsyncThrowingStream<Data, any Error>.AsyncIterator
            var current = Data()
            var at = 0

            public mutating func next() async throws -> UInt8? {
                while at >= current.count {
                    guard let more = try await chunks.next() else { return nil }
                    (current, at) = (Data(more), 0)
                }
                defer { at += 1 }
                return current[at]
            }
        }

        public func makeAsyncIterator() -> AsyncIterator { AsyncIterator(chunks: chunks.makeAsyncIterator()) }

        /// 一行一行读；空行不给（和 Mac 上的一样）
        public var lines: AsyncThrowingStream<String, any Error> {
            let chunks = chunks
            return AsyncThrowingStream { lines in
                let reading = Task {
                    var line = Data()
                    func flush() {
                        if !line.isEmpty { lines.yield(String(decoding: line, as: UTF8.self)) }
                        line = Data()
                    }
                    do {
                        for try await chunk in chunks {
                            for byte in chunk {
                                if byte == 10 || byte == 13 { flush() } else { line.append(byte) }
                            }
                        }
                        flush()
                        lines.finish()
                    } catch {
                        lines.finish(throwing: error)
                    }
                }
                lines.onTermination = { _ in reading.cancel() }
            }
        }
    }

    public func bytes(for request: URLRequest, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (AsyncBytes, URLResponse) {
        let (chunks, feed) = AsyncThrowingStream<Data, any Error>.makeStream()
        let listener = Listener(feed: feed, outer: delegate)
        let session = URLSession(configuration: configuration, delegate: listener, delegateQueue: nil)
        let task = session.dataTask(with: request)
        feed.onTermination = { _ in
            task.cancel()
            session.finishTasksAndInvalidate()
        }
        let response = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { answer in
                listener.wait(answer)
                task.resume()
            }
        } onCancel: { task.cancel() }
        return (AsyncBytes(chunks: chunks), response)
    }
}

/// 收回话的头、一块块正文；跳转交给外面给的那个 delegate 定
private final class Listener: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var answer: CheckedContinuation<URLResponse, any Error>?
    private let feed: AsyncThrowingStream<Data, any Error>.Continuation
    private let outer: (any URLSessionTaskDelegate)?

    init(feed: AsyncThrowingStream<Data, any Error>.Continuation, outer: (any URLSessionTaskDelegate)?) {
        self.feed = feed
        self.outer = outer
    }

    func wait(_ answer: CheckedContinuation<URLResponse, any Error>) { lock.withLock { self.answer = answer } }

    private func reply(_ result: Result<URLResponse, any Error>) {
        let waiting = lock.withLock { () -> CheckedContinuation<URLResponse, any Error>? in
            defer { answer = nil }
            return answer
        }
        waiting?.resume(with: result)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        reply(.success(response))
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) { feed.yield(data) }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        reply(.failure(error ?? URLError(.badServerResponse)))
        feed.finish(throwing: error)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        guard let outer else { return completionHandler(request) }
        outer.urlSession(session, task: task, willPerformHTTPRedirection: response, newRequest: request, completionHandler: completionHandler)
    }
}
