import Foundation

/// 读一份收藏交回来的几样小字，能由程序收拾干净的：条件里混进来的出处、短句里的「没写……」、日子的先后。
enum StudyWords {
    /// 条件：「2026-03-02 存下的群聊里的情况」说的是从哪儿来的，不是什么时候才算数，去掉；别的几截照留
    static func condition(_ text: String) -> String {
        kept(text) { part, _ in !part.contains(/[0-9]{4}\s*[-年].*存下/) && !isUnsaid(part) }
    }

    /// 页上的短句：「没写……」留给整句说。整句话讲的就是没写的，照留
    static func short(_ text: String) -> String {
        let text = text.replacing(/[（(]没写(?![过完好])[^（）()]*[）)]/, with: "")
        guard let first = parts(text).first, !isUnsaid(first.text) else { return text }
        // 「没写是谁，按……认作……」：后面那截是跟着它说的
        return kept(text) { part, dropped in !isUnsaid(part) && !(dropped && part.hasPrefix("按")) }
    }

    /// 两个日子哪个在前，照两边都写到的那一截比：「2026-07」和「2026-07-12」算一样。有一个空着的是 nil
    static func order(_ one: String?, _ other: String?) -> ComparisonResult? {
        guard let one, let other, !one.isEmpty, !other.isEmpty else { return nil }
        let count = min(one.count, other.count), (a, b) = (one.prefix(count), other.prefix(count))
        return a == b ? .orderedSame : a < b ? .orderedAscending : .orderedDescending
    }

    private static func isUnsaid(_ part: String) -> Bool { part.contains(/没写(?![过完好])/) }

    /// 照停顿切开，括号、引号里头的不切；stop 是跟在它前面的那个标点
    private static func parts(_ text: String) -> [(stop: String, text: String)] {
        var parts = [(stop: "", text: "")], depth = 0
        for one in text {
            if "（(「《“".contains(one) { depth += 1 } else if "）)」》”".contains(one) { depth = max(0, depth - 1) }
            if depth == 0, "，；。".contains(one) { parts.append((String(one), "")) } else { parts[parts.count - 1].text.append(one) }
        }
        return parts
    }

    /// 留下的几截接回去；一截都没去掉的照原样。keep 的第二样：它前面那截是不是刚去掉
    private static func kept(_ text: String, _ keep: (String, Bool) -> Bool) -> String {
        var kept: [(stop: String, text: String)] = [], all = 0, dropped = false
        for part in parts(text) {
            all += 1
            dropped = !keep(part.text.trimmingCharacters(in: .whitespaces), dropped)
            if !dropped { kept.append(part) }
        }
        guard kept.count < all else { return text }
        return kept.enumerated().map { $0 == 0 ? $1.text : $1.stop + $1.text }.joined().trimmingCharacters(in: .whitespaces)
    }
}
