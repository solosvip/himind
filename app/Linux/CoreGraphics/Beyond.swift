// CoreGraphics 的替身里做不到的两样：问用户多久没碰键鼠（一律「刚碰过」）、造 PDF（一律造不成）
import Foundation

public struct CGEventType: Sendable { public init?(rawValue: UInt32) {} }
public enum CGEventSourceStateID: Sendable { case combinedSessionState }
public enum CGEventSource {
    public static func secondsSinceLastEventType(_ state: CGEventSourceStateID, eventType: CGEventType) -> TimeInterval { 0 }
}

public let kCGPDFContextUserPassword: CFString = "kCGPDFContextUserPassword"
public let kCGPDFContextOwnerPassword: CFString = "kCGPDFContextOwnerPassword"

extension CGContext {
    public convenience init?(_ url: CFURL, mediaBox: UnsafePointer<CGRect>?, _ info: CFDictionary?) { return nil }
    public var textPosition: CGPoint {
        get { .zero }
        set {}
    }
    public func beginPDFPage(_ info: CFDictionary?) {}
    public func endPDFPage() {}
    public func closePDF() {}
}
