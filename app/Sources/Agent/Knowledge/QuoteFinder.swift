import Foundation

/// 原话回全文里核对。收的时候（exact）：整句比；不行去掉空白、统一标点和全角半角再比；还对不上就是 AI 自己改过，不收。
/// 原文后来变了（find）：先照上面找；找不到就靠「原话前后各 32 字」夹，再拿原话里的四个字一段去撞。前后文对得上时六成像就算它，
/// 对不上要八成半，不然会把别的句子当成它（2026-12-23 拿 580 句各改四种样子量的：该认出的认对 99%，该没有的认对 96%）。
/// 一份全文压一遍，几十句原话共用。
struct QuoteFinder {
    /// 一处：现在那句是什么、前后各 32 字
    struct Place: Equatable {
        let text: String
        let before: String
        let after: String
    }

    static let context = 32

    private let scalars: [Unicode.Scalar]
    private let text: Squeezed

    init(_ text: String) {
        scalars = Array(text.unicodeScalars)
        self.text = Squeezed(scalars)
    }

    /// 收的时候：找得到就回原文里的那一句（空白、标点照原文的）
    func exact(_ quote: String) -> Place? { span(quote).map { place($0.lowerBound, $0.upperBound) } }

    /// AI 交来的一句原话，要存的那份：原文里的那一句（空白、标点照原文的）；在外面多包了一对引号的，去掉再找
    func kept(_ quote: String) -> KeptQuote? {
        let quote = quote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !quote.isEmpty else { return nil }
        var place = exact(quote)
        if place == nil, quote.count > 2, let pair = ["「」", "“”", "\"\"", "『』", "‘’"].first(where: { quote.first == $0.first && quote.last == $0.last }) {
            place = exact(String(quote.dropFirst().dropLast()).trimmingCharacters(in: CharacterSet(charactersIn: pair)))
        }
        return place.map { KeptQuote(text: $0.text, before: $0.before, after: $0.after) }
    }

    /// AI 抄错了一两个字的一句：回原文里真有的那一句，头尾对齐到标点。里面的数、「不」「没」这些字对不上的不认
    func near(_ quote: String) -> KeptQuote? {
        guard case (.changed, let now?) = find(quote, before: "", after: ""), let found = span(now) else { return nil }
        func edge(_ at: Int) -> Int {
            let spots = (max(0, at - 4)...min(scalars.count, at + 4)).filter { $0 == 0 || $0 == scalars.count || Self.stops.contains(scalars[$0 - 1]) }
            return spots.min { abs($0 - at) < abs($1 - at) } ?? at
        }
        let start = edge(found.lowerBound)
        var end = edge(found.upperBound)
        // 断在逗号上的，不带那个逗号
        if end > start, "，、；：,;:".unicodeScalars.contains(scalars[end - 1]) { end -= 1 }
        guard start < end else { return nil }
        let place = place(start, end)
        guard Self.alike(quote, place.text) >= 0.85, Self.turns(quote) == Self.turns(place.text) else { return nil }
        return KeptQuote(text: place.text, before: place.before, after: place.after)
    }

    private static let stops = Set("，。！？；：、,.!?;:\n".unicodeScalars)

    /// 差一个意思就变了的：数、「不」「没」
    private static func turns(_ text: String) -> [String] { text.matches(of: /[0-9]+|[一二两三四五六七八九十百千万亿]+|[不没无未非别勿]/).map { String($0.output) } }

    /// 这一句在原文第几个字到第几个字（照 unicodeScalars 数）
    func span(_ quote: String) -> Range<Int>? {
        let whole = Array(quote.unicodeScalars)
        if let start = Self.first(whole, in: scalars) { return start..<(start + whole.count) }
        let squeezed = Squeezed(whole).letters
        guard squeezed.count > 1, let start = Self.first(squeezed, in: text.letters) else { return nil }
        return text.at[start]..<(text.at[start + squeezed.count - 1] + 1)
    }

    /// 原文变了以后：还在是 found；字改了但认得出是 changed，now 是现在那句；没有了是 missing
    func find(_ quote: String, before: String, after: String) -> (state: Knowledge.Quote.State, now: String?) {
        if exact(quote) != nil { return (.found, nil) }
        let q = Squeezed(Array(quote.unicodeScalars)).letters
        let head = Squeezed(Array(before.unicodeScalars)).letters, tail = Squeezed(Array(after.unicodeScalars)).letters
        guard q.count > 1 else { return (.missing, nil) }
        var best: (ratio: Double, range: Range<Int>)?
        func attempt(_ start: Int, _ end: Int) {
            let range = max(0, start)..<max(0, start, min(text.letters.count, end))
            guard range.count >= 2 else { return }
            let ratio = Self.ratio(q[...], text.letters[range])
            if ratio > best?.ratio ?? 0 { best = (ratio, range) }
        }
        // 前后文还在：夹在中间的就是它
        for size in [24, 12, 8] {
            let ends = Self.all(head.suffix(size), in: text.letters).map { $0 + min(size, head.count) }
            let starts = Self.all(tail.prefix(size), in: text.letters)
            for start in ends {
                for end in starts where end > start && end - start <= 2 * q.count + 20 { attempt(start, end) }
                attempt(start, start + q.count)
            }
            for end in starts { attempt(end - q.count, end) }
            if best?.ratio ?? 0 >= 0.75 { break }
        }
        // 前后文也变了：拿原话里的四个字一段去撞
        if best?.ratio ?? 0 < 0.75 {
            for offset in stride(from: 0, to: max(1, q.count - 3), by: 2) {
                for start in Self.all(q[offset..<min(offset + 4, q.count)], in: text.letters).prefix(60) { attempt(start - offset, start - offset + q.count) }
            }
        }
        guard let best else { return (.missing, nil) }
        let near = Self.alike(head.suffix(16), text.letters[max(0, best.range.lowerBound - 16)..<best.range.lowerBound])
            || Self.alike(tail.prefix(16), text.letters[best.range.upperBound..<min(text.letters.count, best.range.upperBound + 16)])
        guard best.ratio >= (near ? 0.6 : 0.85) + (q.count < 12 ? 0.1 : 0) else { return (.missing, nil) }
        return (.changed, place(text.at[best.range.lowerBound], text.at[best.range.upperBound - 1] + 1).text)
    }

