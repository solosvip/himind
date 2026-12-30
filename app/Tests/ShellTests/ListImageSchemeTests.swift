import Foundation
import Synchronization
import Testing
import WebKit
@testable import Shell

@MainActor @Suite struct ListImageSchemeTests {
    @Test("滚出列表停止取图后，不再向 WebKit 回调，即使后台稍后回话") func cancelled() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ListImageProtocol.self]
        let scheme = AppScheme(root: URL(filePath: "/tmp/未用的网页"), client: AgentClient(port: 18097, configuration: config))
        let web = WKWebView(frame: .zero)
        let request = SchemeTask()
        scheme.webView(web, start: request)
        for _ in Patience() { guard ListImageProtocol.peak(port: 18097) == 0 else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(ListImageProtocol.peak(port: 18097) == 1)
        scheme.webView(web, stop: request)
        try await Task.sleep(for: .milliseconds(150))
        #expect(request.callbacks == 0, "停止后回调真正的 WKURLSchemeTask 会使 WebKit 抛异常")
    }

    @Test("外框保留图片字节和类型，离线、缺图和坏地址回 404") func forwards() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ListImageProtocol.self]
        let scheme = AppScheme(root: URL(filePath: "/tmp/未用的网页"), client: AgentClient(port: 18098, configuration: config))
        let result = await scheme.resource(for: URL(string: "himind://files/thumb/1/1.webp?v=first")!)
        #expect(result.status == 200 && result.body == ListImageProtocol.bytes)
        #expect(result.headers["Content-Type"] == "image/webp")
        #expect(result.headers["Cache-Control"]?.contains("immutable") == true)
        for value in ["himind://files/thumb/404/1.webp", "himind://files/avatar/x/offline", "himind://files/thumb/1/%2e%2e"] {
            #expect(await scheme.resource(for: URL(string: value)!).status == 404)
        }
    }

    @Test("四十张并发转取，不串成四十次等待") func forty() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ListImageProtocol.self]
        let scheme = AppScheme(root: URL(filePath: "/tmp/未用的网页"), client: AgentClient(port: 18099, configuration: config))
        let start = ContinuousClock.now
        let replies = await withTaskGroup(of: Bool.self, returning: [Bool].self) { group in
            for id in 1...40 {
                group.addTask {
                    let result = await scheme.resource(for: URL(string: "himind://files/thumb/\(id)/1.webp?v=parallel")!)
                    return result.status == 200 && result.body == ListImageProtocol.bytes
                }
            }
            var replies: [Bool] = []
            for await reply in group { replies.append(reply) }
            return replies
        }
        let parts = start.duration(to: .now).components
        let milliseconds = Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
        print("外框并发取 40 张（每张本机替身延迟 50ms）：\(milliseconds) ms")
        #expect(replies.count == 40 && replies.allSatisfy { $0 })
        #expect(ListImageProtocol.peak(port: 18099) >= 2, "至少有两个请求重叠，防串行转发；不靠机器快慢来判断")
    }
}

