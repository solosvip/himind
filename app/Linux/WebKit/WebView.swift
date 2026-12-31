// WebKit 的替身：Linux 上没有苹果的网页引擎。网页一律打不开、拍不了照，用到真网页的检查留在 Mac 上。
@_exported import AppKit
import Foundation
import FoundationNetworking

@MainActor public protocol WKURLSchemeTask: AnyObject {
    var request: URLRequest { get }
    func didReceive(_ response: URLResponse)
    func didReceive(_ data: Data)
    func didFinish()
    func didFailWithError(_ error: any Error)
}

@MainActor public protocol WKURLSchemeHandler: AnyObject {
    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask)
    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask)
}

@MainActor public final class WKWebsiteDataStore { public static func nonPersistent() -> WKWebsiteDataStore { WKWebsiteDataStore() } }
@MainActor public final class WKWebpagePreferences { public var allowsContentJavaScript = true }

@MainActor
public final class WKWebViewConfiguration {
    public var websiteDataStore = WKWebsiteDataStore()
    public var defaultWebpagePreferences: WKWebpagePreferences! = WKWebpagePreferences()
    public init() {}
    public func setURLSchemeHandler(_ handler: (any WKURLSchemeHandler)?, forURLScheme scheme: String) {}
}

@MainActor
public final class WKSnapshotConfiguration {
    public var rect = CGRect.null
    public init() {}
}

@MainActor public final class WKNavigationAction { public let request = URLRequest(url: URL(fileURLWithPath: "/")) }
public enum WKNavigationActionPolicy: Sendable { case cancel, allow }
@MainActor public protocol WKNavigationDelegate: AnyObject {
    func webView(
        _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    )
}

public struct Selector: Sendable { public init(_ name: String) {} }

@MainActor
open class WKWebView: NSView {
    public let isLoading = false
    public weak var navigationDelegate: (any WKNavigationDelegate)?
    public init(frame: CGRect, configuration: WKWebViewConfiguration) { super.init() }
    public func responds(to selector: Selector) -> Bool { false }
    public func setValue(_ value: Any?, forKey key: String) {}
    public func stopLoading() {}
    public func load(_ request: URLRequest) {}
    public func loadFileURL(_ url: URL, allowingReadAccessTo folder: URL) {}
    public func evaluateJavaScript(_ script: String, completionHandler: (@MainActor @Sendable (Any?, (any Error)?) -> Void)? = nil) {
        completionHandler?(nil, NotOnLinux("网页"))
    }
    public func takeSnapshot(with configuration: WKSnapshotConfiguration?, completionHandler: @escaping @MainActor @Sendable (NSImage?, (any Error)?) -> Void) {
        completionHandler(nil, NotOnLinux("网页"))
    }
}
