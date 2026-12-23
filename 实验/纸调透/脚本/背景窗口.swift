// 推特这条线第 23 张（纸调透以后的样子）：在 himind 窗口后面垫一张铺满屏幕的背景，好量纸调透以后透出来的样子。
// 编译：swiftc -O -o <输出>/背景 背景窗口.swift；运行：<输出>/背景（从标准输入收命令，一行一条）
//   color 1 1 1        换成纯色（三个 0～1 的数：红 绿 蓝）
//   image <图片路径>    换成一张图，铺满屏幕（按比例裁）
//   quit               关掉
// 不改桌面壁纸、不碰别的程序；不出现在程序坞，要它到前台用 macui fg activate 背景。
import AppKit

final class Backdrop: NSObject, NSApplicationDelegate {
    let window: NSWindow
    let view = NSImageView()

    override init() {
        let frame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1728, height: 1117)
        window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        super.init()
        window.level = .normal
        window.isOpaque = true
        window.hasShadow = false
        window.backgroundColor = .white
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        view.imageScaling = .scaleAxesIndependently
        view.frame = NSRect(origin: .zero, size: frame.size)
        view.autoresizingMask = [.width, .height]
        window.contentView = NSView(frame: NSRect(origin: .zero, size: frame.size))
        window.contentView?.addSubview(view)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window.orderFront(nil)
        print("ready")
        fflush(stdout)
        Thread.detachNewThread { [weak self] in
            while let line = readLine() {
                DispatchQueue.main.async { self?.handle(line) }
            }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    func handle(_ line: String) {
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        switch parts.first {
        case "color":
            let rgb = (parts.count > 1 ? parts[1] : "").split(separator: " ").compactMap { Double($0) }
            guard rgb.count == 3 else { print("color 要三个数"); break }
            view.image = nil
            window.backgroundColor = NSColor(srgbRed: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
            print("ok")
        case "image":
            guard parts.count > 1, let image = NSImage(contentsOfFile: parts[1]) else { print("图片打不开"); break }
            view.image = cropped(image, to: window.frame.size)
            print("ok")
        case "quit":
            NSApp.terminate(nil)
        default:
            print("不认得：\(line)")
        }
        fflush(stdout)
    }

    /// 按比例裁成和屏幕一样的长宽比，铺满不变形
    func cropped(_ image: NSImage, to size: NSSize) -> NSImage {
        let source = image.size
        let scale = max(size.width / source.width, size.height / source.height)
        let crop = NSSize(width: size.width / scale, height: size.height / scale)
        let rect = NSRect(x: (source.width - crop.width) / 2, y: (source.height - crop.height) / 2, width: crop.width, height: crop.height)
        let out = NSImage(size: size)
        out.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: size), from: rect, operation: .copy, fraction: 1)
        out.unlockFocus()
        return out
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = Backdrop()
app.delegate = delegate
app.run()
