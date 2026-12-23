import AppKit

// 侧边栏和内容板外面那一圈细线（照 Craft：贴着板子外侧 1 点，半透明的黑，颜色跟着底板走，窗口在前台后台都一样深）。
// 画在窗口最上层（窗口.swift 的 buildBase 里说了为什么）：线在板子外侧，不和玻璃重叠，点击穿过去。

@MainActor
final class PanelEdges: NSView {
    static let sideAlpha: CGFloat = 0.07    // 侧边栏的线深一些：Craft 代码里是「标签色（浅色时是黑）× 0.07」，实测 0.073～0.076
    static let stageAlpha: CGFloat = 0.04   // 内容板的线很浅：Craft 实测四边 0.035～0.048
    private let side = EdgeLine(alpha: PanelEdges.sideAlpha)
    private let stage = EdgeLine(alpha: PanelEdges.stageAlpha)

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(side)
        addSubview(stage)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }   // 只是画线，点击穿过去

    /// 两块板子在这个视图里的位置（nil 是这块现在没有，比如侧边栏收起来了）和圆角
    func update(side sideRect: CGRect?, sideRadius: CGFloat, stage stageRect: CGRect?, stageRadius: CGFloat) {
        side.place(around: sideRect, radius: sideRadius)
        stage.place(around: stageRect, radius: stageRadius)
    }
}

/// 一圈 1 点宽的线，整圈落在板子外面：视图比板子四周各大 1 点，线画在视图里边沿，圆角也大 1 点，内沿正好和板子的圆角对上
private final class EdgeLine: NSView {
    init(alpha: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.black.withAlphaComponent(alpha).cgColor
        layer?.cornerCurve = .continuous
    }
    required init?(coder: NSCoder) { fatalError() }

    func place(around rect: CGRect?, radius: CGFloat) {
        guard let rect else { isHidden = true; return }
        isHidden = false
        frame = rect.insetBy(dx: -1, dy: -1)
        layer?.cornerRadius = radius + 1
    }
}
