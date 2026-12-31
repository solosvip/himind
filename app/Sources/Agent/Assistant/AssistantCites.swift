import Foundation

/// 助手的话里指着哪一条的记号：[[编号]]、[[编号|照抄的原话]]。编号和给其他 AI 的一样：收藏「x/123」，主题 n 开头，条目 e 开头，提示词 p 开头。
enum AssistantCites {
    struct Cite: Equatable, Sendable {
        let key: String
        var quote: String?

        var mark: String { "[[\(key)\(quote.map { "|" + $0 } ?? "")]]" }
    }

    /// 规矩里教它怎么写的那一段
    static let guide = """
        说到哪一条，就在那句话后面写上它的编号和照抄的一句原话：[[x/123|原文里的那句话]]。用户看到的是一个小数字，看不到记号里的字，\
        要引原话就在话里另写，去掉记号句子也要读得通；点了小数字，就打开那一条、跳到那一句。
        原话要一字不差地抄，不超过 60 字，不要自己改写。知识库的主题、条目和提示词只写编号：[[n12]]。只写看到过的编号。
        """

    private static let pattern = "\\[\\[([^\\[\\]|]+)(?:\\|((?:(?!\\]\\]).)*))?\\]\\]"

    static func all(in text: String) -> [Cite] {
        var found: [Cite] = []
        _ = rewritten(text) { cite in
            found.append(cite)
            return cite
        }
        return found
    }

    /// 每个记号照 change 换一个，回 nil 的去掉
    static func rewritten(_ text: String, _ change: (Cite) -> Cite?) -> String { replaced(text) { change($0)?.mark ?? "" } }

    /// 去掉记号，只剩话
    static func bare(_ text: String) -> String { replaced(text) { _ in "" } }

    /// 没写在记号里的收藏编号，括着它的括号一起；网址里的不算
    static var loose: Regex<(Substring, key: Substring)> { /[（(]?\b(?<key>[a-z]+\/[A-Za-z0-9_-]+)(?![A-Za-z0-9_\/.-])[）)]?/ }

    /// 不带斜杠的编号：改动 b6、报告 r2、提示词 p12、主题和条目。两头的空格、括着它的引号一起
    static var short: Regex<(Substring, key: Substring)> { /[ ]?[「《]?\b(?<key>[bnepr][0-9A-Za-z]+)(?![0-9A-Za-z_\/.-])[」》]?[ ]?/ }

    /// 只换记号外面的字
    static func outside(_ text: String, _ change: (String) -> String) -> String {
        var marks: [String] = []
        let plain = replaced(text) { cite in
            marks.append(cite.mark)
            return "\u{1}"
        }
        return zip(plain.split(separator: "\u{1}", omittingEmptySubsequences: false), marks + [""]).map { change(String($0)) + $1 }.joined()
    }

    /// 每个记号换成别的字
    static func replaced(_ text: String, _ change: (Cite) -> String) -> String {
        guard text.contains("[["), let regex = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators) else { return text }
        var out = "", at = text.startIndex
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text), let key = Range(match.range(at: 1), in: text) else { continue }
            let quote = Range(match.range(at: 2), in: text).map { text[$0].trimmingCharacters(in: .whitespacesAndNewlines) }
            out += text[at..<whole.lowerBound]
            let cite = Cite(key: text[key].trimmingCharacters(in: .whitespaces), quote: quote?.isEmpty == false ? quote : nil)
            out += change(cite)
            at = whole.upperBound
        }
        return out + text[at...]
    }

    /// 正写着、还没写完的那个记号不给看
    static func whole(_ draft: String) -> String {
        guard let open = draft.range(of: "[[", options: .backwards), !draft[open.upperBound...].contains("]]") else {
            return draft.hasSuffix("[") ? String(draft.dropLast()) : draft
        }
        return String(draft[..<open.lowerBound])
    }
}
