import AppKit
import CoreText

// 原生侧栏的内容：照网页报来的位置（桥.swift），用系统的字体渲染、图标渲染画字、图标、底色块；底下是系统的液态玻璃。
// 悬停、点击在原生这边处理，点了交回网页——网页里藏着的那一行被点一下，地址、列表照原型的逻辑走。

struct SidebarModel: Codable, Sendable {
    struct Rect: Codable, Sendable {
        let x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
        var cg: CGRect { CGRect(x: x, y: y, width: w, height: h) }
    }
    struct Part: Codable, Sendable {
        let t: String                                   // box 底色块 / text 字 / icon 图标 / image 图片
        let frame: Rect
        var svg: String?, color: String?, opacity: CGFloat?
        var src: String?, radius: CGFloat?
        var fill: String?, gradient: String?, ring: String?
        var text: String?, baseline: CGFloat?, clipRight: CGFloat?
        var size: CGFloat?, weight: Int?, tabular: Bool?, ellipsis: Bool?, kern: CGFloat?
    }
    struct Item: Codable, Sendable {
        let id: String, kind: String, frame: Rect, radius: CGFloat
        let hover: String?, click: Bool, title: String
        let parts: [Part]
        let clip: Rect?        // 在能滚的那一段里：只画这个框里露出来的部分
    }
    let panel: Rect          // 网页里侧栏面板在窗口里的位置
    let scope: String?       // open 侧栏开着 / closed 收起
    let peek: String?        // 收起时浮出来：1 浮着 / out 正在收回
    let items: [Item]
}

@MainActor
final class SidebarCanvas: NSView {
    var model: SidebarModel? { didSet { needsDisplay = true } }
    var onClick: ((String) -> Void)?
    var onScroll: ((CGFloat) -> Void)?             // 在侧栏上滚动：交给网页滚它那一段，滚完重新报来位置
    private var hovered: String?
    private var pressed: String?
    private var tinted: [String: NSImage] = [:]       // 图标：SVG + 颜色 → 上好色的图
    private var photos: [String: NSImage] = [:]       // 头像：地址 → 图
    private var loading: Set<String> = []

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }   // 拖不拖窗口自己判断（mouseDown），不让系统按整块一刀切

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    private func clickable(at event: NSEvent) -> SidebarModel.Item? { clickable(atWindowPoint: event.locationInWindow) }
    /// 窗口里这一点（窗口坐标）落在哪个能点的东西上；控制口的「只问不点」也用它
    func clickable(atWindowPoint point: NSPoint) -> SidebarModel.Item? {
        let p = convert(point, from: nil)
        return model?.items.last { $0.click && $0.frame.cg.contains(p) }
    }
    override func mouseMoved(with event: NSEvent) { setHover(clickable(at: event)) }
    override func mouseExited(with event: NSEvent) { setHover(nil) }
    private func setHover(_ item: SidebarModel.Item?) {
        guard item?.id != hovered else { return }
        hovered = item?.id
        toolTip = item?.title.isEmpty == false ? item?.title : nil
        needsDisplay = true
    }
    override func mouseDown(with event: NSEvent) {
        pressed = clickable(at: event)?.id
        // 窗口按钮那一行的空白处：和系统标题栏一样，按住拖窗口（拖窗口.swift）
        if pressed == nil, let window, TitlebarBand.contains(event.locationInWindow, of: window) { TitlebarBand.mouseDown(event, in: window) }
    }
    override func mouseUp(with event: NSEvent) {
        if let id = pressed, clickable(at: event)?.id == id { onClick?(id) }
        pressed = nil
    }
    override func scrollWheel(with event: NSEvent) {
        let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 10   // 触控板给的是点，鼠标滚轮给的是行
        if dy != 0 { onScroll?(-dy) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let model, let ctx = NSGraphicsContext.current?.cgContext else { return }
        for item in model.items {
            // 悬停的浅灰垫在最下面；选中的那行网页自己有底色（选中压过悬停，照原型的样式顺序）
            let selected = item.parts.contains { $0.t == "box" && $0.fill != nil && $0.frame.cg == item.frame.cg }
            if let clip = item.clip { ctx.saveGState(); ctx.clip(to: clip.cg) }
            if item.id == hovered, !selected, let hover = item.hover, let color = CSSColor.parse(hover) {
                color.setFill()
                NSBezierPath(roundedRect: item.frame.cg, xRadius: item.radius, yRadius: item.radius).fill()
            }
            for part in item.parts { draw(part, ctx) }
            if item.clip != nil { ctx.restoreGState() }
        }
    }

    private func draw(_ p: SidebarModel.Part, _ ctx: CGContext) {
        switch p.t {
        case "box": drawBox(p)
        case "text": drawText(p, ctx)
        case "icon": drawIcon(p)
        case "image": drawImage(p)
        default: break
        }
    }

    private func drawBox(_ p: SidebarModel.Part) {
        let r = p.frame.cg, radius = min(p.radius ?? 0, r.width / 2, r.height / 2)
        let path = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
        if let g = p.gradient, case let stops = CSSColor.all(in: g), stops.count >= 2 {
            NSGradient(colors: stops)?.draw(in: path, angle: 90)   // 翻转坐标里 90° 是从上到下，和 CSS 默认的方向一样
        } else if let f = p.fill, let c = CSSColor.parse(f) {
            c.setFill(); path.fill()
        }
        for s in CSSShadow.parse(p.ring ?? "") where s.inset && s.blur == 0 {
            s.color.setFill()
            if s.dx == 0 && s.dy == 0 && s.spread > 0 {          // 一圈细描边
                let ring = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
                ring.append(NSBezierPath(roundedRect: r.insetBy(dx: s.spread, dy: s.spread), xRadius: max(0, radius - s.spread), yRadius: max(0, radius - s.spread)))
                ring.windingRule = .evenOdd
                ring.fill()
            } else if s.dx == 0 && s.dy > 0 && s.spread == 0 {   // 顶上一道发丝线
                NSGraphicsContext.saveGraphicsState(); path.addClip()
                NSRect(x: r.minX, y: r.minY, width: r.width, height: s.dy).fill(using: .sourceOver)
                NSGraphicsContext.restoreGraphicsState()
            }
        }
    }

    private func drawText(_ p: SidebarModel.Part, _ ctx: CGContext) {
        guard let text = p.text, let size = p.size, let baseline = p.baseline else { return }
        let weight = Self.weight(p.weight ?? 400)
        let font = p.tabular == true ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: CSSColor.parse(p.color ?? "") ?? NSColor.labelColor]
        if let k = p.kern, k != 0 { attrs[.kern] = k }
        var line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        let x = p.frame.x
        if p.ellipsis == true, let right = p.clipRight, x + p.frame.w > right + 0.5 {
            let token = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attrs))
            line = CTLineCreateTruncatedLine(line, Double(right - x), .end, token) ?? line
        }
        ctx.saveGState()
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)    // 视图是翻转的（y 朝下），字要再翻回来才是正的
        ctx.textPosition = CGPoint(x: x, y: baseline)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private func drawIcon(_ p: SidebarModel.Part) {
        guard let svg = p.svg else { return }
        let key = svg + "|" + (p.color ?? "")
        if tinted[key] == nil, let mask = NSImage(data: Data(svg.utf8)) {
            let color = CSSColor.parse(p.color ?? "") ?? .labelColor
            tinted[key] = NSImage(size: mask.size, flipped: false) { rect in   // 黑色的 SVG 当蒙版，涂上网页算出来的颜色
                mask.draw(in: rect)
                color.set()
                rect.fill(using: .sourceAtop)
                return true
            }
        }
        tinted[key]?.draw(in: p.frame.cg, from: .zero, operation: .sourceOver, fraction: p.opacity ?? 1, respectFlipped: true, hints: nil)
    }

    private func drawImage(_ p: SidebarModel.Part) {
        guard let src = p.src else { return }
        guard let image = photos[src] else { return load(src) }
        let r = p.frame.cg, radius = min(p.radius ?? 0, r.width / 2)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).addClip()
        image.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
    }

    private func load(_ src: String) {
        guard !loading.contains(src), let url = URL(string: src) else { return }
        loading.insert(src)
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url), let image = NSImage(data: data) else { return }
            self?.photos[src] = image
            self?.needsDisplay = true
        }
    }

    /// CSS 的字重（400、600……）换成系统字体的字重
    static func weight(_ w: Int) -> NSFont.Weight {
        let table: [(Int, NSFont.Weight)] = [(100, .ultraLight), (200, .thin), (300, .light), (400, .regular), (500, .medium),
                                             (600, .semibold), (700, .bold), (800, .heavy), (900, .black)]
        guard let hi = table.firstIndex(where: { $0.0 >= w }) else { return .black }
        if table[hi].0 == w || hi == 0 { return table[hi].1 }
        let (a, b) = (table[hi - 1], table[hi]), f = CGFloat(w - a.0) / CGFloat(b.0 - a.0)   // 650 这种介于两档之间的按比例取
        return NSFont.Weight(a.1.rawValue + (b.1.rawValue - a.1.rawValue) * f)
    }
}

