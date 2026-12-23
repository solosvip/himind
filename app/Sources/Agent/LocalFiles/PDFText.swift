import Foundation

/// PDF 里取出来的一页字收拾一下，好让整句搜得到（电脑上的文件，第 03 张）：
/// - 中文 PDF 常把字取成部首码位（⽂、⻓），英文常有连字（ﬁ）：换回常用的字，全角标点不动；
/// - 排版换行不是真的换行：一行写满了才换的接回上一行（不然一句话被劈成两截）；短行（标题、目录、名单、段末）照原样
enum PDFText {
    /// 一行至少这么宽（汉字算 2、字母算 1）才可能是写满了换的行
    private static let minFullWidth = 30
    /// 系统自带的换算认不了的简体部首
    private static let radicals: [Unicode.Scalar: Unicode.Scalar] = [
        "⺠": "民", "⻅": "见", "⻈": "讠", "⻉": "贝", "⻋": "车", "⻐": "钅", "⻓": "长", "⻔": "门", "⻘": "青",
        "⻙": "韦", "⻚": "页", "⻛": "风", "⻜": "飞", "⻝": "食", "⻠": "饣", "⻢": "马", "⻣": "骨", "⻤": "鬼",
        "⻥": "鱼", "⻦": "鸟", "⻧": "卤", "⻨": "麦", "⻩": "黄", "⻬": "齐", "⻮": "齿", "⻰": "龙",
    ]

    static func clean(_ raw: String) -> String {
        let lines = usualCharacters(raw).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let widths = lines.filter { !$0.isEmpty }.map(width).sorted()
        guard !widths.isEmpty else { return "" }
        // 这一页写满的一行有多宽：照第 90 百分位（个别特别长的网址不算数）
        let full = widths[Int((Double(widths.count - 1) * 0.9).rounded(.up))]
        let wrapAt = max(minFullWidth, full * 85 / 100)
        var result: [String] = []
        var wrapped = false
        for line in lines {
            if line.isEmpty {
                wrapped = false
                continue
            }
            if wrapped, let last = result.last {
                result[result.count - 1] = joined(last, line)
            } else {
                result.append(line)
            }
            wrapped = width(line) >= wrapAt
        }
        return result.joined(separator: "\n")
    }

    private static func usualCharacters(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar.value {
            // 字库坏的 PDF 会取出控制字符（空字会把存进库的字从那里截断）；换行、制表符留着
            case 0x00 ... 0x08, 0x0E ... 0x1F:
                continue
            case 0x2E80 ... 0x2FDF, 0xF900 ... 0xFAFF, 0x2F800 ... 0x2FA1F, 0xFB00 ... 0xFB06:
                if let usual = radicals[scalar] {
                    result.append(usual)
                } else {
                    result.append(contentsOf: String(scalar).precomposedStringWithCompatibilityMapping.unicodeScalars)
                }
            default:
                result.append(scalar)
            }
        }
        return String(result)
    }

    /// 汉字、假名、全角标点：它们之间换行不补空格，显示起来占两格
    private static func isWide(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x2E80 ... 0x9FFF, 0xF900 ... 0xFAFF, 0xFF00 ... 0xFF60, 0xFFE0 ... 0xFFE6, 0x20000 ... 0x3FFFF: true
        default: false
        }
    }

    private static func width(_ line: String) -> Int {
        line.unicodeScalars.reduce(0) { $0 + (isWide($1) ? 2 : 1) }
    }

    /// 把换行两边接起来：有一边是汉字的直接接；拆开的英文词去掉连字符；别的补一个空格
    private static func joined(_ first: String, _ second: String) -> String {
        guard let end = first.unicodeScalars.last, let start = second.unicodeScalars.first else { return first + second }
        if isWide(end) || isWide(start) { return first + second }
        if "-\u{2010}\u{00AD}".unicodeScalars.contains(end), first.dropLast().last?.isLetter == true, second.first?.isLowercase == true {
            return String(first.dropLast()) + second
        }
        return first + " " + second
    }
}
