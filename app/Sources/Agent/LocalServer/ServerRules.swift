import Foundation
import Shared

// 一个本机 HTTP 服务（HTTPServer）照什么规矩收发：头一到先拒掉哪些、回话补什么头、收全以后等不等慢的回话、对方断开了停不停。
// 本地接口（17861，插件、窗口、外框用）照 localAPI；共享给本机其他程序的那个服务（17862，docs/adr/0018）另有一套（SharingServer.rules）。
struct ServerRules: Sendable {
    /// 头一到就能答的（拒收、预检）；nil 是接着收正文。maxBodyBytes 是这个服务收多大的正文
    var early: @Sendable (_ head: RequestHead, _ maxBodyBytes: Int) -> Response?
    /// 头还没读全就答的错（头太大、看不懂）怎么写：本地接口照插件认的写法，共享的那个服务写成 OpenAI 那样
    var reject: @Sendable (_ message: String, _ status: Int) -> Response = { message, status in .rejected(message, status: status) }
    /// 回话写出去之前补的头（插件的 CORS）；origin 是请求带的 Origin
    var decorate: @Sendable (_ response: Response, _ origin: String?) -> Response = { response, _ in response }
    /// 正文收全、交出去以后一直等它回话（共享：外来的请求排着可能要很久）；false 是从连上起到点（HTTPServer 的 idle）就断开（本地接口原来就这样）
    var waitsForAnswer = false
    /// waitsForAnswer 是 false 时例外的几个接口（路径）：回话本来就要很久，收全以后照样等。本地接口是翻译那两个（长文要分几回问模型）
    var slowPaths: Set<String> = []
    /// 交出去以后对方断开了：取消还在做的那一件（外来的不要了，排着的不再算）
    var cancelsOnHangUp = false

    /// 收全交出去的这个请求，到点了还等不等它回话
    func waits(for path: String) -> Bool { waitsForAnswer || slowPaths.contains(path) }

    /// 本地接口：只收发给本机名字的；网页发来的（带 Origin、又不是插件）拒收；插件的预检直接答；长度写错、没写、太大的拒收。
    /// maxBodyBytes 是 HTTPServer 收的上限（正式的是 maxPageBytes）：交网页原版、源代码的照它，别的再压到 PluginProtocol.maxBodyBytes
    static let localAPI = ServerRules(early: { head, maxBodyBytes in
        guard HTTPServer.isLocalName(head.headers["host"]) else { return .rejected("himind 只收发给本机（127.0.0.1）的请求", status: 403) }
        if let origin = head.headers["origin"], !isPlugin(origin) {
            return .rejected("himind 只收浏览器插件和本机程序发来的请求", status: 403)
        }
        if head.method == "OPTIONS" { return Response(status: 204) }
        switch head.length {
        case .invalid: return .rejected("请求写的正文长度不对", status: 400)
        case .none where head.method == "POST": return .rejected("请求没写正文有多长", status: 411)
        case .bytes(let bytes) where PluginProtocol.Path.heavy.contains(head.path) && bytes > maxBodyBytes:
            return .rejected("此网页过大（超过 \(maxBodyBytes >> 20) MB）", status: 413)
        case .bytes(let bytes) where !PluginProtocol.Path.heavy.contains(head.path) && bytes > min(maxBodyBytes, PluginProtocol.maxBodyBytes):
            return .rejected("此内容连同评论过大，himind 无法接收", status: 413)
        default: return nil
        }
    }, decorate: { response, origin in
        // 插件发来的，回话带上允许它读的头
        guard let origin, isPlugin(origin) else { return response }
        var response = response
        response.headers += [("Access-Control-Allow-Origin", origin), ("Vary", "Origin"),
                             ("Access-Control-Allow-Methods", "POST, OPTIONS"), ("Access-Control-Allow-Headers", "Content-Type")]
        return response
    }, slowPaths: TranslateAPI.paths)

    private static func isPlugin(_ origin: String) -> Bool { origin.hasPrefix("chrome-extension://") }
}
