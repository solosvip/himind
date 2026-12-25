import CryptoKit
import Foundation

// 断点续传的大文件下载（搜索第 04 张，照 实验/外壳验证/后台/下载.swift 跑通过的写法）：先写进「文件名.part」，接着上次写到的地方用 Range 往下要；
// 下完核对大小和 sha256，对了才改成正式文件名。所以正式文件在，就一定是下完并核对过的；.part 在，就是上次没下完、这次接着下。
// 校验不对：删掉 .part 从头再下一回，还不对才算没下成。网断了隔一会儿再要，越隔越久（电脑刚醒、网还没连上时多等等），
// 连着几回都没下到一个字节才算没下成（由叫的地方换源）。
// 暂停就是把正在下的这件活取消：.part 留着，下回接着。
struct FileDownload: Sendable {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    let network: URLSessionConfiguration
    /// 网断了隔多久再要（检查调成 0）；连着第 n 回没下到东西隔 2^(n-1) 倍，6 回一共等约 31 倍（5 秒时约两分半）
    let retryAfter: Duration
    let attempts = 6

    init(network: URLSessionConfiguration, retryAfter: Duration) {
        // 模型最大的一个文件三四 GB：单个请求不限总时长，只要不是一分钟都没动静
        let configuration = network.copy() as! URLSessionConfiguration
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 24 * 3600
        self.network = configuration
        self.retryAfter = retryAfter
    }

    /// 下到 dest；progress 收到的是「这次新增的字节数」（接着下时先报一次已经有的；服务器不支持续传、只能从头来时报一个负数把它扣回去）
    func file(from url: URL, to dest: URL, sha256: String?, size: Int64?, progress: @escaping @Sendable (Int64) -> Void) async throws {
        let files = FileManager.default
        if files.fileExists(atPath: dest.path) { return progress(Self.size(dest)) }
        try files.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        let part = dest.appendingPathExtension("part")
        for round in 1...2 {
            try await fill(part, from: url, size: size, progress: progress)
            if let size, Self.size(part) != size {
                throw Failure(description: "\(dest.lastPathComponent) 的大小不正确：\(Self.size(part))，应为 \(size)")
            }
            guard let sha256, try Self.hash(part) != sha256.lowercased() else {
                try files.moveItem(at: part, to: dest)
                return
            }
            progress(-Self.size(part))
            try? files.removeItem(at: part)
            if round == 2 { throw Failure(description: "\(dest.lastPathComponent) 两次下载均未通过校验，下载源的文件可能已损坏") }
        }
    }

    /// 把 .part 补满：从它现在的长度接着要，断了隔一会儿再要
    private func fill(_ part: URL, from url: URL, size: Int64?, progress: @escaping @Sendable (Int64) -> Void) async throws {
        let files = FileManager.default
        if let size, Self.size(part) > size { try? files.removeItem(at: part) }
        if !files.fileExists(atPath: part.path) { files.createFile(atPath: part.path, contents: nil) }
        progress(Self.size(part))
        var failed = 0
        while size == nil || Self.size(part) < size! {
            try Task.checkCancellation()
            let before = Self.size(part)
            do {
                try await RangeFetch(url: url, file: part, offset: before, network: network, progress: progress).run()
                if size == nil { return }
                // 回话成了却一个字节都没给：也算一回没成，不然一直空转
                if Self.size(part) == before { throw Failure(description: "下载源返回的内容为空") }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // 这一回有进展就不算一回失败（长文件中途断几回是常事）
                failed = Self.size(part) > before ? 1 : failed + 1
                if failed >= attempts { throw Failure(description: "下载 \(url.lastPathComponent) 失败（已尝试 \(attempts) 次）：\(error)") }
                try await Task.sleep(for: retryAfter * (1 << (failed - 1)))
            }
        }
    }

    static func size(_ url: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
    }

    /// 一个文件或文件夹里一共多少字节（按文件本身的大小算，和访达「大小」一样；不在是 0）。单个文件（运行环境里的 uv）直接量：
    /// 对着文件要「里面有什么」会回一个空的，量出来是 0（v0.4.151 以前一直没把 uv 算进去）
    static func bytes(in url: URL) -> Int64 {
        var folder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &folder), folder.boolValue,
              let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return size(url) }
        var total: Int64 = 0
        for case let file as URL in files { total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        return total
    }

    static func hash(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 8 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// 一次 Range 请求：收到一块写一块，边写边报进度；这件活被取消时连接跟着断
private final class RangeFetch: NSObject, URLSessionDataDelegate, @unchecked Sendable {   // 回调都在 URLSession 自己的串行队列上
    private let url: URL, file: URL, offset: Int64, network: URLSessionConfiguration
    private let progress: @Sendable (Int64) -> Void
    private var handle: FileHandle?
    private var status = 0
    private var failure: Error?
    private var continuation: CheckedContinuation<Void, Error>?
    private let lock = NSLock()
    private var task: URLSessionDataTask?

    init(url: URL, file: URL, offset: Int64, network: URLSessionConfiguration, progress: @escaping @Sendable (Int64) -> Void) {
        self.url = url
        self.file = file
        self.offset = offset
        self.network = network
        self.progress = progress
    }

    func run() async throws {
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        self.handle = handle
        var request = URLRequest(url: url)
        if offset > 0 { request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range") }
        let session = URLSession(configuration: network, delegate: self, delegateQueue: nil)
        defer {
            // 走到这里它唯一的任务已经做完或取消了。不用 invalidateAndCancel：Linux 上它去数没做完的任务，和正在划掉的撞上就崩
            session.finishTasksAndInvalidate()
            try? handle.close()
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                let task = session.dataTask(with: request)
                lock.withLock {
                    continuation = c
                    self.task = task
                }
                task.resume()
            }
        } onCancel: {
            lock.withLock { task }?.cancel()
        }
        try Task.checkCancellation()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if offset > 0 && status == 200 {   // 要了 Range 却回了整份：服务器不支持续传，从头写
            try? handle?.truncate(atOffset: 0)
            progress(-offset)
        }
        if status != 200 && status != 206 { failure = FileDownload.Failure(description: "下载源返回错误（\(status)）") }
        completionHandler(failure == nil ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        // 说了「这份不要」，Linux 上正文照样送过来：不写，不然文件变长了会当成有进展，一直重试不收场（待定第 231 张）
        guard failure == nil else { return }
        do {
            try handle?.write(contentsOf: data)
            progress(Int64(data.count))
        } catch {
            failure = error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let c = lock.withLock { () -> CheckedContinuation<Void, Error>? in
            defer { continuation = nil }
            return continuation
        }
        if let error = failure ?? error { c?.resume(throwing: error) } else { c?.resume() }
    }
}
