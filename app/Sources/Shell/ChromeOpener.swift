import AppKit

// 用 Chrome 打开（公众号这条线第 09 张）：手机发来、还没存的公众号文章，要在 Chrome 里打开才存得了——himind 的浏览器插件装在 Chrome 里，
// 不管默认浏览器是哪个都用 Chrome。没装 Chrome、打不开时回一句说清楚（网页照它弹提示条）。
enum ChromeOpener {
    static let bundleID = "com.google.Chrome"
    /// Chrome 的扩展程序页：装插件的引导里「打开扩展程序页」（插件跟着himind走第 01 张）
    static let extensionsPage = "chrome://extensions"
    static let missing = "没有找到 Google Chrome。himind 的浏览器插件装在 Chrome 里，请先安装 Chrome 和插件，再在 Chrome 里打开"

    /// 打开了回 nil，打不开回为什么。bundleID 只在检查里换成一个没装的应用编号，看「没装」那一句
    @MainActor static func open(_ url: URL, bundleID: String = Self.bundleID) async -> String? {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return missing }
        do {
            _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
            return nil
        } catch {
            return "Chrome 没能打开这个链接：\(error.localizedDescription)"
        }
    }
}
