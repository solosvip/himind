// AttributedString(markdown:)：Linux 的 Foundation 没有。这里只做 himind 用到的那种：一行字里的粗体、斜体、删除线、行内代码、链接去掉记号，留下字
import Foundation

extension AttributedString {
    public struct MarkdownParsingOptions: Sendable {
        public enum InterpretedSyntax: Sendable { case full, inlineOnly, inlineOnlyPreservingWhitespace }
        public init(interpretedSyntax: InterpretedSyntax) {}
    }

    public init(markdown: String, options: MarkdownParsingOptions) throws {
        var text = markdown
        for (pattern, keep) in [(#"`+([^`]+)`+"#, "$1"), (#"\[([^\]]*)\]\([^)]*\)"#, "$1"), (#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#, "$2"),
                                (#"~~(.+?)~~"#, "$1"), (#"(?<![\\*])\*(?=\S)([^*]+?)(?<=\S)\*"#, "$1"), (#"(?<![\w\\])_(?=\S)([^_]+?)(?<=\S)_(?!\w)"#, "$1"),
                                (#"<(https?://[^>]+)>"#, "$1"), (#"\\([\\`*_{}\[\]()#+\-.!~|>])"#, "$1")] {
            text = text.replacingOccurrences(of: pattern, with: keep, options: .regularExpression)
        }
        self.init(text)
    }
}
