// CoreText 的替身：检查里现造 PDF 要排的字。Linux 上造不了 PDF（CGContext 那一步就没成），这里只让它编得过
import CoreGraphics
import Foundation

public final class CTFont: Sendable {}
public final class CTLine: Sendable {}
public let kCTFontAttributeName: CFString = "NSFont"
public func CTFontCreateWithName(_ name: CFString, _ size: CGFloat, _ matrix: UnsafePointer<CGAffineTransform>?) -> CTFont { CTFont() }
public func CTLineCreateWithAttributedString(_ text: NSAttributedString) -> CTLine { CTLine() }
public func CTLineDraw(_ line: CTLine, _ context: CGContext) {}
