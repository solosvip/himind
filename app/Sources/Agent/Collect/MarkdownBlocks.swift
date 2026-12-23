/// Markdown 按段分、看一段有没有要翻的字：Reddit 原帖和网页正文的翻译都照它（按段对译文）。
enum MarkdownBlocks {
    /// 按空行分成一段段；``` 围着的代码块里的空行不分
    static func split(_ lines: [String]) -> [String] {
        var blocks: [String] = []
        var current: [String] = []
        var fenced = false
        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { fenced.toggle() }
            if line.isEmpty, !fenced {
                if !current.isEmpty { blocks.append(current.joined(separator: "\n")) }
                current = []
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { blocks.append(current.joined(separator: "\n")) }
        return blocks
    }

    /// 去掉链接、空白以后还有字
    static func hasWords(_ text: String) -> Bool {
        text.split(whereSeparator: \.isWhitespace).contains { !$0.hasPrefix("http://") && !$0.hasPrefix("https://") && $0.contains { $0.isLetter } }
    }
}
