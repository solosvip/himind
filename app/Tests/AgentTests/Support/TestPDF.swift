import CoreGraphics
import CoreText
import Foundation
import Testing

/// 检查里现造的 PDF（不拿用户的文件）
enum TestPDF {
    /// pages：每页的几行字；一行字都没有的页只画一个色块（像扫描件）
    static func make(_ pages: [[String]], userPassword: String? = nil, ownerPassword: String? = nil) throws -> URL {
        let url = TestTemp.root.appending(path: "himind-pdf-\(UUID().uuidString).pdf")
        var info: [CFString: Any] = [:]
        if let userPassword { info[kCGPDFContextUserPassword] = userPassword }
        if let ownerPassword { info[kCGPDFContextOwnerPassword] = ownerPassword }
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, info as CFDictionary))
        let font = CTFontCreateWithName("PingFangSC-Regular" as CFString, 12, nil)
        for lines in pages {
            context.beginPDFPage(nil)
            if lines.isEmpty {
                context.setFillColor(CGColor(gray: 0.5, alpha: 1))
                context.fill(CGRect(x: 40, y: 400, width: 500, height: 300))
            }
            for (row, line) in lines.enumerated() {
                let attributes = [NSAttributedString.Key(kCTFontAttributeName as String): font]
                context.textPosition = CGPoint(x: 40, y: 780 - CGFloat(row) * 20)
                CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attributes)), context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }
}
