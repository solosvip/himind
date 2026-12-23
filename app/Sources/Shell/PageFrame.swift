import Foundation
import WebKit

/// 公众号原版框里 himind 自己跑的一小段（公众号这条线第 03 张）：网页那边 original-page 模块的 lib/frame.ts，单独打包成 page-frame.js。
/// 放进窗口里的每个框，在和原版隔开的环境（WKContentWorld）里跑：原版自带的规定不许原版跑程序，管不到这一段；
/// 它自己只在装原版的框里动（窗口自己的网页、PDF 的框都不碰），只经 postMessage 跟外面的网页说话。
/// 外框的桥只在窗口自己的网页那个环境里（WebController），这个环境里没有，原版和这一段都碰不到外框。
@MainActor
enum PageFrame {
    static let file = "page-frame.js"
    static let world = WKContentWorld.world(name: "himind-page")

    /// 网页里没有这个文件（还没打包）时是 nil：原版照样显示，只是框不跟着原版变高、小部件不缩
    static func script(root: URL) -> WKUserScript? {
        guard let source = try? String(contentsOf: root.appending(path: file), encoding: .utf8) else { return nil }
        return WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: false, in: world)
    }
}
