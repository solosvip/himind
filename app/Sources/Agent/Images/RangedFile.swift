import Foundation

// 一个大文件一段一段要（哔哩哔哩这条线第 06 张）：哔哩哔哩的视频服务器有的不给「整份」「从这里到最后」，只给写明从哪到哪的一段
// （2026-12-24 看 yt-dlp 的写法、又在真服务器上试过：要带来路，一段一段的都给）。
// 同一份文件在几台服务器上都有：一台不给、断了就换下一台，从断的地方接着要；转了一圈都不行才算没下成。
struct RangedFile: Sendable {
    let session: URLSession
    let referer: String
    var piece: Int64 = 10 << 20

    /// 下到 file（已经有的换掉）。没下成抛 MediaFetcher.Failure，里面不写地址（地址里有账号）。heard 收到下了几成，一段下完报一回
    func fetch(_ urls: [URL], to file: URL, heard: @Sendable (Double) -> Void = { _ in }) async throws {
        guard !urls.isEmpty else { throw MediaFetcher.Failure(description: "没有能下的地址") }
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        var at: Int64 = 0, total: Int64?, which = 0, missed = 0
        while total.map({ at < $0 }) ?? true {
            do {
                let got = try await part(urls[which % urls.count], from: at)
                defer { try? FileManager.default.removeItem(at: got.file) }
                let bytes = try Self.append(got.file, to: handle, from: got.whole ? 0 : at)
                at = got.whole ? bytes : at + bytes
                total = got.total ?? at
                guard bytes > 0 else { throw MediaFetcher.Failure(description: "原网站给的内容是空的", kind: .retryLater) }
                missed = 0
                if let total, total > 0 { heard(Double(at) / Double(total)) }
            } catch let failure as MediaFetcher.Failure {
                missed += 1
                which += 1
                if missed >= max(urls.count, 2) { throw failure }
            }
        }
    }

    private struct Piece {
        let file: URL
        /// 整个文件多大；回了整份的不用说
        let total: Int64?
        /// 不理会要哪一段、回了整份
        let whole: Bool
    }

    private func part(_ url: URL, from: Int64) async throws -> Piece {
        var request = URLRequest(url: url)
        request.setValue(referer, forHTTPHeaderField: "Referer")
        request.setValue("bytes=\(from)-\(from + piece - 1)", forHTTPHeaderField: "Range")
        let downloaded: URL, response: URLResponse
        do { (downloaded, response) = try await session.download(for: request) } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw MediaFetcher.Failure(description: error.code == .timedOut ? "下载超时" : "无法连接网络", kind: .retryLater)
        }
        // 系统给的临时文件随时可能被清掉：先挪到自己的名字下
        let mine = Scratch.path("视频一段")
        try FileManager.default.moveItem(at: downloaded, to: mine)
        let answer = response as? HTTPURLResponse
        let status = answer?.statusCode ?? 0
        guard status == 200 || status == 206 else {
            try? FileManager.default.removeItem(at: mine)
            throw MediaFetcher.Failure(description: "下载时原网站出错（\(status)）", kind: status == 429 || status >= 500 ? .retryLater : .failed)
        }
        guard status == 206 else { return Piece(file: mine, total: nil, whole: true) }
        guard let total = answer?.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap({ Int64($0) }) else {
            // 不知道一共多大就不知道下没下完，不拿半截当整份
            try? FileManager.default.removeItem(at: mine)
            throw MediaFetcher.Failure(description: "原网站没说视频有多大")
        }
        return Piece(file: mine, total: total, whole: false)
    }

    /// 接在 from 后面写，回写了多少字节；一小块一小块搬，不整段读进内存
    private static func append(_ file: URL, to handle: FileHandle, from: Int64) throws -> Int64 {
        let source = try FileHandle(forReadingFrom: file)
        defer { try? source.close() }
        try handle.truncate(atOffset: UInt64(from))
        try handle.seek(toOffset: UInt64(from))
        var bytes: Int64 = 0
        while let data = try source.read(upToCount: 1 << 20), !data.isEmpty {
            try handle.write(contentsOf: data)
            bytes += Int64(data.count)
        }
        return bytes
    }
}
