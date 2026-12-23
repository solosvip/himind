import AppKit

// 实验用：在主窗口正后面垫一张彩色测试图（渐变色块 + 大字），比底板透多少时看得出差别。
// 用户真实的桌面、别的窗口多半是白的，几档底板透出来都差不多；有了它，透得多的能看清字，透得少的只剩一团颜色。

@MainActor
final class Backdrop {
    private var window: NSWindow?

    func show(behind main: NSWindow) {
        let w = window ?? make()
        w.setFrame(main.frame.insetBy(dx: -80, dy: -80), display: true)
        w.order(.below, relativeTo: main.windowNumber)
        window = w
    }

    func hide() { window?.orderOut(nil) }
    var isShown: Bool { window?.isVisible ?? false }

    private func make() -> NSWindow {
        let w = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.contentView = Pattern()
        return w
    }
}

/// 几团颜色（和新原型的「粉蓝绿」桌面同一套色）+ 一行行深色大字
private final class Pattern: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor(srgbRed: 0.90, green: 0.90, blue: 0.93, alpha: 1).setFill()
        bounds.fill()
        let blobs: [(CGFloat, CGFloat, CGFloat, NSColor)] = [
            (0.1, 0.9, 0.55, NSColor(srgbRed: 0.43, green: 0.56, blue: 0.91, alpha: 1)),
            (0.9, 0.8, 0.5, NSColor(srgbRed: 0.63, green: 0.49, blue: 0.88, alpha: 1)),
            (0.3, 0.35, 0.5, NSColor(srgbRed: 0.96, green: 0.55, blue: 0.62, alpha: 1)),
            (0.75, 0.1, 0.55, NSColor(srgbRed: 0.45, green: 0.80, blue: 0.50, alpha: 1)),
        ]
        for (x, y, r, c) in blobs {
            let center = NSPoint(x: bounds.width * x, y: bounds.height * y), radius = max(bounds.width, bounds.height) * r
            NSGradient(starting: c, ending: c.withAlphaComponent(0))?.draw(fromCenter: center, radius: 0, toCenter: center, radius: radius, options: [])
        }
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 64, weight: .heavy), .foregroundColor: NSColor(white: 0.1, alpha: 0.85)]
        var y = bounds.height - 90.0
        while y > -40 {
            ("himind 透明度测试 ABC 汉字 123  " as NSString).draw(at: NSPoint(x: -20 + (y.truncatingRemainder(dividingBy: 180)), y: y), withAttributes: attrs)
            y -= 110
        }
    }
}
