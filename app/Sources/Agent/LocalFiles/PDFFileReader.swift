import Foundation
import PDFKit

/// PDF 的读法（电脑上的文件，第 03 张）：系统自带的 PDFKit 取字，一页一段。取不到字（加了密码、扫描件）照收，说一句搜不到
struct PDFFileReader: LocalFileReader {
    var extensions: Set<String> { ["pdf"] }

    struct Broken: LocalizedError {
        var errorDescription: String? { "无法打开此 PDF" }
    }

    func read(_ file: URL) async throws -> LocalFileReading {
        // 只限制打印、复制的（打开不要密码）系统自己解开了，isLocked 是 false，字照取
        guard let document = PDFDocument(url: file) else { throw Broken() }
        var reading = LocalFileReading()
        if document.pageCount > 0 { reading.pages = document.pageCount }
        guard !document.isLocked else {
            reading.trouble = "文件已加密，其内容无法搜索。"
            return reading
        }
        for index in 0 ..< document.pageCount {
            try Task.checkCancellation()
            // 几百页的书：一页用完就放掉它取字时占的内存
            let text = autoreleasepool { PDFText.clean(document.page(at: index)?.string ?? "") }
            if !text.isEmpty { reading.sections.append(.init(page: index + 1, text: text)) }
        }
        if reading.sections.isEmpty { reading.trouble = "文件中没有可识别的文字（可能是扫描件），其内容无法搜索。" }
        return reading
    }
}
