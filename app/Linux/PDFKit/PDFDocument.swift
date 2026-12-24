// PDFKit 的替身：Linux 上打不开 PDF，用到真 PDF 的检查留在 Mac 上
import Foundation

public final class PDFPage { public let string: String? = nil }

public final class PDFDocument {
    public let pageCount = 0
    public let isLocked = false
    public init?(url: URL) { return nil }
    public init?(data: Data) { return nil }
    public func page(at index: Int) -> PDFPage? { nil }
}