    private func place(_ start: Int, _ end: Int) -> Place {
        Place(text: Self.string(scalars[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines),
              before: Self.string(scalars[max(0, start - Self.context)..<start]),
              after: Self.string(scalars[end..<min(scalars.count, end + Self.context)]))
    }

    private static func string(_ scalars: ArraySlice<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    // MARK: - 压：去掉空白，标点、全角半角、大小写都统一

    struct Squeezed {
        private(set) var letters: [UInt32] = []
        /// 每个字在原来第几个
        private(set) var at: [Int] = []

        private static let marks: [Unicode.Scalar: Unicode.Scalar] = [
            "“": "\"", "”": "\"", "「": "\"", "」": "\"", "‘": "'", "’": "'", "，": ",", "。": ".", "：": ":", "；": ";", "！": "!", "？": "?",
            "（": "(", "）": ")", "、": ",", "–": "-", "—": "-",
        ]

        init(_ scalars: [Unicode.Scalar]) {
            letters.reserveCapacity(scalars.count)
            at.reserveCapacity(scalars.count)
            // 汉字、小写英文、数字直接放；别的才去查，查过的记着
            var known: [Unicode.Scalar: [UInt32]] = [:]
            for (index, scalar) in scalars.enumerated() {
                let value = scalar.value
                if (0x4E00...0x9FFF).contains(value) || (97...122).contains(value) || (48...57).contains(value) {
                    letters.append(value)
                    at.append(index)
                    continue
                }
                let plain = known[scalar] ?? Self.plain(scalar)
                known[scalar] = plain
                for letter in plain {
                    letters.append(letter)
                    at.append(index)
                }
            }
        }

        private static func plain(_ scalar: Unicode.Scalar) -> [UInt32] {
            String(marks[scalar] ?? scalar).precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars
                .filter { !$0.properties.isWhitespace && !$0.properties.isDefaultIgnorableCodePoint }.map { (marks[$0] ?? $0).value }
        }
    }

    // MARK: - 找、比

    private static func first<Letter: Equatable>(_ piece: [Letter], in whole: [Letter]) -> Int? {
        guard let lead = piece.first, whole.count >= piece.count else { return nil }
        for start in 0...(whole.count - piece.count) where whole[start] == lead {
            var length = 1
            while length < piece.count, whole[start + length] == piece[length] { length += 1 }
            if length == piece.count { return start }
        }
        return nil
    }

    /// 不到四个字的不找：到处都是
    private static func all(_ piece: ArraySlice<UInt32>, in whole: [UInt32]) -> [Int] {
        let piece = Array(piece)
        guard piece.count >= 4, whole.count >= piece.count else { return [] }
        return (0...(whole.count - piece.count)).filter { start in
            whole[start] == piece[0] && !(1..<piece.count).contains { whole[start + $0] != piece[$0] }
        }
    }

    private static func alike(_ a: ArraySlice<UInt32>, _ b: ArraySlice<UInt32>) -> Bool { !a.isEmpty && ratio(a, b) >= 0.6 }

    /// 两句话有多像（空白、标点先统一掉）
    static func alike(_ a: String, _ b: String) -> Double {
        ratio(Squeezed(Array(a.unicodeScalars)).letters[...], Squeezed(Array(b.unicodeScalars)).letters[...])
    }

    /// 两段有多像：最长的一样的一截，左右两边再各找一截……加起来占两段的几成（和 Python difflib 的 ratio 一个算法，门槛是照它量的）
    static func ratio(_ a: ArraySlice<UInt32>, _ b: ArraySlice<UInt32>) -> Double {
        a.isEmpty && b.isEmpty ? 1 : Double(2 * matched(a, b)) / Double(a.count + b.count)
    }

    private static func matched(_ a: ArraySlice<UInt32>, _ b: ArraySlice<UInt32>) -> Int {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var lengths = [Int](repeating: 0, count: b.count + 1), best = (length: 0, a: 0, b: 0)
        for i in a.indices {
            var last = 0
            for (offset, j) in b.indices.enumerated() {
                let kept = lengths[offset + 1]
                lengths[offset + 1] = a[i] == b[j] ? last + 1 : 0
                last = kept
                if lengths[offset + 1] > best.length { best = (lengths[offset + 1], i, j) }
            }
        }
        guard best.length > 0 else { return 0 }
        return best.length + matched(a[a.startIndex..<(best.a - best.length + 1)], b[b.startIndex..<(best.b - best.length + 1)])
            + matched(a[(best.a + 1)...], b[(best.b + 1)...])
    }
}
