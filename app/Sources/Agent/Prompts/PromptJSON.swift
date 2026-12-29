import Foundation

/// JSON 写法的提示词怎么翻（提示词第 08 张）：只有引号里的话要翻，键名、符号、数值一个不动。位置都是 UTF-16 里的第几个
enum PromptJSON {
    /// 引号里的一句（不带引号），和它的键名：几个字单看不知道说的是什么，给模型看着猜。列表里的跟着列表的键名
    struct Value: Sendable, Equatable {
        let range: Range<Int>
        let key: String?
    }

    struct Block: Sendable, Equatable {
        let range: Range<Int>
        let values: [Value]
    }

    /// 字里一块块 JSON：括号配得上、里面至少两个键的才算；前后写的话不算在里面
    static func blocks(_ units: [UInt16]) -> [Block] {
        var blocks: [Block] = [], at = 0
        while let start = units[at...].firstIndex(where: { $0 == Mark.brace || $0 == Mark.bracket }) {
            at = start + 1
            guard let block = block(units, from: start) else { continue }
            blocks.append(block)
            at = block.range.upperBound
        }
        return blocks
    }

    private enum Mark {
        static let brace = unit("{"), endBrace = unit("}"), bracket = unit("["), endBracket = unit("]")
        static let quote = unit("\""), slash = unit("\\"), colon = unit(":")

        private static func unit(_ scalar: Unicode.Scalar) -> UInt16 { UInt16(scalar.value) }
    }

    /// 从这个括号起，到和它配对的那个为止
    private static func block(_ units: [UInt16], from start: Int) -> Block? {
        var depth = 0, at = start, values: [Value] = [], keys = 0, key: String?
        while at < units.count {
            switch units[at] {
            case Mark.brace, Mark.bracket: depth += 1
            case Mark.endBrace, Mark.endBracket:
                depth -= 1
                if depth == 0 { return keys > 1 ? .init(range: start..<(at + 1), values: values) : nil }
            case Mark.quote:
                var end = at + 1
                while end < units.count, units[end] != Mark.quote { end += units[end] == Mark.slash ? 2 : 1 }
                guard end < units.count else { return nil }
                let words = (at + 1)..<end
                if units[(end + 1)...].first(where: { $0 != 32 && !(9...13).contains($0) }) == Mark.colon {
                    (keys, key) = (keys + 1, String(decoding: units[words], as: UTF16.self))
                } else if !words.isEmpty {
                    values.append(.init(range: words, key: key))
                }
                at = end
            default: break
            }
            at += 1
        }
        return nil
    }

    /// 引号里的字去掉反斜杠，给模型看平常的样子
    static func opened(_ words: String) -> String {
        (try? JSONDecoder().decode(String.self, from: Data("\"\(escaped(words, breaks))\"".utf8))) ?? words
    }

    /// 放回引号里：反斜杠、引号、换行重新带上反斜杠
    static func closed(_ words: String) -> String { escaped(words, breaks.merging(["\\": "\\\\", "\"": "\\\""]) { $1 }) }

    private static let breaks: [Unicode.Scalar: String] = ["\n": "\\n", "\r": "\\r", "\t": "\\t"]

    private static func escaped(_ words: String, _ marks: [Unicode.Scalar: String]) -> String {
        words.unicodeScalars.reduce(into: "") { out, one in
            if let mark = marks[one] { out += mark } else { out.unicodeScalars.append(one) }
        }
    }
}
