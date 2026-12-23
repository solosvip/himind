import AppKit
import Testing
import WebKit
@testable import Shell

// 玻璃透出（规格「测试决定」：全链路里看玻璃透出效果，第 1 段第 38 张工单）：设置「外观」把纸调透以后，透的地方要露出底板的系统玻璃。
// 透不透由网页画纸时定（全链路检查看真窗口里纸的颜色带不带透明度），这里守外框那三样：
// 窗口本身不是不透明的、最底下垫着跟着桌面走的系统材质、网页自己不铺底色。哪一样丢了，纸调到多透都只看到一块实色。
// 看起来怎样（玻璃糊不糊、颜色对不对）自动测不了：全链路检查在纸调到 80% 时给真窗口拍一张截图留给人看。
@MainActor
struct WindowGlassTests {
    @Test("纸透的地方露出玻璃：窗口不是不透明的，最底下垫着透出桌面的系统材质，网页不铺底色") func glassShowsThrough() throws {
        _ = NSApplication.shared
        let window = MainWindow(web: WebController(root: FileManager.default.temporaryDirectory, forChecks: true), remembersFrame: false)
        defer { window.close() }
        #expect(!window.isOpaque)
        #expect(window.backgroundColor.alphaComponent < 0.05, "窗口的底色几乎全透，不然盖住玻璃")
        let content = try #require(window.contentView)
        let frame = try #require(content.superview)
        let base = try #require(frame.subviews.compactMap { $0 as? NSVisualEffectView }.first, "底板的系统材质还在")
        #expect(base.blendingMode == .behindWindow, "透出的是窗口后面的桌面")
        let below = try #require(frame.subviews.firstIndex(of: base))
        let above = try #require(frame.subviews.firstIndex(of: content))
        #expect(below < above, "系统材质在网页底下")
        #expect(base.frame == frame.bounds, "铺满整扇窗口")
        #expect(window.web.webView.value(forKey: "drawsBackground") as? Bool == false, "网页不铺底色")
        #expect(window.web.webView.underPageBackgroundColor.alphaComponent == 0, "网页滚过头露出的底色也是全透的")
    }
}
