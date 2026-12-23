// GitHub 的 Mac 屏幕只有 1024×768，放不下检查版 1280×800 的窗口，系统会把窗口压小，排法跟着变。开跑前把那台机器的屏幕调大一档。
// 只在 GitHub 的机器上跑：别处一进来就退，谁的显示设置都不会被它改到。写法照 hiCanvas 的 cloud-screen.swift。
import CoreGraphics
import Foundation

func stop(_ why: String, _ code: Int32) -> Never {
    FileHandle.standardError.write(Data("\(why)\n".utf8))
    exit(code)
}

guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" else {
    stop("只在 GitHub 的机器上改屏幕大小，这台电脑的显示设置不动。", 2)
}

let display = CGMainDisplayID()
let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
let modes = ((CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode]) ?? []).filter { $0.isUsableForDesktopGUI() }
let sizes = Set(modes.map { "\($0.width)×\($0.height)" }).sorted()
print("屏幕现在 \(CGDisplayPixelsWide(display))×\(CGDisplayPixelsHigh(display))，能选：\(sizes.joined(separator: " "))")

// 一个点就是一个像素；挑放得下窗口、上面留得出菜单栏的最小一档
let fitting = modes.filter { $0.width == $0.pixelWidth && $0.width >= 1440 && $0.height >= 900 }
guard let mode = fitting.min(by: { $0.width * $0.height < $1.width * $1.height }) else {
    stop("没有放得下 1280×800 窗口的屏幕大小。", 1)
}

var change: CGDisplayConfigRef?
guard CGBeginDisplayConfiguration(&change) == .success else { stop("开不了显示设置。", 1) }
CGConfigureDisplayWithDisplayMode(change, display, mode, nil)
// 这次登录期间都算数：这个程序退了也不变回去
guard CGCompleteDisplayConfiguration(change, .forSession) == .success else { stop("屏幕大小没改成。", 1) }
print("屏幕改成 \(CGDisplayPixelsWide(display))×\(CGDisplayPixelsHigh(display))")
