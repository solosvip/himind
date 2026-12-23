import AppKit

/// 后台在 himind.app 里、开着 NSApplication（没有程序坞图标，也没有菜单栏图标：待定 33 起用户看不到它、也关不掉它）。
/// 系统会把它也认成「himind」：窗口关着时点程序坞、访达、聚焦搜索里的 himind，或者插件点「打开 himind」（himind://open），
/// 系统以为 himind 已经开着，只把「再打开一次」「打开这个链接」交给后台——后台得自己把窗口开起来，
/// 不然点了没反应（2026-11-19 装 v0.4.102 时撞上：装完窗口没开，点 himind 也打不开）。
@MainActor
final class AgentApp: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowLauncher.open()
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        WindowLauncher.open()
    }
}
