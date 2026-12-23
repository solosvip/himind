import AppKit

/// 从后台把 himind 的窗口开起来（点了程序坞或访达里的 himind、插件里点了「打开 himind」，系统交到后台时，见 AgentApp）。
/// 窗口开着就叫到前面；没开着就让系统另开一个 himind（外框）——直接 openApplication 不行：系统看后台在跑、当 himind 已经开着，只把后台叫到前面。
/// 外框最后一个窗口关了就退出，所以「外框在跑」就是「窗口开着」。
enum WindowLauncher {
    /// 外框的程序名（Contents/MacOS/Shell）
    static let shell = "Shell"

    @MainActor
    static func open(bundle: URL = Bundle.main.bundleURL, identifier: String? = Bundle.main.bundleIdentifier) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier ?? "")
        if let window = running.first(where: { isShell($0.executableURL) && !$0.isTerminated }) {
            window.activate()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: bundle, configuration: configuration) { _, error in
            if let error { AgentLog.write("窗口没打开：\(error)") }
        }
    }

    /// 这个程序是不是外框（后台、restic 也在同一个 himind.app 里）
    static func isShell(_ executable: URL?) -> Bool {
        executable?.lastPathComponent == shell
    }
}
