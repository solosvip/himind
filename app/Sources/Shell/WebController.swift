import AppKit
import Shared
import WebKit

// 窗口里的网页（docs/adr/0009：侧栏、列表、详情全在这一个网页里）：苹果的网页引擎（WKWebView，和 Safari 同一个）
// 打开应用里带的那份（AppScheme），收发桥上的消息（BridgeMessage）。网页自己铺纸，网页底下是窗口的底板玻璃。
@MainActor
final class WebController: NSViewController, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    let webView: DropWebView
    let dragStrip = DragStrip()
    /// 桥上的消息（红绿灯、拖窗口的地方、菜单栏的样子在这里先接走）
    var onMessage: ((BridgeMessage.Incoming) -> Void)?
    var onTraffic: ((CGPoint) -> Void)?
    /// 菜单栏「显示」那几项现在怎么写、点不点得了
    var onMenu: ((BridgeMessage.MenuState) -> Void)?
    /// 网页重新加载了（崩了重开、刷新）
    var onReload: (() -> Void)?
    private let scheme: AppScheme
    /// 后台在哪个端口：窗口里只许嵌这个端口上的 YouTube 中转页（YouTubeEmbed）；没连后台（看原型、检查）是 nil，不许嵌
    private let agentPort: UInt16?

    /// forChecks：检查用——窗口被挡住也照常画（见 keepRenderingWhenCovered），网页数据只放在内存里、不落盘。
    /// inspectable：Safari 的开发者工具能看这个网页（开发时、检查时；用户平时打开的 himind 不开）
    init(root: URL, client: AgentClient? = nil, forChecks: Bool = false, inspectable: Bool = false) {
        scheme = AppScheme(root: root, client: client)
        agentPort = client?.port
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(scheme, forURLScheme: AppAddress.scheme)
        config.setURLSchemeHandler(LiveScheme(client: client), forURLScheme: LiveAddress.scheme)
        config.preferences.isElementFullscreenEnabled = true  // 视频全屏（网页里的播放器，待定第 26 张）
        config.mediaTypesRequiringUserActionForPlayback = []  // 列表里点了播放，先向后台要地址、再放：那时已不算用户刚点的那一下
        if forChecks {
            config.preferences.inactiveSchedulingPolicy = .none  // 在后台时计时器照常跑
            config.websiteDataStore = .nonPersistent()
        }
        webView = DropWebView(frame: NSRect(x: 0, y: 0, width: 1280, height: 800), configuration: config)
        webView.setValue(false, forKey: "drawsBackground")  // 网页自己不铺底色：纸由网页画，纸透的地方露出底板的玻璃
        webView.underPageBackgroundColor = .clear
        webView.isInspectable = inspectable
        super.init(nibName: nil, bundle: nil)
        config.userContentController.add(WeakHandler(self), name: "himind")
        if let frame = PageFrame.script(root: root) { config.userContentController.addUserScript(frame) }
        webView.navigationDelegate = self
        webView.uiDelegate = self
        if forChecks { webView.keepRenderingWhenCovered() }
    }

    required init?(coder: NSCoder) { fatalError("不从界面文件建") }

    override func loadView() {
        let box = FlippedView()
        webView.autoresizingMask = [.width, .height]
        box.addSubview(webView)
        box.addSubview(dragStrip)
        view = box
    }

    override func viewDidLoad() {
        webView.load(URLRequest(url: AppAddress.page()))
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        webView.frame = view.bounds
        // 和窗口最上面那一条（系统工具栏的高度）一样高；网页从窗口最上面开始铺，坐标直接对得上
        let band = view.window.map { $0.frame.height - $0.contentLayoutRect.height } ?? 0
        dragStrip.frame = NSRect(x: 0, y: 0, width: view.bounds.width, height: band)
    }

    /// 交给网页一条消息。网页还没准备好（没有 __himind）就丢掉：它说 ready 时桥会把现在的样子再说一遍
    func send(_ message: [String: Any]) {
        webView.callAsyncJavaScript("window.__himind && window.__himind.receive(message)", arguments: ["message": message],
                                    in: nil, in: .page, completionHandler: nil)
    }

    /// 在网页里算一个式子（可以是 Promise），结果写成 JSON；undefined 是 nil。只给检查版的 CheckControl 用
    func evaluate(_ expression: String) async throws -> String? {
        do {
            let result = try await webView.callAsyncJavaScript("return JSON.stringify(await (0, eval)(expression))",
                                                               arguments: ["expression": expression], contentWorld: .page)
            return result as? String
        } catch {
            throw ScriptFailure(description: (error as NSError).userInfo["WKJavaScriptExceptionMessage"] as? String ?? error.localizedDescription)
        }
    }

    struct ScriptFailure: Error, CustomStringConvertible {
        let description: String
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let incoming = BridgeMessage.parse(message.body) else { return }
        switch incoming {
        case .controls(let rects): dragStrip.controls = rects
        case .traffic(let point): onTraffic?(point)
        case .menu(let state): onMenu?(state)
        default: onMessage?(incoming)
        }
    }

    /// 窗口里只开应用自己的网页；点了网上的链接用浏览器打开。
    /// 嵌着的框另外只许开 YouTube 的中转页和它里面官方的播放器（视频详情里放 YouTube，YouTubeEmbed）、哔哩哔哩官方的播放器（BiliEmbed）
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        // 会动的网页那一关在最前面：它自己的程序跳去哪都归这里管，himind 自己的界面也不许它开
        let from = action.sourceFrame.request.url
        if url.scheme == LiveAddress.scheme || from?.scheme == LiveAddress.scheme {
            let step = LiveScheme.step(to: url, from: from, mainFrame: action.targetFrame?.isMainFrame ?? false,
                                       clicked: action.navigationType == .linkActivated)
            if case .leave(let site) = step { NSWorkspace.shared.open(site) }
            return step == .stay ? .allow : .cancel
        }
        if url.scheme == AppAddress.scheme { return .allow }
        if let frame = action.targetFrame, !frame.isMainFrame {
            if BiliEmbed.allowsFrame(url) { return .allow }
            if let agentPort, YouTubeEmbed.allowsFrame(url, agentPort: agentPort) { return .allow }
        }
        if ["http", "https"].contains(url.scheme), action.navigationType == .linkActivated { NSWorkspace.shared.open(url) }
        return .cancel
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { onReload?() }

    /// 要开新窗口的（嵌着的 YouTube 播放器里点了标题、YouTube 的标）：网上的用浏览器打开，窗口里不另开
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = action.request.url else { return nil }
        // 会动的网页（LiveScheme）自己的程序也会要开新窗口：人点了链接的才算
        let live = action.sourceFrame.request.url?.scheme == LiveAddress.scheme, clicked = action.navigationType == .linkActivated
        guard !live || clicked else { return nil }
        if ["http", "https"].contains(url.scheme) { NSWorkspace.shared.open(url) }
        if let place = LiveAddress(url: url)?.place, let site = URL(string: "https://" + place) { NSWorkspace.shared.open(site) }
        return nil
    }

    /// 网页的进程崩了（或者内存紧被系统关掉）：重开一次，地址带 ?reopened，网页回到原来那一页（待定第 144 张）。写一行日志，事后看得出重开过
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        FileHandle.standardError.write(Data("himind 网页进程没了，重新打开：\(Date.now.formatted(.iso8601))\n".utf8))
        webView.load(URLRequest(url: AppAddress.reopened()))
    }

    /// 检查用（CheckControl 的「关掉网页进程」，只有检查版认）：把网页进程杀掉，和内存紧时系统关掉它一样，外框收到上面那个通知。
    /// 进程编号用的是 WebKit 没写进文档的 _webProcessIdentifier（2026-12-14 实测拿得到、杀掉后照常收到通知）
    func killContentProcess() {
        guard let pid = (webView.value(forKey: "_webProcessIdentifier") as? NSNumber)?.int32Value, pid > 0 else { return }
        kill(pid, SIGKILL)
    }
}

/// 坐标从左上角往下算的视图：和网页的坐标一个方向，网页报来的位置直接能用
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// WKUserContentController 会一直抓着消息的接收方；隔一层弱引用，窗口关掉时才放得掉
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: (any WKScriptMessageHandler)?
    init(_ target: any WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
