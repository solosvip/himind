// 全链路检查给真窗口拍照用（第 1 段第 38 张工单）：swift 窗口编号.swift <进程号>
// 印出这个进程开着的最大那扇普通窗口的编号，给 screencapture -l 用；找不到就什么都不印、退出码 1。
// 只读窗口的编号、层级、大小和属于哪个进程（这几样不用录屏权限），不读窗口里的内容。
import CoreGraphics
import Foundation

guard CommandLine.arguments.count == 2, let pid = Int(CommandLine.arguments[1]) else {
    FileHandle.standardError.write(Data("用法：swift 窗口编号.swift <进程号>\n".utf8))
    exit(2)
}
let windows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
let mine = windows.filter { ($0[kCGWindowOwnerPID as String] as? Int) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }
let area = { (window: [String: Any]) -> Double in
    let bounds = window[kCGWindowBounds as String] as? [String: Double] ?? [:]
    return (bounds["Width"] ?? 0) * (bounds["Height"] ?? 0)
}
guard let biggest = mine.max(by: { area($0) < area($1) }), let number = biggest[kCGWindowNumber as String] as? Int else { exit(1) }
print(number)
