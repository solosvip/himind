import Foundation

/// 去掉记号读不通的地方。用户只看到一个小数字，看不到记号里的字，AI 却常拿记号里的原话当话用：「绿屋说¹。」「巴西在¹。」「水温也有讲究。¹，还容易发酸。」
/// 前面没话的，照抄的原话写出来就通；话说到一半的，先让 AI 说全，说不全再照抄。报告核对（ReportCheck）逐句叫，聊天里的答话一行行叫（told）。
enum ReportGap {
    enum Kind: Equatable {
        /// 前面没有话，或者说的是「谁说」「比如」：补上原话就通
        case empty
        /// 前面话已经说全了，多一个句号
        case stopped
        /// 话说到一半。末尾有几个字只是原话的开头，补原话时拿掉
        case half(repeated: Int)
    }

    /// 补上原话就通的先补；原话是外文的留给 AI 用中文写
    static func filled(_ unit: String) -> String {
        walked(unit) { quote, kind in
            switch kind {
            case .stopped: (1, "")
            case .empty: quote.contains(/\p{Han}/) ? (0, words(quote)) : nil
            case .half: nil
            }
        }
    }

    /// 还断着。inCell 是表格里的一格：只写几个字的不算
    static func isLeft(in unit: String, inCell: Bool) -> Bool {
        var isLeft = false
        _ = walked(unit) { _, kind in
            if case .half = kind, inCell { return nil }
            isLeft = true
            return nil
        }
        return isLeft
    }

    /// 断着的都把原话写出来
    static func spoken(_ unit: String) -> String {
        walked(unit) { quote, kind in
            switch kind {
            case .stopped: (1, "")
            case .empty: (0, words(quote))
            case .half(let repeated): (repeated, words(quote))
            }
        }
    }

