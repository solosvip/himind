import Foundation
import WebKit

/// 正文要跑过脚本才有的网页：在看不见的窗口里真打开一回，画完了取上面的字（docs/adr/0032）。
/// 只开公开的网站，跳去本机、局域网的当场拦下；不登录、不留痕迹。
@MainActor
enum WebRender {
    /// 最多等多久；多久看一眼画完没有
    private static let patience: Duration = .seconds(12), pause: Duration = .milliseconds(600)

    /// 没画出来是 nil
    static func page(_ url: URL) async -> WebPageText? {
        let gate = Gate(), page = HiddenPage { _ in }
        page.view.navigationDelegate = gate
        defer { page.close() }
        page.view.load(URLRequest(url: url, timeoutInterval: 20))
        let began = ContinuousClock.now
        var last = ""
        while ContinuousClock.now - began < patience, !Task.isCancelled {
            try? await Task.sleep(for: pause)
            guard let now = await page.ask("document.readyState === 'loading' || !document.body ? '' : document.body.innerText") else { continue }
            // 前后两眼一样，是画完了
            if !now.isEmpty, now == last { break }
            last = now
        }
        guard !last.isEmpty else { return nil }
        return .init(title: await page.ask("document.title") ?? "", text: last)
    }

    private final class Gate: NSObject, WKNavigationDelegate {
        func webView(
            _ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            let url = action.request.url
            decisionHandler(url.map { WebQuotes.isPublic($0) || $0.scheme == "about" } == true ? .allow : .cancel)
        }
    }
}
