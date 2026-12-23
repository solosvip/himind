import Foundation

/// MD 的读法（电脑上的文件，第 03 张）：原文一字不改。引用的旁边的图没跟着收，阅读页（web/src/markdown）本来就显示成「未找到图片」
struct MarkdownFileReader: LocalFileReader {
    var extensions: Set<String> { ["md", "markdown"] }

    func read(_ file: URL) async throws -> LocalFileReading {
        guard let (all, shortened) = try LocalText.read(file) else { return LocalFileReading(trouble: LocalText.unreadable) }
        let (text, cut) = LocalText.limited(all)
        guard text.contains(where: { !$0.isWhitespace }) else { return LocalFileReading(trouble: "文件中没有文字。") }
        return LocalFileReading(sections: [.init(text: text)], trouble: shortened || cut ? LocalText.tooLong : nil)
    }
}
