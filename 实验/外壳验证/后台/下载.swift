import CryptoKit
import Foundation

// 断点续传下载：先写进「文件名.part」，接着上次写到的地方用 Range 往下要；下完核对 sha256，对了才改成正式文件名。
// 所以正式文件在，就一定是下完并核对过的；.part 在，就是上次没下完、这次接着下。

struct DownloadFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

enum Download {
    /// progress 收到的是「这次新增的字节数」（续传时先报一次已经有的；服务器不支持续传、只能从头来时报一个负数把它扣回去）
    static func file(from url: URL, to dest: URL, sha256: String?, size: Int64?, progress: @escaping @Sendable (Int64) -> Void) async throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: dest.path) { return }
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        let part = dest.appendingPathExtension("part")
        var have = fileSize(part)
        if let size, have > size { try? fm.removeItem(at: part); have = 0 }
        if !fm.fileExists(atPath: part.path) { fm.createFile(atPath: part.path, contents: nil) }
        progress(have)
        var attempt = 0
        while size == nil || fileSize(part) < size! {
            do {
                try await RangeFetch(url: url, file: part, offset: fileSize(part), progress: progress).run()
                if size == nil { break }
            } catch {
                attempt += 1
                if attempt >= 5 { throw DownloadFailure("下载 \(url.lastPathComponent) 失败（试了 5 次）：\(error)") }
                try await Task.sleep(for: .seconds(Double(attempt * 2)))
            }
        }
        if let size, fileSize(part) != size { throw DownloadFailure("\(dest.lastPathComponent) 大小不对：\(fileSize(part))，应该 \(size)") }
        if let sha256 {
            let got = try hash(part)
            guard got == sha256.lowercased() else {
                try? fm.removeItem(at: part)
                throw DownloadFailure("\(dest.lastPathComponent) 校验不对，已删掉重下：\(got.prefix(12))…，应该 \(sha256.prefix(12))…")
            }
        }
        try fm.moveItem(at: part, to: dest)
    }

    static func fileSize(_ url: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
    }

    static func hash(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 8 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// 一次 Range 请求：收到一块写一块，边写边报进度
private final class RangeFetch: NSObject, URLSessionDataDelegate, @unchecked Sendable {   // 回调都在 URLSession 自己的串行队列上
    private let url: URL, file: URL, offset: Int64
    private let progress: @Sendable (Int64) -> Void
    private var handle: FileHandle?
    private var status = 0
    private var failure: Error?
    private var continuation: CheckedContinuation<Void, Error>?

    init(url: URL, file: URL, offset: Int64, progress: @escaping @Sendable (Int64) -> Void) {
        self.url = url; self.file = file; self.offset = offset; self.progress = progress
    }

    func run() async throws {
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        self.handle = handle
        var request = URLRequest(url: url, timeoutInterval: 60)
        if offset > 0 { request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range") }
        let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate(); try? handle.close() }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            continuation = c
            session.dataTask(with: request).resume()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if offset > 0 && status == 200 {   // 要了 Range 却回了整份：服务器不支持续传，从头写
            try? handle?.truncate(atOffset: 0)
            progress(-offset)
        }
        if status != 200 && status != 206 { failure = DownloadFailure("服务器回 \(status)") }
        completionHandler(failure == nil ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        do { try handle?.write(contentsOf: data); progress(Int64(data.count)) } catch { failure = error; dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = failure ?? error { continuation?.resume(throwing: error) }
        else if status != 200 && status != 206 { continuation?.resume(throwing: DownloadFailure("服务器回 \(status)")) }
        else { continuation?.resume() }
        continuation = nil
    }
}
