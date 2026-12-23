import AppKit
import Testing
@testable import Shell

// 窗口的外圆角是系统照工具栏的样式画的（unified 是 26，不带工具栏是 16，unifiedCompact 是 20），侧栏那块板的圆角照它往里算（待定第 46 张）。
// 换了工具栏的样式、系统升级改了圆角，侧栏就悄悄和窗口不同心：这里问系统现在是多少，和令牌 r-win 对。网页那半（板、灰块照 r-win 往里算）由 web/checks/shellPage.sh 守。
@MainActor
struct WindowCornerTests {
    @Test("窗口的外圆角和令牌 r-win 一样（防：换了工具栏的样式，侧栏的圆角悄悄和窗口不同心）") func corner() throws {
        _ = NSApplication.shared
        let window = MainWindow(web: WebController(root: FileManager.default.temporaryDirectory, forChecks: true), remembersFrame: false)
        defer { window.close() }
        let ask = NSSelectorFromString("_effectiveCornerRadius")
        let method = try #require(class_getInstanceMethod(type(of: window), ask), "系统不再这样回答窗口的圆角：另找一个问法")
        typealias Answer = @convention(c) (AnyObject, Selector) -> CGFloat
        let radius = unsafeBitCast(method_getImplementation(method), to: Answer.self)(window, ask)
        #expect(radius == (try Self.token("r-win")))
    }

    /// 令牌文件里一个像素值
    private static func token(_ name: String) throws -> CGFloat {
        let file = URL(filePath: #filePath).appending(path: "../../../../web/src/styles/tokens.css").standardizedFileURL
        let found = try #require(try String(contentsOf: file, encoding: .utf8).firstMatch(of: try Regex("--\(name): ([0-9.]+)px;", as: (Substring, Substring).self)), "令牌里没有 \(name)")
        return CGFloat(try #require(Double(found.output.1)))
    }
}
