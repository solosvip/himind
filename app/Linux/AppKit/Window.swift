// AppKit 的替身：窗口和屏幕。开得出、关得掉，什么也不画
import Foundation

public final class NSImage: Sendable {
    public func cgImage(forProposedRect rect: UnsafeMutablePointer<CGRect>?, context: Any?, hints: [String: Any]?) -> CGImage? { nil }
}

@MainActor
public final class NSScreen {
    public static let screens: [NSScreen] = []
    public let frame = CGRect.zero
}

@MainActor
open class NSView: NSObject {
    override public nonisolated init() { super.init() }
}

@MainActor
public final class NSWindow {
    public enum StyleMask: Sendable { case borderless }
    public enum BackingStoreType: Sendable { case buffered }
    public struct CollectionBehavior: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let canJoinAllSpaces = CollectionBehavior(rawValue: 1), stationary = CollectionBehavior(rawValue: 2)
        public static let ignoresCycle = CollectionBehavior(rawValue: 4)
    }
    public var isReleasedWhenClosed = true, ignoresMouseEvents = false, hasShadow = true
    public var alphaValue = 1.0
    public var collectionBehavior: CollectionBehavior = []
    public var contentView: NSView?
    public init(contentRect: CGRect, styleMask: StyleMask, backing: BackingStoreType, defer: Bool) {}
    public func orderBack(_ sender: Any?) {}
    public func close() {}
}
