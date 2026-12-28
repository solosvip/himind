import Foundation

/// 一条收藏的全文分成一段一段，和一句原话落在哪几段的第几个字。
/// 标题自己一段、前面带「# 」；代码块不管里头有没有空行都算一段；别的照空行分。
struct OriginalText {
    private struct Block {
        /// 全文里的第几个字到第几个字
        let range: Range<Int>
        /// 前面另添了几个字（标题的「# 」）
        var lead = 0
    }

    let blocks: [String]
    private let ranges: [Block]
    /// 全文里每个字前面一共几个 UTF-16
    private let units: [Int]
    private let finder: QuoteFinder

    init(_ text: KnowledgeText) { self.init(title: text.title, quotable: text.quotable) }

    /// quotable 是标题接着正文（KnowledgeText.quotable）：原话在这里面找
    init(title words: String, quotable: String) {
        let scalars = Array(quotable.unicodeScalars), title = words.unicodeScalars.count
        var units = [0]
        units.reserveCapacity(scalars.count + 1)
        for scalar in scalars { units.append(units[units.count - 1] + UTF16.width(scalar)) }
        self.units = units
        finder = QuoteFinder(quotable)
        ranges = (title > 0 ? [Block(range: 0..<title, lead: 2)] : []) + Self.split(scalars, from: title > 0 ? title + 1 : 0)
        blocks = ranges.map { block in
            var view = String.UnicodeScalarView()
            if block.lead > 0 { view.append(contentsOf: "# ".unicodeScalars) }
            view.append(contentsOf: scalars[block.range])
            return String(view)
        }
    }

    private static func split(_ scalars: [Unicode.Scalar], from first: Int) -> [Block] {
        var found: [Block] = [], open: Range<Int>?, code = false, start = first
        func close() {
            if let range = open { found.append(Block(range: range)) }
            open = nil
        }
        while start < scalars.count {
            let end = scalars[start...].firstIndex(of: "\n") ?? scalars.count
            var view = String.UnicodeScalarView()
            view.append(contentsOf: scalars[start..<end])
            let line = String(view), fence = line.drop { $0 == " " || $0 == ">" }.hasPrefix("```")
            if fence, !code { close() }
            if code || fence || !line.allSatisfy(\.isWhitespace) {
                open = (open?.lowerBound ?? start)..<end
            } else {
                close()
            }
            // 一行里开了又关的（```一句命令```）不算开着
            if fence, line.components(separatedBy: "```").count % 2 == 0 {
                code.toggle()
                if !code { close() }
            }
            start = end + 1
        }
        close()
        return found
    }

    /// 这几句现在在原文哪儿，照先后；一句跨几段就有几处，叠在一起的合成一处，找不到的没有
    func places(_ quotes: [Knowledge.Quote]) -> [Knowledge.Original.Place] {
        quotes.flatMap(place).sorted { ($0.block, $0.from, $0.to) < ($1.block, $1.from, $1.to) }.reduce(into: []) { found, next in
            if let last = found.last, last.block == next.block, next.from <= last.to {
                found[found.count - 1].to = max(last.to, next.to)
            } else {
                found.append(next)
            }
        }
    }

    private func place(_ quote: Knowledge.Quote) -> [Knowledge.Original.Place] {
        guard quote.state != .missing, let span = finder.span(quote.now ?? quote.text) else { return [] }
        return ranges.enumerated().compactMap { index, block in
            let piece = span.clamped(to: block.range)
            guard !piece.isEmpty else { return nil }
            func at(_ scalar: Int) -> Int { block.lead + units[scalar] - units[block.range.lowerBound] }
            return .init(block: index, from: at(piece.lowerBound), to: at(piece.upperBound))
        }
    }
}
