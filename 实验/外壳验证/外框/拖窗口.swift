import AppKit

// 窗口最上面那一条（和系统工具栏一样高）：没有按钮的地方按住能拖窗口，双击照系统设置放大或缩进程序坞。
// 系统自己的标题栏会这样做，可这一条被网页和原生侧栏盖住了，鼠标点下去先到它们手里，得自己接上。

@MainActor
enum TitlebarBand {
    /// 这个点（窗口坐标，从左下角算）在不在最上面那一条里
    static func contains(_ pointInWindow: NSPoint, of window: NSWindow) -> Bool {
        pointInWindow.y > window.contentLayoutRect.maxY
    }

    /// 在这一条的空白处按下：双击照「系统设置 › 桌面与程序坞 › 连按窗口标题栏时」，单击就跟着鼠标拖窗口
    static func mouseDown(_ event: NSEvent, in window: NSWindow) {
        guard event.clickCount == 2 else { window.performDrag(with: event); return }
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize": window.performMiniaturize(nil)
        case "None": break
        default: window.performZoom(nil)
        }
    }
}

/// 盖在网页最上面那一条上的透明一层：网页报来的按钮、输入框那些地方让开（点击照常落到网页），其余空白处归窗口
@MainActor
final class DragStrip: NSView {
    var controls: [CGRect] = []   // 网页坐标（从左上角算），由 桥.swift 的 controls() 报来
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }   // 窗口不在最前面时，按住照样能拖
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        return bounds.contains(p) && !controls.contains { $0.contains(p) } ? self : nil
    }
    override func mouseDown(with event: NSEvent) {
        if let window { TitlebarBand.mouseDown(event, in: window) }
    }
}
