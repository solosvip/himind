import Foundation

/// 纯文本的读法（电脑上的文件，第 04 张）：一行一行照原样，记号转义。认编码、太长只取前面在 LocalText
struct TextFileReader: LocalFileReader {
    var extensions: Set<String> { ["txt"] }

    func read(_ file: URL) async throws -> LocalFileReading {
        guard let found = try LocalText.read(file) else { return LocalFileReading(trouble: LocalText.unreadable) }
        let (body, cut) = LocalText.limited(Self.markdown(found.text))
        var reading = LocalFileReading(sections: body.isEmpty ? [] : [.init(text: body)])
        reading.trouble = found.shortened || cut ? LocalText.tooLong : body.isEmpty ? "文件中没有文字。" : nil
        return reading
    }

    /// 缩进去掉（四个空格在 Markdown 里是代码块），连着的空行并成一个
    private static func markdown(_ text: String) -> String {
        var lines: [String] = []
        var size = 0, gap = false
        for raw in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            var line = String(String.UnicodeScalarView(raw.unicodeScalars.filter { $0.value >= 32 || $0 == "\t" }))[...]
            line = line.drop { $0 == " " || $0 == "\t" }
            while line.last?.isWhitespace == true { line.removeLast() }
            if line.isEmpty {
                gap = !lines.isEmpty
                continue
            }
            if gap { lines.append("") }
            gap = false
            let written = HTMLToMarkdown.safeStart(LocalMarkdown.escaped(String(line)))
            lines.append(written)
            size += written.count + 1
            // 已经超过要留的了，后面的不用再转
            if size > LocalText.maxCharacters { break }
        }
        return lines.joined(separator: "\n")
    }
}