/// 网页算好的颜色（rgb(…)、rgba(…)）换成系统颜色
enum CSSColor {
    static func parse(_ s: String) -> NSColor? { all(in: s).first }

    static func all(in s: String) -> [NSColor] {
        s.matches(of: /rgba?\(([^)]*)\)/).compactMap { m in
            let n = m.1.split(whereSeparator: { ", /".contains($0) }).compactMap { Double($0) }
            guard n.count >= 3 else { return nil }
            return NSColor(srgbRed: n[0] / 255, green: n[1] / 255, blue: n[2] / 255, alpha: n.count > 3 ? n[3] : 1)
        }
    }
}

/// 网页算好的 box-shadow（可能好几层，用逗号隔开）
struct CSSShadow {
    let color: NSColor, dx: CGFloat, dy: CGFloat, blur: CGFloat, spread: CGFloat, inset: Bool

    static func parse(_ s: String) -> [CSSShadow] {
        var layers: [String] = [], depth = 0, cur = ""
        for ch in s {
            if ch == "(" { depth += 1 } else if ch == ")" { depth -= 1 }
            if ch == "," && depth == 0 { layers.append(cur); cur = "" } else { cur.append(ch) }
        }
        layers.append(cur)
        return layers.compactMap { layer in
            guard let color = CSSColor.parse(layer) else { return nil }
            let rest = layer.replacing(/rgba?\([^)]*\)/, with: "")
            let n = rest.matches(of: /-?[\d.]+px/).compactMap { Double($0.output.dropLast(2)) }.map { CGFloat($0) }
            guard n.count >= 2 else { return nil }
            return CSSShadow(color: color, dx: n[0], dy: n[1], blur: n.count > 2 ? n[2] : 0, spread: n.count > 3 ? n[3] : 0, inset: rest.contains("inset"))
        }
    }
}
