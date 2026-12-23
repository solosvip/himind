import Foundation

/// Word（docx）的读法（电脑上的文件，第 04 张）。系统自带的读法（NSAttributedString）试过：标题、链接全丢，编号列表变成圆点，
/// 所以直接读包里的 XML。老的 .doc 不收
struct WordFileReader: LocalFileReader {
    var extensions: Set<String> { ["docx"] }

    private static let broken = "文件已损坏，其内容无法读取。"
    private static let locked = "文件已加密，其内容无法搜索。"
    private static let oldDoc = "此文件为旧版 .doc 格式，其内容无法读取。请用 Word 另存为 .docx 后重新添加。"
    private static let tooBig = "文件内容过大，无法读取。"
    private static let noWords = "文件中没有文字。"

    func read(_ file: URL) async throws -> LocalFileReading {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        // 加了密码的 docx 和老的 .doc 用的是同一种老外壳，不是压缩包
        if data.starts(with: [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]) {
            let encrypted = data.range(of: Data("EncryptedPackage".utf16.flatMap { [UInt8($0 & 255), UInt8($0 >> 8)] })) != nil
            return LocalFileReading(trouble: encrypted ? Self.locked : Self.oldDoc)
        }
        do {
            let (text, cut) = LocalText.limited(try WordText.markdown(try WordPackage(data)))
            var reading = LocalFileReading(sections: text.isEmpty ? [] : [.init(text: text)])
            let words = text.replacingOccurrences(of: WordText.picture, with: "").replacingOccurrences(of: WordText.chart, with: "")
            reading.trouble = cut ? LocalText.tooLong : words.allSatisfy(\.isWhitespace) ? Self.noWords : nil
            return reading
        } catch ZipArchive.Failure.locked {
            return LocalFileReading(trouble: Self.locked)
        } catch ZipArchive.Failure.tooBig {
            return LocalFileReading(trouble: Self.tooBig)
        } catch {
            return LocalFileReading(trouble: Self.broken)
        }
    }
}
