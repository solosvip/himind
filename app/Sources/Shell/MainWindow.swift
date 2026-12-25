import AppKit

// 主窗口（docs/adr/0009）：系统的窗口和红绿灯，最底下一层系统玻璃（底板），上面铺满网页。
// 网页从窗口最上面开始铺（全尺寸内容），最上面那一条的空白处由 DragStrip 接着拖窗口。
@MainActor
final class MainWindow: NSWindow {
    let web: WebController
    /// 窗口到前台、到后台（网页里跟着变的那一组令牌，DESIGN.md「窗口在后台」）
    var onActive: ((Bool) -> Void)?
    private let base = NSVisualEffectView()
    private var trafficTarget: CGPoint?
    private var trafficStep: CGFloat?

    /// remembersFrame：关了再开还在原来的位置、原来的大小（检查用的不记，每次都是一样大的新窗口）
    init(web: WebController, remembersFrame: Bool = true) {
        self.web = web
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "himind"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        minSize = NSSize(width: 520, height: 400)
        // 有工具栏，窗口外圆角才是 macOS 26 的 26 点，和侧栏离窗口边 8、自己圆角 18 同心
        let toolbar = NSToolbar(identifier: "主窗口")
        toolbar.displayMode = .iconOnly
        self.toolbar = toolbar
        toolbarStyle = .unified
        contentViewController = web
        buildBase()
        setContentSize(NSSize(width: 1280, height: 800))
        center()
        if remembersFrame { setFrameAutosaveName("himind 主窗口") }
        NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: self, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.placeTrafficLights() }
        }
    }

    /// 底板：窗口本身透明，最底下垫一层透出桌面的系统材质，网页在它上面。
    /// 用实验里「去掉内容板」那一版的弹出框材质；纸默认是不透的白，只有往回拉纸的不透明度才看得见它，到时再校（第 23 张票）
    private func buildBase() {
        isOpaque = false
        // 底色不能全透明：全透明时系统照窗口里内容的样子画窗口外那圈细线，比照窗口圆角画的深一截（实验里量过）
        backgroundColor = NSColor(white: 1, alpha: 0.01)   // 样式例外：上一行说的，看不见的底，不是界面上的颜色
        base.material = .popover
        base.blendingMode = .behindWindow
        base.state = .followsWindowActiveState
        guard let content = contentView, let frameView = content.superview else { return }
        base.frame = frameView.bounds
        base.autoresizingMask = [.width, .height]
        frameView.addSubview(base, positioned: .below, relativeTo: content)
    }

    override func becomeKey() {
        super.becomeKey()
        onActive?(true)
        placeTrafficLights()
    }

    override func resignKey() {
        super.resignKey()
        onActive?(false)
        placeTrafficLights()
    }

    /// 网页说红绿灯第一颗的圆心在哪（网页坐标、从窗口左上角算）：系统的红绿灯挪过去，间距照系统的。
    /// 系统重新排标题栏时会挪回去，所以变大小、换前后台时再摆一次
    func placeTrafficLights(at target: CGPoint) {
        trafficTarget = target
        placeTrafficLights()
    }

    private func placeTrafficLights() {
        guard let target = trafficTarget, let close = standardWindowButton(.closeButton),
              let mini = standardWindowButton(.miniaturizeButton), let zoom = standardWindowButton(.zoomButton) else { return }
        if trafficStep == nil { trafficStep = mini.frame.minX - close.frame.minX }
        let step = trafficStep ?? 23
        for (index, button) in [close, mini, zoom].enumerated() {
            guard let parent = button.superview else { continue }
            let center = parent.convert(NSPoint(x: target.x + CGFloat(index) * step, y: frame.height - target.y), from: nil)
            button.setFrameOrigin(NSPoint(x: center.x - button.frame.width / 2, y: center.y - button.frame.height / 2))
        }
    }
}
