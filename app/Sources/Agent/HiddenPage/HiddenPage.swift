import AppKit
import Shared
import WebKit

/// 看不见的网页（网页这条线第 09、10 张共用）：给存下的网页拍封面、断网试放会动的网页都用它。
/// 窗口放在所有屏幕的左边外面，看不到，不抢前台、不收鼠标；用完要 close。网页卡死了也不等：问一句、拍一张都有个到点。
/// 资料不落盘（nonPersistent）。能不能联网、能不能跑程序由用它的人定：configure 里关 JavaScript、装自己的地址处理。
@MainActor
final class HiddenPage {
    nonisolated static let size = CGSize(width: 1280, height: 900)
    private static let patience: Duration = .seconds(3)

    let view: WKWebView
    private let window: NSWindow

    init(size: CGSize = HiddenPage.size, configure: (WKWebViewConfiguration) -> Void) {
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = .nonPersistent()
        configure(settings)
        view = WKWebView(frame: CGRect(origin: .zero, size: size), configuration: settings)
        // 窗口在屏幕外面，系统本来不给它画：动画停着，拍一张等多久都不回。原来搭两个点在屏幕上，用户铺满的 Chrome 一盖住又停了
        view.keepRenderingWhenCovered()
        let beyond = (NSScreen.screens.map(\.frame.minX).min() ?? 0) - size.width - 100
        window = NSWindow(contentRect: CGRect(x: beyond, y: 0, width: size.width, height: size.height),
                          styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.alphaValue = 0.01
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.contentView = view
        window.orderBack(nil)
    }

    func close() {
        view.stopLoading()
        window.contentView = nil
        window.close()
    }

    /// 问网页一句话，回来的是字；出错、到点没回是 nil
    func ask(_ script: String) async -> String? {
        await soon { done in self.view.evaluateJavaScript(script) { found, _ in done(found as? String) } }
    }

    /// 拍第一屏的一块（nil 是整屏）；没拍成、到点没回是 nil
    func shot(_ part: CGRect? = nil) async -> CGImage? {
        let settings = WKSnapshotConfiguration()
        if let part { settings.rect = part }
        let image: NSImage? = await soon { done in self.view.takeSnapshot(with: settings) { found, _ in done(found) } }
        return image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    private func soon<Found: Sendable>(_ start: (@escaping @MainActor (Found?) -> Void) -> Void) async -> Found? {
        await withCheckedContinuation { (answer: CheckedContinuation<Found?, Never>) in
            var waiting = true
            let done: @MainActor (Found?) -> Void = { found in
                guard waiting else { return }
                waiting = false
                answer.resume(returning: found)
            }
            start(done)
            Task { @MainActor in
                try? await Task.sleep(for: Self.patience)
                done(nil)
            }
        }
    }
}