// 视频按段要（媒体下载第 03 张）：外框把 Range 转给后台，后台回的 206 原样转回去，不读整份；图片不转 Range
@MainActor @Suite struct VideoRangeSchemeTests {
    @Test("视频：Range 转给后台，206 和它写的是哪一段原样回；后台说在文件外面的 416 也照回；图片不带 Range") func forwardsRange() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RangeProtocol.self]
        let scheme = AppScheme(root: URL(filePath: "/tmp/未用的网页"), client: AgentClient(port: 18096, configuration: config))
        let video = URL(string: "himind://files/item/1/2.mp4?v=range")!
        let part = await scheme.resource(for: video, range: "bytes=0-99")
        #expect(part.status == 206 && part.body == Data(repeating: 1, count: 100))
        #expect(part.headers["Content-Range"] == "bytes 0-99/9000000" && part.headers["Accept-Ranges"] == "bytes")
        #expect(part.headers["Content-Type"] == "video/mp4" && part.headers["Content-Length"] == "100")
        let again = ByteRange.slice(part, header: "bytes=0-99")
        #expect(again.status == 206 && again.body == part.body && again.headers == part.headers, "后台切好的不再切")
        #expect(await scheme.resource(for: video, range: "bytes=9000010-").status == 416)
        let whole = await scheme.resource(for: video)
        #expect(whole.status == 200 && whole.body.count == 4096)
        let image = await scheme.resource(for: URL(string: "himind://files/item/1/1.webp?v=range")!, range: "bytes=0-99")
        #expect(image.status == 200 && image.body.count == 4096, "图片不转 Range，外框自己切")
    }

    @Test("电脑上的原文件、提示词的视频：网址里认不出是不是视频，Range 一样转给后台，拿回来的只有那一段（防：几个 G 的视频整份读进内存）") func localFile() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RangeProtocol.self]
        let scheme = AppScheme(root: URL(filePath: "/tmp/未用的网页"), client: AgentClient(port: 18095, configuration: config))
        let original = URL(string: "himind://files/local/7/original")!
        let part = await scheme.resource(for: original, range: "bytes=0-99")
        #expect(part.status == 206 && part.body == Data(repeating: 1, count: 100))
        #expect(part.headers["Content-Range"] == "bytes 0-99/9000000" && part.headers["Content-Type"] == "video/quicktime")
        let whole = await scheme.resource(for: original)
        #expect(whole.status == 200 && whole.body.count == 4096, "没写 Range 的照旧回整份")
        // 提示词的视频（提示词第 02 张）网址里一样认不出；墙上的小图是图片，不转
        #expect(await scheme.resource(for: URL(string: "himind://files/prompt/3/1?v=a1")!, range: "bytes=0-99").status == 206)
        #expect(await scheme.resource(for: URL(string: "himind://files/prompt/3/1.webp?v=a1")!, range: "bytes=0-99").status == 200)
    }
}

/// 假后台：带了 Range 的回那一段（总长 9000000）；没带的回整份 4096 字节
private final class RangeProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard let url = request.url else { return }
        let range = request.value(forHTTPHeaderField: "Range")
        let type = url.path.hasSuffix(".mp4") ? "video/mp4" : url.path.hasSuffix("/original") ? "video/quicktime" : "image/webp"
        let (status, headers, body): (Int, [String: String], Data) = switch range {
        case "bytes=0-99": (206, ["Content-Range": "bytes 0-99/9000000"], Data(repeating: 1, count: 100))
        case .some: (416, ["Content-Range": "bytes */9000000"], Data())
        case nil: (200, [:], Data(repeating: 2, count: 4096))
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: headers.merging(["Content-Type": type, "Cache-Control": "private, max-age=31536000, immutable"]) { $1 })!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

private final class SchemeTask: NSObject, WKURLSchemeTask {
    let request = URLRequest(url: URL(string: "himind://files/thumb/1/1.webp?v=cancelled")!)
    private let count = Mutex(0)
    var callbacks: Int { count.withLock { $0 } }
    func didReceive(_ response: URLResponse) { count.withLock { $0 += 1 } }
    func didReceive(_ data: Data) { count.withLock { $0 += 1 } }
    func didFinish() { count.withLock { $0 += 1 } }
    func didFailWithError(_ error: any Error) { count.withLock { $0 += 1 } }
}

private final class ListImageProtocol: URLProtocol, @unchecked Sendable {
    static let bytes = Data(repeating: 7, count: 32 * 1024)
    private static let counts = Mutex<[Int: (active: Int, peak: Int)]>([:])
    static func peak(port: Int) -> Int { counts.withLock { $0[port]?.peak ?? 0 } }
    private var answering: Task<Void, Never>?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { answering?.cancel() }
    override func startLoading() {
        let port = request.url?.port ?? 0
        Self.counts.withLock {
            var state = $0[port] ?? (active: 0, peak: 0)
            state.active += 1
            state.peak = max(state.peak, state.active)
            $0[port] = state
        }
        nonisolated(unsafe) let loading = self
        answering = Task {
            defer { Self.counts.withLock { $0[port]?.active -= 1 } }
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled, let url = loading.request.url else { return }
            if url.path.contains("offline") {
                loading.client?.urlProtocol(loading, didFailWithError: URLError(.cannotConnectToHost))
                return
            }
            let response = HTTPURLResponse(url: url, statusCode: url.path.contains("/404/") ? 404 : 200, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type": "image/webp", "Cache-Control": "private, max-age=31536000, immutable"])!
            loading.client?.urlProtocol(loading, didReceive: response, cacheStoragePolicy: .notAllowed)
            loading.client?.urlProtocol(loading, didLoad: Self.bytes)
            loading.client?.urlProtocolDidFinishLoading(loading)
        }
    }
}
