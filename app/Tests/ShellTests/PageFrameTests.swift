import Foundation
import Synchronization
import Testing
import WebKit
@testable import Shell

// 公众号原版（公众号这条线第 03 张）：框要的 himind://page/<编号>/原版.html 和原版里的图，外框转给后台；
// 框里 himind 自己那一小段（page-frame.js）放进每个框、在隔开的环境里跑。真窗口里整条走一遍在全链路检查里。
@MainActor @Suite struct PageFrameTests {
    @Test("原版向后台要 /v1/pages/<编号>、照网页回；原版里的图走列表图片那条路；后台没有、写错的地址都是没有")
    func forwards() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PageProtocol.self]
        let scheme = AppScheme(root: URL(filePath: "/tmp/未用的网页"), client: AgentClient(port: 18101, configuration: config))
        let page = await scheme.resource(for: URL(string: "himind://page/1/%E5%8E%9F%E7%89%88.html")!)
        #expect(page.status == 200 && page.body == PageProtocol.page, "防：框里打不开存下来的原版")
        #expect(page.headers["Content-Type"] == "text/html; charset=utf-8" && page.headers["Cache-Control"] == "no-store")
        let image = await scheme.resource(for: URL(string: "himind://page/1/%E5%9B%BE%E7%89%87/3.webp")!)
        #expect(image.status == 200 && image.body == PageProtocol.image && image.headers["Content-Type"] == "image/webp", "防：原版里下好的图显示不出来")
        #expect(await scheme.resource(for: URL(string: "himind://page/2/%E5%8E%9F%E7%89%88.html")!).status == 404)
        let asked = PageProtocol.asked
        for value in ["himind://page/1/%E5%86%85%E5%AE%B9.md", "himind://page/1/%E5%9B%BE%E7%89%87/%2e%2e", "himind://page/1/%E5%8E%9F%E7%89%88.html?x=1"] {
            #expect(await scheme.resource(for: URL(string: value)!).status == 404, "\(value)")
        }
        #expect(PageProtocol.asked == asked, "防：写错的地址也去问后台")
        #expect(asked.contains("/v1/pages/1") && asked.contains("/v1/files/item/1/3.webp"))
    }

    @Test("框里那一小段：网页里有 page-frame.js 就放进每个框、在隔开的环境里跑；没有就不放（原版照样显示）")
    func script() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "himind-page-frame-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(PageFrame.script(root: root) == nil)
        try Data("window.__frame = 1;".utf8).write(to: root.appending(path: PageFrame.file))
        let script = try #require(PageFrame.script(root: root))
        #expect(script.source == "window.__frame = 1;" && !script.isForMainFrameOnly && script.injectionTime == .atDocumentEnd,
                "防：只放进窗口自己的网页，框里没有；放早了原版还没有内容")
        #expect(PageFrame.world != .page, "防：和原版、窗口自己的网页在一个环境里，原版的规定把它也挡了、或者它碰得到外框的桥")
    }
}

/// 后台的替身：原版、原版里的一张图，别的都没有；记下问过哪些路径
private final class PageProtocol: URLProtocol, @unchecked Sendable {
    static let page = Data("<!DOCTYPE html><html><body><div id=\"js_content\">原版</div></body></html>".utf8)
    static let image = Data(repeating: 3, count: 1024)
    private static let log = Mutex<[String]>([])
    static var asked: [String] { log.withLock { $0 } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard let url = request.url else { return }
        Self.log.withLock { $0.append(url.path) }
        let (status, type, body): (Int, String, Data) = switch url.path {
        case "/v1/pages/1": (200, "text/html; charset=utf-8", Self.page)
        case "/v1/files/item/1/3.webp": (200, "image/webp", Self.image)
        default: (404, "application/json", Data(#"{"status":"rejected"}"#.utf8))
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}
