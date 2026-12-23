import Foundation
import Shared
import WebKit

/// 会动的网页在窗口里的来源（网页这条线第 09 张，LiveAddress）：himind-live:// 的一样样都向后台要存下的源代码，后台没存的就是没有。
/// 规定写在每一份的头上（LiveAddress.headers）：网页的程序只用得到这一条收藏里的，连不了网，也要不到资料库和别的收藏。
@MainActor
final class LiveScheme: NSObject, WKURLSchemeHandler {
    private let client: AgentClient?
    private var running: [ObjectIdentifier: Task<Void, Never>] = [:]

    nonisolated init(client: AgentClient?) { self.client = client }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let id = ObjectIdentifier(task)
        running[id] = Task {
            defer { running[id] = nil }
            let address = task.request.url.flatMap(LiveAddress.init(url:))
            let reply = if let client, let address { try? await client.send("GET", address.requestPath) } else { nil as AgentClient.Reply? }
            // 网页已经不要的不能再回，回了会抛异常
            guard !Task.isCancelled else { return }
            guard let address, let url = task.request.url, let reply, reply.status == 200 else { return task.didFailWithError(URLError(.fileDoesNotExist)) }
            let headers = address.headers(type: reply.contentType ?? "application/octet-stream", size: reply.body.count)
            task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!)
            task.didReceive(reply.body)
            task.didFinish()
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
        running.removeValue(forKey: ObjectIdentifier(task))?.cancel()
    }

    enum Step: Equatable {
        case stay
        /// 点了去别的网页的链接：在浏览器里打开原来的网址
        case leave(URL)
        case refuse
    }

    /// 会动的网页要去哪：只许在框里开；点了链接去别处的，换回原来的网址交给浏览器（存的只有这一页）
    nonisolated static func step(to url: URL, from: URL?, mainFrame: Bool, clicked: Bool) -> Step {
        // 点了没存下来的网站的链接（地址没换过）
        if clicked, ["http", "https"].contains(url.scheme) { return .leave(url) }
        guard !mainFrame, let next = LiveAddress(url: url) else { return .refuse }
        guard clicked, let from = from.flatMap(LiveAddress.init(url:)), from.place != next.place else { return .stay }
        return URL(string: "https://" + next.place).map(Step.leave) ?? .refuse
    }
}
