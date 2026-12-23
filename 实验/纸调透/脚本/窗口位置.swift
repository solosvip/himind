// 推特这条线第 23 张：swift 窗口位置.swift <进程号>
// 印出这个进程最大那扇普通窗口的「编号 左 上 宽 高」（屏幕坐标，单位是点），给截屏幕上窗口那一块用；找不到就退出码 1。
// 只读窗口的编号、大小和属于哪个进程（不用录屏权限），不读窗口里的内容。
import CoreGraphics
import Foundation

guard CommandLine.arguments.count == 2, let pid = Int(CommandLine.arguments[1]) else {
    FileHandle.standardError.write(Data("用法：swift 窗口位置.swift <进程号>\n".utf8))
    exit(2)
}
let windows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
let mine = windows.filter { ($0[kCGWindowOwnerPID as String] as? Int) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }
let bounds = { (window: [String: Any]) -> [String: Double] in window[kCGWindowBounds as String] as? [String: Double] ?? [:] }
guard let biggest = mine.max(by: { (bounds($0)["Width"] ?? 0) * (bounds($0)["Height"] ?? 0) < (bounds($1)["Width"] ?? 0) * (bounds($1)["Height"] ?? 0) }),
      let number = biggest[kCGWindowNumber as String] as? Int else { exit(1) }
let b = bounds(biggest)
print(number, Int(b["X"] ?? 0), Int(b["Y"] ?? 0), Int(b["Width"] ?? 0), Int(b["Height"] ?? 0))
