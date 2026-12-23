import AppKit

// 窗口最上面那一条（和系统工具栏一样高）：没有按钮的地方按住能拖窗口，双击照系统设置放大或缩进程序坞。
// 系统自己的标题栏会这样做，可这一条被网页盖住了，鼠标点下去先到网页手里，得自己接上（实验/外壳验证/外框/拖窗口.swift）。
@MainActor
final class DragStrip: NSView {
    /// 网页报来的按钮、输入框那些地方（网页坐标，从左上角算）：这些地方让开，点击照常落到网页
    var controls: [CGRect] = []

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }  // 窗口不在最前面时，按住照样能拖

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return bounds.contains(local) && !controls.contains { $0.contains(local) } ? self : nil
    }

    /// 双击照「系统设置 › 桌面与程序坞 › 连按窗口标题栏时」，单击就跟着鼠标拖窗口
    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        guard event.clickCount == 2 else { window.performDrag(with: event); return }
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize": window.performMiniaturize(nil)
        case "None": break
        default: window.performZoom(nil)
        }
    }
}
