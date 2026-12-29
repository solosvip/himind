import Foundation

/// 时间段：一条提示词里写着「第几秒到第几秒」的一段段（提示词第 03 张）。模型没标、标错了的，照字里写的自己认：
/// 写在一行开头的（「0-3s:」「Shot 2 (3–8 seconds):」「第1镜 0–2s」「[0:00–0:04]」），和一句话里的（「0到4秒，」「(0-3s)」）。
/// 从头起、一段接一段往后走、至少两段的才算：「每个镜头 2-3 秒」「总长 10-15 秒」这种不是。
enum PromptBeats {
    /// 从第几秒到第几秒，写在字里的第几个字起（unicodeScalars 从 0 数）
    struct Beat: Sendable, Equatable {
        var from: Double
        var to: Double
        var at: Int
    }

    /// 「0-3s」「0:00–0:04」「3 至 8 秒」
    private static let unit = "seconds?|secs?|s|秒", clock = "(?:\\d{1,2}:)?\\d{1,2}(?:\\.\\d+)?"
    private static let range = "(\(clock))\\s*(?:\(unit))?\\s*(?:[–—~～\\-至到]|to)\\s*(\(clock))\\s*"
    /// 前面的「Shot 2 —」「第1镜」「时间：」「3.」、加粗的星号，和打开的括号
    private static let label = "\\*{0,2}(?:\\d{1,2}(?:[.)]\\s+|[、）]\\s*))?\\*{0,2}"
        + "(?:(?:shot|scene|cut|beat|part|clip|segment|time|镜头|分镜|场景|片段|时间|第)\\s*[\\d一二三四五六七八九十]{0,3}\\s*[镜段幕场]?头?\\*{0,2}\\s*[—–\\-:：.、|]?\\s*)?"
        + "[（(\\[【*]*\\s*"

    static func read(_ text: String) -> [Beat] {
        // 空着的一行不能当一段的开头，不然这一段的字前头多带一个换行
        let found = matches("^(?:[ \\t\\-•#>]|\\*\\s)*(?!\\s*\\n)(\(label)\(range)(\(unit))?)(?![\\da-z]|[.:]\\d)", in: text)
            + matches("(?<![\\d.:])([（(\\[【]?\(range)(秒|(?:\(unit))(?=\\s*[:：)）\\]】])))", in: text)
        var beats: [Beat] = []
        for beat in found.sorted(by: { ($0.at, -$0.to) < ($1.at, -$1.to) }) where beat.to > beat.from {
            // 「第1段（0-15秒）」里面又分「0-3秒」：外面那层不要
            if let last = beats.last, beat.from == last.from, beat.to < last.to { beats.removeLast() }
            // 倒着来的是别处又提到一次；跳得远的不是接着的那一段
            let after = beats.last?.to ?? 0
            if beat.from >= after - 0.01, beat.from <= after + 1.5 { beats.append(beat) }
        }
        return beats.count > 1 ? beats : []
    }

    /// 1 是这一段从哪几个字起，2、3 是从几秒到几秒，4 是单位；写成「0:03」的没单位也认
    private static func matches(_ pattern: String, in text: String) -> [Beat] {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .anchorsMatchLines]) else { return [] }
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            func part(_ n: Int) -> Substring? { Range(match.range(at: n), in: text).map { text[$0] } }
            guard let start = part(1)?.startIndex, let from = part(2), let to = part(3), part(4) != nil || to.contains(":") else { return nil }
            return .init(from: seconds(from), to: seconds(to), at: text.unicodeScalars.distance(from: text.startIndex, to: start))
        }
    }

    /// 时间前面这一行里只有标号的（「SHOT 1 (0–5s」「**第1镜 0–2s」）从标号起，不然标号会落到上一段的末尾
    static func head(_ at: Int, in text: [Unicode.Scalar]) -> Int {
        let line = (text[..<at].lastIndex(of: "\n") ?? -1) + 1
        var before = String.UnicodeScalarView()
        before.append(contentsOf: text[line..<at])
        let words = String(before)
        guard let expression = try? NSRegularExpression(pattern: "^(?:[ \\t\\-•#>]|\\*\\s)*(\(label))$", options: .caseInsensitive),
              let match = expression.firstMatch(in: words, range: NSRange(words.startIndex..., in: words)),
              let start = Range(match.range(at: 1), in: words)?.lowerBound else { return at }
        return line + words.unicodeScalars.distance(from: words.startIndex, to: start)
    }

    /// 「1:05」是 65 秒
    private static func seconds(_ clock: Substring) -> Double { clock.split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) } }

    /// 每一段的字到哪为止：到下一段的头上（它前面的列表记号不算）；最后一段到空一行为止，后面常常是整条都管的要求。
    /// 「0-3s」自己占一行、隔一行才写内容的，带上内容。两段中间夹着一大篇说明的（几段片子接着写，后一段另有开场白），前一段也只到空一行
    static func ends(_ starts: [Int], in text: [Unicode.Scalar]) -> [Int] {
        let gaps = zip(starts, starts.dropFirst()).map { $1 - $0 }.sorted(), long = max(500, 3 * (gaps.isEmpty ? 0 : gaps[gaps.count / 2]))
        return starts.enumerated().map { index, start in
            let next = index + 1 < starts.count ? starts[index + 1] : nil
            var end = next.map { $0 - start > long ? min($0, tail(text, after: start)) : $0 } ?? tail(text, after: start)
            while end > start + 1 {
                if text[end - 1].properties.isWhitespace {
                    end -= 1
                } else if let line = text[start..<end].lastIndex(of: "\n"), text[(line + 1)..<end].allSatisfy({ "-*•#> \t".unicodeScalars.contains($0) }) {
                    end = line
                } else {
                    break
                }
            }
            return end
        }
    }

    private static func tail(_ text: [Unicode.Scalar], after start: Int) -> Int {
        func gap(_ from: Int) -> Int { (from..<text.count).first { $0 + 1 < text.count && text[$0] == "\n" && text[$0 + 1] == "\n" } ?? text.count }
        let end = gap(start)
        guard end < text.count, end - start < 40, let words = text[end...].firstIndex(where: { !$0.properties.isWhitespace }) else { return end }
        var first = String.UnicodeScalarView()
        first.append(contentsOf: text[start..<end])
        let alone = String(first).range(of: "^\(label)\(range)(?:\(unit))?[)）\\]】*:：—–\\-|\\s]*$", options: [.regularExpression, .caseInsensitive]) != nil
        return alone ? gap(words) : end
    }
}