    /// 聊天里的答话：没有话的补上原话，外文的也补；话说到一半的认不准，不动。表格不管：竖线和记号里的分不开
    static func told(_ answer: String) -> String {
        answer.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            guard line.contains("[["), !line.contains(/^\s*\|/) else { return String(line) }
            let head = line.prefixMatch(of: /\s*(?:(?:[-*+>]|\d+[.、)]|#+)\s+)?/)?.output ?? ""
            let whole = walked(String(line.dropFirst(head.count))) { quote, kind in
                switch kind {
                case .stopped: (1, "")
                case .empty: (0, words(quote))
                case .half: nil
                }
            }
            // 「收藏里说，¹，后面」：没有原话可补的，少一个逗号
            return head + whole.replacing(/[，、；,;](?<marks>\s*(?:\[\[[^\[\]]*\]\]\s*)+)(?=[，。、；！？,;])/) { String($0.output.marks) }
        }.joined(separator: "\n")
    }

    private static func words(_ quote: String) -> String {
        let words = quote.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: "，。；、,.;")))
        return words.contains(/[「」]/) ? words : "「\(words)」"
    }

    /// 一个个记号照先后走，断着的照 change 回的改：记号前面拿掉几个字、补上什么
    private static func walked(_ unit: String, _ change: (String, Kind) -> (drop: Int, add: String)?) -> String {
        let cites = AssistantCites.all(in: unit), marked = AssistantCites.replaced(unit) { _ in "\u{1}" }
        let pieces = marked.split(separator: "\u{1}", omittingEmptySubsequences: false)
        var out = String(pieces[0]), seen = out
        for (index, cite) in cites.enumerated() {
            // 挨着的几个记号，后面那截字要跳过去看
            let after = pieces[(index + 1)...].first { !$0.isEmpty } ?? ""
            // 挨着的几个里有一个对得上前面的话，就不是半句
            let next = pieces[(index + 1)...].dropLast().prefix(while: \.isEmpty).count
            let isHalf = !(index > 0 && pieces[index].isEmpty) && cites[index...(index + next)].allSatisfy { $0.quote.map { half(seen, $0) != nil } ?? false }
            if let quote = cite.quote, let kind = kind(seen, quote, after, isHalf: isHalf), let new = change(quote, kind) {
                if out.hasSuffix(seen.suffix(new.drop)) {
                    out.removeLast(new.drop)
                    seen.removeLast(new.drop)
                }
                out += new.add
                // 补的是原话，不算前面说过的
                seen += new.add.isEmpty ? "" : "「」"
            }
            out += cite.mark + pieces[index + 1]
            seen += pieces[index + 1]
        }
        return out
    }

    // MARK: - 断没断

    private static func kind(_ before: String, _ quote: String, _ after: Substring, isHalf: Bool) -> Kind? {
        if before.contains(/(?:^|[：:（(])["“「\s]*$/) { return .empty }
        // 后面接着说的，多半是把记号插在一句话中间，读得通
        let isEnd = after.isEmpty || after.contains(/^["”」\s]*(?:$|[，。；！？、,;（(])/)
        guard isEnd || after.contains(/^\s*[和与及]/) else { return nil }
        if isEnd {
            if before.contains(/[。！？!?；;]\s*$/) {
                guard after.contains(/^\s*[，。；、,;]/) else { return nil }
                return share(of: quote, in: before) >= 0.6 ? .stopped : .empty
            }
            if before.contains(led) { return .empty }
        }
        return isHalf ? half(before, quote) : nil
    }

    private static var led: Regex<Substring> { #/
        (?: [，、,] | 结果 | [说讲写是即叫像] | [说讲写列]的 | 写着 | 写道 | 列出 | 提到 | 指出 | 提醒 | 强调 | 建议 | 认为 | 觉得 | 表示 | 原文
          | 因为 | 所以 | 因此 | 不过 | 但是? | 然而 | 而且 | 另外 | 其中 | 如下 | 比如 | 例如 ) ["“「\s]*$
        /# }

    /// 「健康成人」「一杯滴漏咖啡」：和原话一个字都不重，只说了讲的是谁；「巴西在」「占全球产量」：写了原话开头几个字就停了。
    /// 说全了的，总带着原话后半截的意思，或者有「会、不、更、约」这些字
    private static func half(_ before: String, _ quote: String) -> Kind? {
        let sentence = before.split(whereSeparator: "。；！？;!?\n".contains).last ?? ""
        guard let clause = before.split(omittingEmptySubsequences: false, whereSeparator: "，。；：！？、,;:!?（(\n".contains).last,
              !clause.contains(/[「」“”"]|\*\*$/), !clause.contains(said) else { return nil }
        let told = content(clause), whole = content(quote), numbers = clause.matches(of: /[0-9]+/).map(\.output)
        guard (1...8).contains(told.count), !whole.isEmpty, !numbers.contains(where: { quote.contains($0) }) else { return nil }
        if Set(told).isDisjoint(with: whole) { return share(of: quote, in: sentence) < 0.3 ? .half(repeated: 0) : nil }
        let words = clause.trimmingCharacters(in: .whitespaces)
        guard told.count <= 6, told.allSatisfy(whole.contains), let last = told.last,
              let at = quote.range(of: words)?.upperBound ?? quote.firstIndex(of: last).map(quote.index(after:)) else { return nil }
        // 原话在这儿也断句，就是抄了完整的一小句。没断的：后面还有一大截，或者后面的数没写出来
        let rest = quote[at...]
        guard let next = rest.first, next.isLetter || next.isNumber, rest.count * 5 >= quote.count * 2 || rest.contains(/[0-9]/) else { return nil }
        return .half(repeated: numbers.isEmpty ? clause.count : 0)
    }

    private static var said: Regex<Substring> { /可能|[不没别会要了能有更最太很较越约多少只再得到]/ }

    /// 原话里的字，前面说到了几成
    private static func share(of quote: String, in told: some StringProtocol) -> Double {
        let whole = content(quote), told = Set(content(told))
        return whole.isEmpty ? 0 : Double(whole.count(where: told.contains)) / Double(whole.count)
    }

    /// 有意思的汉字，「的、在」和量词不算
    private static func content(_ text: some StringProtocol) -> [Character] {
        text.filter { $0.wholeMatch(of: /\p{Han}/) != nil && !"的在是把和与及就也都还而被对从由以则却又年月日个份杯克升".contains($0) }
    }
}

private extension Character {
    func wholeMatch(of regex: Regex<Substring>) -> Regex<Substring>.Match? { String(self).wholeMatch(of: regex) }
}
