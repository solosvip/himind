import AppKit

/// 像在访达里那样办的两件事（排版样式，公众号这条线第 10 张）：双击打开一个文件（用这台 Mac 上打开这类文件的那个程序）、把一个文件放进废纸篓。
/// 检查换成假的（FakeFinder）：不真去开编辑器，也不往跑检查那台机器的废纸篓里扔东西。
struct FinderActions: Sendable {
    let open: @Sendable (URL) -> Void
    let trash: @Sendable (URL) throws -> Void

    static let system = FinderActions(open: { url in Task { @MainActor in openWithDefault(url) } },
                                      trash: { url in try FileManager.default.trashItem(at: url, resultingItemURL: nil) })

    /// 没有哪个程序认它时用「文本编辑」
    @MainActor
    private static func openWithDefault(_ url: URL) {
        let workspace = NSWorkspace.shared
        let fallback = workspace.urlForApplication(withBundleIdentifier: "com.apple.TextEdit")
        guard let app = workspace.urlForApplication(toOpen: url) ?? fallback else {
            AgentLog.write("打不开 \(url.lastPathComponent)：这台 Mac 上没有能打开它的程序")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        workspace.open([url], withApplicationAt: app, configuration: configuration) { _, error in
            if let error { AgentLog.write("用 \(app.lastPathComponent) 打开 \(url.lastPathComponent) 没成：\(error)") }
        }
    }
}
