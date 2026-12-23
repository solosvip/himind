import AppKit
import WebKit

// 网页内容：原型原样装进 WKWebView（苹果自己的网页引擎，和 Safari 同一个），只在开头注入 桥.swift 的脚本。
// 网页 → 原生：window.webkit.messageHandlers.himind.postMessage({type, body})；原生 → 网页：run(脚本)
// 三层原生玻璃（--layers native）：网页背景透明，内容板那块系统玻璃垫在网页底下、照网页报来的位置摆
// 侧栏是网页画的（--sidebar web）：多注入 网页侧栏.swift 的两段

@MainActor
final class WebController: NSViewController, WKScriptMessageHandler, WKNavigationDelegate {
    let webView: WKWebView
    let dragStrip = DragStrip()   // 网页最上面那一条的空白处拖窗口（拖窗口.swift）
    var onSidebar: ((SidebarModel) -> Void)?
    var onTraffic: ((CGPoint) -> Void)?   // 网页里那组仿的窗口按钮第一颗的圆心（网页坐标）
    var onStage: (() -> Void)?            // 内容板的玻璃挪过位置（外面那圈细线跟着挪）
    private(set) var loaded = false
    private let root: URL, start: URL
    let stageGlass: NSGlassEffectView?   // 内容板的系统玻璃，只有三层原生玻璃时有

    init(webRoot: URL, route: String, nativeLayers: Bool = false, webSidebar: Bool = false, stageStyle: NSGlassEffectView.Style = .regular) {
        let config = WKWebViewConfiguration()
        config.preferences.inactiveSchedulingPolicy = .none   // 窗口在后台、被挡住时动画和计时器照常跑（截图、跑检查要它）
        // 本机的原型文件算同一个来源：不然每个 .js 各算一个来源，脚本里出错只报一句「Script error.」，看不到哪个文件哪一行。
        // 没写进文档的开关；正式版不从本机文件夹直接开网页（会用自己的网址前缀），用不着它
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        // 按加进去的先后在文档一开始跑：侧栏是网页画的这句要在 Bridge.script 前面（网页侧栏.swift）
        let scripts = (webSidebar ? [Bridge.webSidebarFlag] : []) + [Bridge.script]
            + (nativeLayers ? [Bridge.nativeLayers] + (webSidebar ? [Bridge.webSidebar] : []) : [])
        for source in scripts {
            config.userContentController.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1440, height: 900), configuration: config)
        webView.isInspectable = true
        if nativeLayers {
            webView.setValue(false, forKey: "drawsBackground")   // 网页自己不铺底色，透出底下的原生玻璃
            webView.underPageBackgroundColor = .clear
            let glass = NSGlassEffectView()
            glass.style = stageStyle
            stageGlass = glass
        } else {
            stageGlass = nil
        }
        root = webRoot
        var parts = URLComponents(url: webRoot.appending(path: "index.html"), resolvingAgainstBaseURL: false)!
        parts.fragment = route.hasPrefix("#") ? String(route.dropFirst()) : route
        start = parts.url!
        super.init(nibName: nil, bundle: nil)
        config.userContentController.add(WeakHandler(self), name: "himind")
        webView.navigationDelegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let box = FlippedView()
        webView.autoresizingMask = [.width, .height]
        if let stageGlass { box.addSubview(stageGlass) }   // 先放进去的在下面：玻璃垫在网页底下
        box.addSubview(webView)
        box.addSubview(dragStrip)
        view = box
    }
    override func viewDidLoad() { webView.loadFileURL(start, allowingReadAccessTo: root) }
    override func viewDidLayout() {
        super.viewDidLayout()
        webView.frame = view.bounds
        // 和窗口最上面那一条（系统工具栏的高度）一样高；网页从窗口最上面开始铺，坐标直接对得上
        let band = view.window.map { $0.frame.height - $0.contentLayoutRect.height } ?? 0
        dragStrip.frame = NSRect(x: 0, y: 0, width: view.bounds.width, height: band)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        // 网页每次重新加载都当自己「不在前台」：把窗口现在在不在前台再说一遍，不然前台的窗口里网页是后台的样子
        if let window = view.window { Task { _ = try? await run("__himind.setActive(\(window.isKeyWindow))") } }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let msg = message.body as? [String: Any], let type = msg["type"] as? String, let body = msg["body"],
              let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        switch type {
        case "sidebar":
            if let model = try? JSONDecoder().decode(SidebarModel.self, from: data) { onSidebar?(model) }
        case "stage":
            struct Point: Decodable { let x, y: CGFloat }
            struct Stage: Decodable { let x, y, w, h, radius: CGFloat; let traffic: Point? }
            guard let s = try? JSONDecoder().decode(Stage.self, from: data) else { break }
            if let stageGlass {
                stageGlass.frame = CGRect(x: s.x, y: s.y, width: s.w, height: s.h)   // box 是翻转的，和网页一样从左上角算
                stageGlass.cornerRadius = s.radius
                onStage?()
            }
            if let t = s.traffic { onTraffic?(CGPoint(x: t.x, y: t.y)) }
        case "controls":
            struct Rect: Decodable { let x, y, w, h: CGFloat }
            if let rects = try? JSONDecoder().decode([Rect].self, from: data) { dragStrip.controls = rects.map { CGRect(x: $0.x, y: $0.y, width: $0.w, height: $0.h) } }
        default: break
        }
    }

    /// 自动测试用：窗口被别的窗口完全挡住时网页照常排版、跑动画。默认挡住就当「看不见」，动画帧停掉
    /// （inactiveSchedulingPolicy 只管计时器，管不了这个），后台截图和检查会卡住。用的是 WebKit 没写进文档的开关，正式版不用
    func keepRenderingWhenCovered() {
        guard webView.responds(to: Selector(("_setWindowOcclusionDetectionEnabled:"))) else { return }
        webView.setValue(false, forKey: "windowOcclusionDetectionEnabled")   // 按 KVC 的规矩会找到 _setWindowOcclusionDetectionEnabled:
    }

    /// 在网页里跑一段脚本（可以 await），结果按 JSON 文本返回
    func run(_ code: String) async throws -> String {
        let body = "const v = await (0, eval)(code); return JSON.stringify(v === undefined ? null : v);"
        let result = try await webView.callAsyncJavaScript(body, arguments: ["code": code], contentWorld: .page)
        return result as? String ?? "null"
    }
}

/// WKUserContentController 会一直抓着消息的接收方；隔一层弱引用，窗口关掉时控制器才放得掉
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
