import Foundation

// 文件列表那一行的一句话：MD 正文第一段（跳过开头的属性区、标题、列表、引用、表格、代码块、注释、只有图的行），去掉写法记号。
// 挑哪一段和网页的 mdSummary 一样；截多长和别的来源的摘要一样（120 个字，截了带省略号）。
enum LocalSummary {
    static let limit = 120

    static func firstParagraph(_ markdown: String) -> String? {
        var lines = String(markdown.prefix(20_000)).components(separatedBy: .newlines)[...]
        // 开头两条横线夹着的属性区
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") { lines = lines[(end + 1)...] }
        var paragraph: [String] = []
        /// 在代码块、公式块、注释块里面时，记着拿什么收尾
        var closing: String?
        for raw in lines + [""] {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let end = closing {
                if line.hasPrefix(end) { closing = nil }
                continue
            }
            let fence = ["```", "~~~", "$$", "%%"].first { line.hasPrefix($0) && !line.dropFirst($0.count).contains($0) }
            if fence == nil, !line.isEmpty, !raw.hasPrefix("    "), !raw.hasPrefix("\t"), !startsBlock(line) {
                paragraph.append(line)
                continue
            }
            closing = fence
            let text = plain(paragraph.joined(separator: " "))
            if !text.isEmpty { return text.count > limit ? String(text.prefix(limit)) + "…" : text }
            paragraph = []
        }
        return nil
    }

    /// 标题、引用、清单、表格、分隔线、网页标签、脚注和链接的定义：这些行不算正文段落
    private static func startsBlock(_ line: String) -> Bool {
        line.range(of: #"^(#{1,6}\s|>|[-*+]\s|\d+[.)]\s|\||([-*_]\s*){3,}$|<[^>]*>$|\[[^\]]+\]:)"#, options: .regularExpression) != nil
    }

    private static func plain(_ text: String) -> String {
        var text = text
        for (pattern, keep) in [(#"!\[\[[^\]]*\]\]"#, ""), (#"!\[[^\]]*\]\([^)]*\)"#, ""), (#"\[\[(?:[^\]|]*\|)?([^\]]*)\]\]"#, "$1"),
                                (#"%%.*?%%"#, ""), (#"==(.+?)=="#, "$1"), (#"\[\^[^\]]+\]"#, ""), (#"<[^>]+>"#, "")] {
            text = text.replacingOccurrences(of: pattern, with: keep, options: .regularExpression)
        }
        // 粗体、斜体、行内代码、链接交给系统认
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let read = try? AttributedString(markdown: text, options: options) { text = String(read.characters) }
        return text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
}
