import AppKit

// 主窗口：系统窗口 + 网页内容。侧栏有三种做法，同一份网页、同一套侧栏内容，换个启动参数比一比：
//   web     网页自己画（新原型里那个，网页侧栏.swift），原生不画侧栏，侧栏和列表、详情一样画在铺满窗口的纸上。现在的做法
//   system  原生：系统分栏自带的侧栏（NSSplitViewController），玻璃、边距、圆角、窗口按钮的位置都由系统定，对照用
//   glass   原生：自己摆一块液态玻璃（NSGlassEffectView），位置和圆角完全照网页里侧栏面板的位置，对照用
// 网页铺满整个窗口、从侧栏底下穿过（原型的排版逻辑原样不动，侧栏那一栏的位置网页自己留着）。
// 玻璃也有两种（--layers）：
//   web     网页自己画模拟的桌面和玻璃（原型原样），窗口是普通的不透明窗口
//   native  用系统的：底板是透出桌面的窗口底（NSVisualEffectView），侧栏照上面的做法；
//           留着内容板时（--layout board）内容板在网页底下垫一块系统玻璃（网页.swift）；网页只画纸、白块和字

enum SidebarStyle: String { case web, system, glass }
enum GlassLayers: String { case web, native }

/// 坐标从左上角往下算的视图：和网页的坐标一个方向，网页报来的位置直接能用
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class MainWindow: NSWindow {
    let web: WebController
    let canvas = SidebarCanvas()
    let style: SidebarStyle
    let layers: GlassLayers
    private(set) var base: NSView?               // 底板：三层原生玻璃时整个窗口的底（setBase 换材质）
    private(set) var baseKind = "none"
    private(set) var sidebarModel: SidebarModel?
    private var sideHost: NSView?            // 侧栏内容挂在这里：system 是分栏侧栏那一格，glass 是那块玻璃
    private var sideItem: NSSplitViewItem?
    private var glass: NSGlassEffectView?
    let edges = PanelEdges()                  // 两块板子外面的细线（边线.swift），三层原生玻璃时才有
    private(set) var edgesOn = true
    let sideVeil = SideVeil()                 // 照 Craft 给侧边栏玻璃压暗一点（薄层.swift）
    private var baseVeil: BaseVeil?           // 底板是 craft 那种时，盖在弹出框材质上的那层（薄层.swift）
    let sideShadow = SideShadow()             // 后台时侧边栏投在底板上的影子（薄层.swift），在内容上面、细线下面
    private(set) var sideVeilOn = false

    init(webRoot: URL, route: String, sidebarStyle: SidebarStyle, layers: GlassLayers = .web, stageStyle: NSGlassEffectView.Style = .regular,
         baseKind: String = "vev:underWindowBackground") {
        web = WebController(webRoot: webRoot, route: route, nativeLayers: layers == .native, webSidebar: sidebarStyle == .web, stageStyle: stageStyle)
        style = sidebarStyle
        self.layers = layers
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "HiMind"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        minSize = NSSize(width: 520, height: 400)
        switch style {
        case .web: buildWebOnly()
        case .system: buildSystemSidebar()
        case .glass: buildGlassSidebar()
        }
        if layers == .native { buildBase(baseKind) }
        setContentSize(NSSize(width: 1440, height: 900))
        // 放在最清晰（倍数最高）的那块屏上、居中：新窗口默认开在正在用的那块屏，接了两块屏时截图的倍数会时 1 时 2，没法比
        if let screen = NSScreen.screens.max(by: { $0.backingScaleFactor < $1.backingScaleFactor }) {
            let v = screen.visibleFrame
            setFrameOrigin(NSPoint(x: v.midX - frame.width / 2, y: v.midY - frame.height / 2))
        } else {
            center()
        }
        web.onSidebar = { [weak self] model in self?.apply(model) }
        if layers == .native {
            web.onTraffic = { [weak self] p in self?.trafficTarget = p; self?.placeTrafficLights() }
            web.onStage = { [weak self] in self?.refreshEdges() }
            NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: self, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.placeTrafficLights(); self?.refreshEdges() }
            }
            // 侧边栏收起、展开是系统做的动画，框一变就跟着挪线
            if let side = sideItem?.viewController.view ?? glass {
                side.postsFrameChangedNotifications = true
                NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: side, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.refreshEdges() }
                }
            }
        }
        canvas.onClick = { [weak self] id in self?.runInWeb("__himind.click('\(id)')") }
        canvas.onScroll = { [weak self] dy in self?.runInWeb("__himind.scroll(\(dy))") }
    }

    /// 侧栏是网页画的：窗口里只有网页。工具栏照样要：有它窗口外圆角才是 26，和侧栏 18 加离窗口边 8 同心
    private func buildWebOnly() {
        let toolbar = NSToolbar(identifier: "主窗口")
        toolbar.displayMode = .iconOnly
        self.toolbar = toolbar
        toolbarStyle = .unified
        contentViewController = web
    }

    private func buildSystemSidebar() {
        let toolbar = NSToolbar(identifier: "主窗口")   // 有工具栏，窗口按钮才按 macOS 26 的样子放进侧栏顶上
        toolbar.displayMode = .iconOnly
        self.toolbar = toolbar
        toolbarStyle = .unified
        let side = NSViewController()
        let host = FlippedView()
        host.addSubview(canvas)
        side.view = host
        let sideItem = NSSplitViewItem(sidebarWithViewController: side)
        sideItem.minimumThickness = 272   // 原型侧栏面板 272 宽；离窗口边的 8 是系统自己留的，不算在这里面（实测）
        sideItem.maximumThickness = 272
        sideItem.canCollapse = true
        let content = NSSplitViewItem(viewController: web)
        content.automaticallyAdjustsSafeAreaInsets = true   // 内容从侧栏底下穿过去
        let split = NSSplitViewController()
        split.addSplitViewItem(sideItem)
        split.addSplitViewItem(content)
        contentViewController = split
        self.sideItem = sideItem
        sideHost = host
    }

    private func buildGlassSidebar() {
        let root = NSViewController()
        let container = FlippedView()
        root.view = container
        root.addChild(web)
        web.view.frame = container.bounds
        web.view.autoresizingMask = [.width, .height]
        container.addSubview(web.view)
        let glass = NSGlassEffectView()
        glass.cornerRadius = 18   // 原型 --radius-window
        let host = FlippedView()
        host.addSubview(canvas)
        glass.contentView = host
        container.addSubview(glass)
        contentViewController = root
        self.glass = glass
        sideHost = host
    }

    /// 底板：窗口本身透明，最底下垫一层系统材质，放在内容视图后面（窗口框那一层里），侧栏、网页都在它上面
    private func buildBase(_ kind: String) {
        isOpaque = false
        // 底色不能全透明：全透明时系统照窗口里内容的样子画窗口外贴边那圈细线，比 Craft 深一截（白底上差到 24 个色阶）；
        // 带一点点不透明度，系统就照窗口的圆角形状画，和 Craft 一样（实测四边误差 1 个色阶以内）。底板盖在它上面，这 1% 看不出来
        backgroundColor = NSColor(white: 1, alpha: 0.01)
        _ = setBase(kind)
        guard let content = contentView, let frameView = content.superview else { return }
        sideShadow.frame = frameView.bounds
        sideShadow.autoresizingMask = [.width, .height]
        sideShadow.isActive = isKeyWindow
        frameView.addSubview(sideShadow)
        edges.frame = frameView.bounds
        edges.autoresizingMask = [.width, .height]
        // 放在最上层：系统侧边栏外面那 8 点不是底板，是系统盖的一条模糊带（NSBlurryAlleywayView），线放在内容下面会被它糊掉。
        // 线都在板子外面、点击穿过去，压在网页上面也不挡东西
        frameView.addSubview(edges)
    }

    /// 照侧边栏和内容板现在的位置摆两圈细线；侧边栏收起了、或者关了边线，就不画
    func refreshEdges() {
        guard let frameView = edges.superview else { return }
        func rect(_ v: NSView?) -> CGRect? { v.map { frameView.convert($0.convert($0.bounds, to: nil), from: nil) } }
        let sideView: NSView? = style == .system ? (sideItem?.isCollapsed == false ? sideItem?.viewController.view : nil)
                                                 : (glass?.isHidden == false ? glass : nil)
        func local(_ v: NSView?) -> CGRect? { sideShadow.window == nil ? nil : v.map { sideShadow.convert($0.bounds, from: $0) } }
        let stageView = web.stageGlass?.isHidden == false ? web.stageGlass : nil
        sideShadow.place(side: local(sideView), stage: local(stageView), stageRadius: web.stageGlass?.cornerRadius ?? 18)
        edges.update(side: edgesOn ? rect(sideView) : nil, sideRadius: 18,
                     stage: edgesOn && web.stageGlass?.isHidden == false ? rect(web.stageGlass) : nil, stageRadius: web.stageGlass?.cornerRadius ?? 18)
    }

    /// 实验用：内容板整块藏起来（系统玻璃和网页里的纸、白块、字都不画），只看底板和侧边栏，好和 Craft 比底板
    private(set) var stageShown = true
    func setStageShown(_ on: Bool) {
        stageShown = on
        web.stageGlass?.isHidden = !on || flat
        runInWeb("document.documentElement.classList.toggle('himind-no-stage', \(!on))")
        refreshEdges()
    }

    /// 实验用：去掉内容板，列表和详情直接放在底板上（桥.swift 里 .himind-flat 那组样式）。
    /// 内容板那块系统玻璃和外面的细线不要了；底板换成不盖白的弹出框材质，深浅全交给网页铺满窗口的那张纸：
    /// 白纸 35.5% 约等于照 Craft 量的底板（薄层.swift 的 BaseVeil）。打开时先换成白纸 60%，关掉换回原来的底板
    private(set) var flat = false
    private var baseBeforeFlat: String?
    func setFlat(_ on: Bool) {
        guard on != flat else { return }
        flat = on
        web.stageGlass?.isHidden = !stageShown || on
        if on {
            baseBeforeFlat = baseKind
            _ = setBase("vev:popover")
            runInWeb("PAPER.setAlpha('白', 60); PAPER.choose('白')")
        } else {
            _ = setBase(baseBeforeFlat ?? "craft")
        }
        runInWeb("document.documentElement.classList.toggle('himind-flat', \(on))")
        refreshEdges()
    }

    func setEdges(_ on: Bool) { edgesOn = on; refreshEdges() }

    static let materials: [String: NSVisualEffectView.Material] = [
        "underWindowBackground": .underWindowBackground, "windowBackground": .windowBackground, "sidebar": .sidebar,
        "hudWindow": .hudWindow, "fullScreenUI": .fullScreenUI, "popover": .popover, "menu": .menu, "sheet": .sheet,
        "headerView": .headerView, "titlebar": .titlebar, "contentBackground": .contentBackground, "underPageBackground": .underPageBackground,
    ]

    /// 底板换一种（实验里比哪种透得出窗口后面）：vev:材质名（老的毛玻璃材质，透出窗口后面的东西，后面可以跟 :0.38 再盖一层 38% 的白）、
    /// glass / glass-clear（液态玻璃的两种，后面可以跟 :0.3 加三成白色染色，越大越实）、none（什么都不垫，窗口后面原样露出来）。
    /// craft：照 Craft——弹出框材质，上面盖 BaseVeil（薄层.swift，前台后台盖的不一样）
    func setBase(_ kind: String) -> Bool {
        guard let content = contentView, let frameView = content.superview else { return false }
        let view: NSView?
        baseVeil = nil
        if kind == "craft" {
            let v = NSVisualEffectView()
            v.material = .popover
            v.blendingMode = .behindWindow
            v.state = .followsWindowActiveState
            let veil = BaseVeil(frame: v.bounds)
            veil.autoresizingMask = [.width, .height]
            veil.isActive = isKeyWindow
            v.addSubview(veil)
            baseVeil = veil
            view = v
        } else if kind.hasPrefix("vev:") {
            let parts = kind.dropFirst(4).split(separator: ":")
            guard let name = parts.first, let m = Self.materials[String(name)] else { return false }
            let v = NSVisualEffectView()
            v.material = m
            v.blendingMode = .behindWindow
            v.state = .followsWindowActiveState
            if parts.count > 1, let a = Double(parts[1]) {
                let white = NSView(frame: v.bounds)
                white.wantsLayer = true
                white.layer?.backgroundColor = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: a).cgColor
                white.autoresizingMask = [.width, .height]
                v.addSubview(white)
            }
            view = v
        } else if case let parts = kind.split(separator: ":"), ["glass", "glass-clear"].contains(String(parts[0])) {
            let g = NSGlassEffectView()
            g.style = parts[0] == "glass" ? .regular : .clear
            if parts.count > 1, let a = Double(parts[1]) { g.tintColor = NSColor.white.withAlphaComponent(a) }
            g.cornerRadius = 26   // 和窗口外圆角一样（实测 macOS 26 带工具栏的窗口约 26 点）
            view = g
        } else if kind == "none" {
            view = nil
        } else {
            return false
        }
        base?.removeFromSuperview()
        if let view {
            view.frame = frameView.bounds
            view.autoresizingMask = [.width, .height]
            frameView.addSubview(view, positioned: .below, relativeTo: content)
        }
        base = view
        baseKind = kind
        return true
    }

    /// 原生侧边栏玻璃加白色染色（实验里和底板一起比深浅），nil 去掉染色。glass 做法染自己那块玻璃；
    /// system 做法的玻璃是系统画的：在窗口里找盖着侧栏那一格的系统液态玻璃去染，一块都没找到返回 false。侧栏是网页画的没有玻璃，返回 false
    func setSideTint(_ alpha: Double?) -> Bool {
        let color = alpha.map { NSColor.white.withAlphaComponent($0) }
        if let glass { glass.tintColor = color; return true }
        guard let host = sideHost else { return false }
        let side = host.convert(host.bounds, to: nil)
        let found = glassViews().compactMap { $0 as? NSGlassEffectView }
            .filter { $0 !== base && $0 !== web.stageGlass && $0.convert($0.bounds, to: nil).intersects(side) }
        found.forEach { $0.tintColor = color }
        return !found.isEmpty
    }

    /// 侧边栏玻璃上照 Craft 压暗一点（薄层.swift）开 / 关：铺满侧边栏那一格、垫在侧边栏内容最底下
    func setSideVeil(_ on: Bool) -> Bool {
        guard let host = sideHost else { return false }
        sideVeilOn = on
        if on {
            sideVeil.frame = host.bounds
            sideVeil.autoresizingMask = [.width, .height]
            sideVeil.isActive = isKeyWindow
            host.addSubview(sideVeil, positioned: .below, relativeTo: nil)
        } else {
            sideVeil.removeFromSuperview()
        }
        return true
    }

    /// 自己摆的那块侧边栏玻璃（--sidebar glass）换「普通」还是「透明」款；系统分栏的侧边栏换不了，返回 false
    func setSideGlassStyle(clear: Bool) -> Bool {
        guard let glass else { return false }
        glass.style = clear ? .clear : .regular
        return true
    }

    /// 窗口里所有玻璃一类的视图（液态玻璃、老的毛玻璃，和类名里带 Glass 的系统私有视图），量尺寸时列出来看系统侧栏是哪一种
    func glassViews() -> [NSView] {
        guard let root = contentView?.superview else { return [] }
        var out: [NSView] = [], stack = [root]
        while let v = stack.popLast() {
            if v is NSGlassEffectView || v is NSVisualEffectView || String(describing: type(of: v)).contains("Glass") { out.append(v) }
            stack.append(contentsOf: v.subviews)
        }
        return out
    }

    // 窗口在不在前台告诉网页：网页里跟着变的（DESIGN.md「窗口在后台」那一组）和系统玻璃一起变
    override func becomeKey() { super.becomeKey(); runInWeb("__himind.setActive(true)"); setLookActive(true); placeTrafficLights() }
    override func resignKey() { super.resignKey(); runInWeb("__himind.setActive(false)"); setLookActive(false); placeTrafficLights() }
    /// 照 Craft 盖的那几层跟着前台后台换（系统材质和玻璃自己会变）
    private func setLookActive(_ on: Bool) { sideVeil.isActive = on; baseVeil?.isActive = on; sideShadow.isActive = on }

    /// 系统的红绿灯挪到新原型画的位置（第一颗的圆心，网页坐标、从窗口左上角算），间距照系统的。
    /// 系统默认把它们放在 52 高的标题栏正中（圆心离顶 26），新原型和工具栏按钮对齐在离顶 42 那一行；系统重新排标题栏时会挪回去，所以变大小、换前后台时再摆一次
    private var trafficTarget: CGPoint?
    private var trafficStep: CGFloat?
    func placeTrafficLights() {
        guard let target = trafficTarget, let close = standardWindowButton(.closeButton),
              let mini = standardWindowButton(.miniaturizeButton), let zoom = standardWindowButton(.zoomButton) else { return }
        if trafficStep == nil { trafficStep = mini.frame.minX - close.frame.minX }
        let step = trafficStep ?? 23
        for (i, button) in [close, mini, zoom].enumerated() {
            guard let sup = button.superview else { continue }
            let center = NSPoint(x: target.x + CGFloat(i) * step, y: frame.height - target.y)   // 窗口坐标从左下角算
            let c = sup.convert(center, from: nil)
            button.setFrameOrigin(NSPoint(x: c.x - button.frame.width / 2, y: c.y - button.frame.height / 2))
        }
    }

    /// 网页报来侧栏的样子：照着摆好位置、重画；收起和浮出跟着网页走
    private func apply(_ model: SidebarModel) {
        sidebarModel = model
        canvas.model = model
        let closed = model.scope == "closed" && model.peek == nil
        switch style {
        case .web: return   // 网页自己画，不会报过来
        case .glass:
            guard let glass else { return }
            glass.frame = model.panel.cg   // 容器和网页都从窗口左上角算，网页的坐标就是窗口的坐标
            glass.isHidden = closed
            canvas.frame = NSRect(origin: .zero, size: model.panel.cg.size)
        case .system:
            if let sideItem, sideItem.isCollapsed != closed { sideItem.animator().isCollapsed = closed }
            placeCanvasOverPanel(model)
        }
        refreshEdges()
    }

    /// system 做法里侧栏那一格的位置是系统定的：把网页里面板的位置换算到那一格里，字和图标才落在同一个地方
    private func placeCanvasOverPanel(_ model: SidebarModel) {
        guard let host = sideHost else { return }
        let w = web.webView.convert(web.webView.bounds, to: nil)
        let topLeft = NSPoint(x: w.minX + model.panel.x, y: w.maxY - model.panel.y)
        canvas.frame = NSRect(origin: host.convert(topLeft, from: nil), size: model.panel.cg.size)
    }

    func runInWeb(_ code: String) {
        Task { _ = try? await web.run(code) }
    }

    @objc func toggleSidebarFromMenu(_ sender: Any?) { runInWeb("SH.toggleScope()") }
    @objc func pickBase(_ sender: NSMenuItem) { if let kind = sender.representedObject as? String { _ = setBase(kind) } }
    @objc func toggleEdges(_ sender: Any?) { setEdges(!edgesOn) }
    @objc func pickSideTint(_ sender: NSMenuItem) { _ = setSideTint((sender.representedObject as? String).flatMap(Double.init)) }
    @objc func toggleSideVeil(_ sender: Any?) { _ = setSideVeil(!sideVeilOn) }
    @objc func toggleStage(_ sender: Any?) { setStageShown(!stageShown) }
    let backdrop = Backdrop()
    @objc func toggleBackdrop(_ sender: Any?) { if backdrop.isShown { backdrop.hide() } else { backdrop.show(behind: self) } }
    @objc func toggleFlat(_ sender: Any?) { setFlat(!flat) }
    /// 换纸的颜色，不透明度照现在这张纸的带过去（纸.js 每种纸各记各的，换颜色会跳回那种纸自己的默认值，对照时不方便）
    @objc func pickPaper(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        runInWeb("PAPER.setAlpha('\(name)', PAPER.alpha(PAPER.current)); PAPER.choose('\(name)')")
    }
    @objc func pickPaperAlpha(_ sender: NSMenuItem) {
        guard let a = sender.representedObject as? String else { return }
        runInWeb("PAPER.setAlpha(PAPER.current, \(a))")
    }
    /// 纸上灰色小字（时间、条数、说明）的深浅：换令牌 --c-text-2-glass，详情和去掉内容板后的列表都用它
    @objc func pickTextTone(_ sender: NSMenuItem) {
        guard let c = sender.representedObject as? String else { return }
        runInWeb("document.documentElement.style.setProperty('--c-text-2-glass', '\(c)')")
    }

    // MARK: 给测试量尺寸（控制口.swift）

    /// 一个视图在窗口里的位置，从窗口左上角算（和网页、截图的方向一样）
    func topLeftRect(of view: NSView) -> [String: CGFloat] {
        let r = view.convert(view.bounds, to: nil), h = contentView?.bounds.height ?? frame.height
        return ["x": r.minX, "y": h - r.maxY, "w": r.width, "h": r.height]
    }

    func geometry() -> [String: Any] {
        var out: [String: Any] = ["style": style.rawValue, "window": ["w": frame.width, "h": frame.height],
                                  "titlebarHeight": frame.height - contentLayoutRect.height,
                                  "webView": topLeftRect(of: web.webView), "canvas": topLeftRect(of: canvas),
                                  "backingScale": backingScaleFactor]
        if let host = sideHost { out["sideHost"] = topLeftRect(of: host) }
        if let glass { out["glass"] = topLeftRect(of: glass) }
        if let stage = web.stageGlass { out["stageGlass"] = topLeftRect(of: stage) }
        out["layers"] = layers.rawValue
        out["base"] = baseKind
        out["isKey"] = isKeyWindow
        out["edges"] = edgesOn
        out["sideVeil"] = sideVeilOn
        out["stageShown"] = stageShown
        out["flat"] = flat
        out["glassViews"] = glassViews().map { v -> [String: Any] in
            var row: [String: Any] = ["class": String(describing: type(of: v)), "rect": topLeftRect(of: v)]
            if let g = v as? NSGlassEffectView { row["tint"] = g.tintColor.map { String(format: "%.2f", $0.alphaComponent) } ?? "无" }
            return row
        }
        if let sideItem { out["sideItemView"] = topLeftRect(of: sideItem.viewController.view); out["sideCollapsed"] = sideItem.isCollapsed }
        let s = web.webView.safeAreaInsets
        out["webSafeArea"] = ["top": s.top, "left": s.left, "bottom": s.bottom, "right": s.right]
        let buttons: [(String, NSWindow.ButtonType)] = [("close", .closeButton), ("mini", .miniaturizeButton), ("zoom", .zoomButton)]
        out["trafficLights"] = Dictionary(uniqueKeysWithValues: buttons.compactMap { name, type in standardWindowButton(type).map { (name, topLeftRect(of: $0)) } })
        return out
    }
}
