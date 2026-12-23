import Foundation

/// Word 里一截字和它的样子；一段里的几截写成一段 Markdown
struct WordSpan {
    var text: String
    var bold = false
    var italic = false
    var strike = false
    var link: String?

    static func markdown(_ spans: [WordSpan]) -> String {
        // Word 常把一句话拆成好多截：样子一样的先并起来
        var merged: [WordSpan] = []
        for span in spans {
            if let last = merged.last, last.looks(like: span) { merged[merged.count - 1].text += span.text } else { merged.append(span) }
        }
        var out = ""
        var index = 0
        while index < merged.count {
            let link = merged[index].link
            var inner = ""
            while index < merged.count, merged[index].link == link {
                append(merged[index].marked, to: &inner)
                index += 1
            }
            let core = inner.trimmingCharacters(in: .whitespacesAndNewlines)
            if let link, !core.isEmpty, !core.contains("\n") {
                let leading = String(inner.prefix { $0.isWhitespace })
                let trailing = String(inner.reversed().prefix { $0.isWhitespace }.reversed())
                inner = leading + "[" + core + "](" + HTMLToMarkdown.linkTarget(link) + ")" + trailing
            }
            append(inner, to: &out)
        }
        return out.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func looks(like other: WordSpan) -> Bool {
        bold == other.bold && italic == other.italic && strike == other.strike && link == other.link
    }

    /// 两截记号挨在一起（**甲*****乙***）认不出来：中间垫一个看不见的字
    private static func append(_ piece: String, to out: inout String) {
        if let first = piece.first, "*~".contains(first), out.last == first, !out.hasSuffix("\\\(first)") { out += "\u{200B}" }
        out += piece
    }

    /// 加上记号；两头的空格、标点挪到记号外面（挨着标点的记号 Markdown 不认：「**重点：**正文」写成「**重点**：正文」）
    private var marked: String {
        let emphasis = bold && italic ? "***" : bold ? "**" : italic ? "*" : ""
        let struck = strike ? "~~" : ""
        func outside(_ character: Character) -> Bool { character.isWhitespace || character.isPunctuation || character.isSymbol }
        let leading = String(text.prefix(while: outside))
        let rest = text.dropFirst(leading.count)
        let trailing = String(rest.reversed().prefix(while: outside).reversed())
        let core = String(rest.dropLast(trailing.count))
        guard !emphasis.isEmpty || !struck.isEmpty, !core.isEmpty else { return LocalMarkdown.escaped(text) }
        return LocalMarkdown.escaped(leading) + struck + emphasis + LocalMarkdown.escaped(core) + emphasis + struck + LocalMarkdown.escaped(trailing)
    }
}
