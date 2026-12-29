import Foundation
import Shared

/// 一条外文提示词怎么切开交给模型翻、翻完怎么接成中文（提示词第 08 张）。只算，不问模型（PromptTranslation 问）。
/// - 切：时间段的头尾、空一行的地方切开，天生一段对一段；一截太长的再按行切。可替换的几个字里不切。
/// - 照原样接回去、不发的：两截中间的空白、一行末尾的参数（「--ar 16:9 --v 7」）、代码、JSON 里引号外面的（PromptJSON）、没有话的、已经是中文的。
/// - 可替换的几个字套上记号（⟦0|[产品]⟧）连句子一起翻，回来照记号认出挪到了哪；同一个名字只有一种译法，外面的括号照原文的。
struct PromptSheet: Sendable {
    /// 从头到尾一截接一截，合起来就是整条
    private enum Part: Sendable {
        /// 照原文抄
        case kept(Range<Int>)
        /// 原文第几处可替换，前后都是照抄的
        case slot(Int)
        /// 交给模型翻
        case sent(Chunk)
    }

    private struct Chunk: Sendable {
        let range: Range<Int>
        let piece: Translator.Piece
        /// 在 JSON 的引号里：换行、引号都带着反斜杠
        let quoted: Bool
        /// 里面有原文第几处可替换
        let slots: [Int]
    }

    /// 译文里的一小截；slot 是原文第几处可替换，words 那时是模型给它的叫法
    private struct Run {
        var words: String
        var slot: Int?
    }

    /// 一截最长几个字：再长的按行切开
    static let longest = 2000

    private let units: [UInt16]
    private let slots: [Range<Int>]
    private let segments: [PromptAPI.Segment]
    private var parts: [Part] = []

    init(_ text: String, slots: [PromptAPI.Span], segments: [PromptAPI.Segment]) {
        (units, self.segments) = (Array(text.utf16), segments)
        self.slots = slots.map { $0.at..<($0.at + $0.length) }
        let code = Self.code(text), blocks = PromptJSON.blocks(units).filter { one in !code.contains(where: one.range.overlaps) }
        // JSON 里、可替换的几个字中间，不照空行、换行、参数切
        let values = blocks.flatMap(\.values), sealed = blocks.map(\.range) + self.slots
        func open(_ at: Int) -> Bool { !sealed.contains { $0.lowerBound < at && at < $0.upperBound } }
        // 大括号写坏了的 JSON 断成几块，块和块中间剩下键名
        let loose = Self.matches(Self.parameters, in: text) + (blocks.isEmpty ? [] : Self.matches("\"[^\"\\\\\\n]+\"\\s*:", in: text))
        let fixed = code + blocks.map(\.range) + loose.map { $0[0] }.filter { open($0.lowerBound) && open($0.upperBound) }
        let gaps = Self.matches("\\n[ \\t\\r]*\\n", in: text).map { $0[0].lowerBound }.filter(open)
        let lines = units.indices.filter { units[$0] == 10 && open($0) }
        let edges = segments.flatMap { [$0.at, $0.at + $0.length] } + (fixed + values.map(\.range)).flatMap { [$0.lowerBound, $0.upperBound] }
        let stops = Set([0, units.count] + edges + gaps).sorted()
        for (from, to) in zip(stops, stops.dropFirst()) {
            let value = values.first { $0.range.lowerBound <= from && to <= $0.range.upperBound }
            let copied = value == nil && fixed.contains { $0.lowerBound <= from && to <= $0.upperBound }
            for range in cut(from..<to, at: lines) { copied ? keep(range) : send(range, value) }
        }
    }

    /// 原文是不是外文，能不能看中文。比平常认中文宽一些：行尾那串参数里的词不算字（「一只猫 --ar 16:9 --v 7」），中文里夹一两句日文台词的照样是中文。
    /// 名单一次要认几百条：长的只看开头，汉字没有词多的才去掉参数再数一遍
    static func isForeign(_ text: String) -> Bool {
        let head = text.unicodeScalars.prefix(2000), all = ChineseText.tally(head)
        guard all.han > 0, all.kana * 4 < all.han else { return true }
        return all.han <= all.words && !ChineseText.isChinese(withoutParameters(String(String.UnicodeScalarView(head))))
    }

    private var chunks: [Chunk] { parts.compactMap { if case .sent(let chunk) = $0 { chunk } else { nil } } }
    /// 要交给模型的几截；一截都没有的是用不着翻
    var pieces: [Translator.Piece] { chunks.map(\.piece) }

    // MARK: - 切

    /// 一行末尾的参数：「--ar 16:9 --style raw --v 7」，「--no 模糊，变形」后面那一串也算。一句话中间的「lint --quiet stays silent」不是
    private static let parameters = "(?m)(?:^|(?<=[ \\t]))"
        + "(?:--(?:no|neg|negative(?:[-_]prompt)?)\\b[^\\n]*|--[A-Za-z][\\w-]*(?:(?:=|[ \\t]+)(?!--)\\S+)?[ \\t]*)+$"
    /// 1 是打头那几个反引号，2 是写明的哪种，3 是框里的，4 是收尾那一行
    private static let fences = "(?m)^[ \\t]*(`{3,}|~{3,})([^\\n`]*)\\n?([\\s\\S]*?)(^[ \\t]*\\1[^\\n]*$|\\z)"
    private static let languages: Set<String> = [
        "css", "scss", "less", "html", "vue", "svelte", "jsx", "tsx", "js", "javascript", "ts", "typescript", "py", "python", "swift", "java", "kotlin", "go",
        "rust", "c", "cpp", "c++", "cs", "csharp", "php", "rb", "ruby", "sql", "sh", "bash", "zsh", "shell", "glsl", "lua", "diff",
    ]

    private static func withoutParameters(_ text: String) -> String {
        var units = Array(text.utf16)
        for one in matches(parameters, in: text).reversed() { units.removeSubrange(one[0]) }
        return String(decoding: units, as: UTF16.self)
    }

    /// 代码框里照抄的：写明是哪种代码的整块；别的框里装的常常就是提示词，只有头尾那两行
    private static func code(_ text: String) -> [Range<Int>] {
        let units = Array(text.utf16)
        return matches(fences, in: text).flatMap { one -> [Range<Int>] in
            let kind = String(decoding: units[one[2]], as: UTF16.self).split(whereSeparator: \.isWhitespace).first?.lowercased() ?? ""
            return languages.contains(kind) ? [one[0]] : [one[0].lowerBound..<one[3].lowerBound, one[4]]
        }
    }

    /// 每一处对上的：0 是整处，往后是一个个括号
    private static func matches(_ pattern: String, in text: String) -> [[Range<Int>]] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { n in
                let range = match.range(at: n)
                return range.location == NSNotFound ? 0..<0 : range.location..<(range.location + range.length)
            }
        }
    }

    /// 太长的在换行的地方切开，每一截尽量装满。照宽度硬折的，一句话中间也有换行：前面不太远处有一句说完了的，切在那儿
    private func cut(_ range: Range<Int>, at lines: [Int]) -> [Range<Int>] {
        guard range.count > Self.longest else { return [range] }
        var out: [Range<Int>] = [], from = range.lowerBound, last = from, whole = from
        for stop in lines.filter({ range.contains($0) }) + [range.upperBound] {
            while stop - from > Self.longest, last > from {
                let at = whole - from > Self.longest / 2 ? whole : last
                out.append(from..<at)
                from = at
            }
            last = stop
            if ends(stop) { whole = stop }
        }
        return out + [from..<range.upperBound]
    }

    /// 在这儿换行时一句说完了，或者后面另起一条
    private func ends(_ line: Int) -> Bool {
        let blank: (UInt16) -> Bool = { [32, 9, 13].contains($0) }
        guard let before = units[..<line].last(where: { !blank($0) }), let after = units.dropFirst(line + 1).first(where: { !blank($0) }) else { return true }
        return ".!?:;。！？：；)）]】\"”".utf16.contains(before) || "-*•#>|".utf16.contains(after)
    }

    private mutating func keep(_ range: Range<Int>) {
        var at = range.lowerBound
        for n in inside(range) {
            if at < slots[n].lowerBound { parts.append(.kept(at..<slots[n].lowerBound)) }
            parts.append(.slot(n))
            at = slots[n].upperBound
        }
        if at < range.upperBound { parts.append(.kept(at..<range.upperBound)) }
    }

    private mutating func send(_ range: Range<Int>, _ value: PromptJSON.Value?) {
        let core = Self.trimmed(range, units, quoted: value != nil), plain = words(core)
        guard !Self.isCode(plain), !ChineseText.isChinese(plain) else { return keep(range) }
        // 本来就写着这两个记号的，分不清哪个是自己套的：不套，里面可替换的也就不标了
        let held = plain.contains { "⟦⟧".contains($0) } ? [] : inside(core)
        var asked = "", at = core.lowerBound
        for n in held {
            asked += words(at..<slots[n].lowerBound) + "⟦\(n)|\(words(slots[n]))⟧"
            at = slots[n].upperBound
        }
        asked += words(at..<core.upperBound)
        keep(range.lowerBound..<core.lowerBound)
        parts.append(.sent(.init(range: core, piece: .init(id: String(parts.count), text: value == nil ? asked : PromptJSON.opened(asked), note: value?.key),
                                 quoted: value != nil, slots: held)))
        keep(core.upperBound..<range.upperBound)
    }

    /// 前后的空白去掉；在 JSON 的引号里，写成「\n」的换行也是空白
    private static func trimmed(_ range: Range<Int>, _ units: [UInt16], quoted: Bool) -> Range<Int> {
        let blank: (UInt16) -> Bool = { $0 == 32 || (9...13).contains($0) || $0 == 0xA0 || $0 == 0x3000 }
        let escape: (Int) -> Bool = { at in
            quoted && at >= range.lowerBound && at + 1 < range.upperBound && units[at] == 0x5C && [0x6E, 0x72, 0x74].contains(units[at + 1])
        }
        var (from, to) = (range.lowerBound, range.upperBound)
        while from < to, blank(units[from]) || escape(from) { from += blank(units[from]) ? 1 : 2 }
        while to > from, blank(units[to - 1]) || (to - 2 >= from && escape(to - 2)) { to -= blank(units[to - 1]) ? 1 : 2 }
        return from..<to
    }

    /// 整个在这一截里的可替换处
    private func inside(_ range: Range<Int>) -> [Int] {
        slots.indices.filter { range.lowerBound <= slots[$0].lowerBound && slots[$0].upperBound <= range.upperBound && !range.isEmpty }
    }

    private func words(_ range: Range<Int>) -> String { String(decoding: units[range], as: UTF16.self) }

    /// 代号、数值、网址这些，翻不翻都是它自己：「N」「16:9」「image_1」「85mm」
    static func isCode(_ text: String) -> Bool {
        if text.count(where: \.isLetter) < 2, !ChineseText.hasHan(text), !ChineseText.hasKana(text) { return true }
        return text.wholeMatch(of: /[A-Za-z0-9_.#:\/%°×\\-]+/) != nil && text.contains(/[0-9_#]|:\/\//)
    }

    // MARK: - 接

    /// 回来的字里丢了记号的那几截：单独再问一回
    func lost(in said: [String: String]) -> [Translator.Piece] {
        chunks.filter { !Set(runs(said, $0).compactMap(\.slot)).isSuperset(of: $0.slots) }.map(\.piece)
    }

    /// 接成整条中文。没翻的几截照原文；丢了记号的在译文里找那几个字，找不着的不标
    func joined(_ said: [String: String]) -> PromptAPI.Chinese {
        let names = self.names(said)
        var text = "", count = 0, places: [PromptAPI.Chinese.Slot] = [], starts: [Int: Int] = [:]
        func write(_ words: String, slot: Int? = nil) {
            let length = words.utf16.count
            if let slot { places.append(.init(at: count, length: length, of: slot)) }
            text += words
            count += length
        }
        for part in parts {
            switch part {
            case .kept(let range):
                starts[range.lowerBound] = count
                write(words(range))
            case .slot(let n):
                starts[slots[n].lowerBound] = count
                write(names[words(slots[n])] ?? words(slots[n]), slot: n)
            case .sent(let chunk):
                starts[chunk.range.lowerBound] = count
                for run in found(runs(said, chunk), chunk, names) { write(chunk.quoted ? PromptJSON.closed(run.words) : run.words, slot: run.slot) }
            }
        }
        starts[units.count] = count
        let kept = segments.compactMap { one -> PromptAPI.Segment? in
            guard let from = starts[one.at], let to = starts[one.at + one.length], from < to else { return nil }
            return .init(start: one.start, end: one.end, at: from, length: to - from)
        }
        return .init(text: text, slots: places, segments: kept.count == segments.count ? kept : [])
    }

    /// 可替换的几个字，原文的叫法 → 中文的叫法：同一个名字用头一回翻的
    private func names(_ said: [String: String]) -> [String: String] {
        chunks.reduce(into: [:]) { names, chunk in
            for run in runs(said, chunk) {
                if let n = run.slot, names[words(slots[n])] == nil { names[words(slots[n])] = Self.named(words(slots[n]), run.words) }
            }
        }
    }

    /// 只换里面的字，外面的括号照原文；代号不换
    static func named(_ original: String, _ said: String) -> String {
        let brackets: (Character) -> Bool = { "[]{}<>()【】（）「」『』《》〈〉\"“”".contains($0) || $0.isWhitespace }
        func core(_ text: String) -> String { String(text.drop(while: brackets).reversed().drop(while: brackets).reversed()) }
        let inner = core(original), words = core(said)
        guard !words.isEmpty, !isCode(inner), let range = original.range(of: inner) else { return original }
        return original.replacingCharacters(in: range, with: words)
    }

    /// 回来的这一截拆成一小截一小截。这一截里没有的号不认，坏了的记号去掉，里面的字留着
    private func runs(_ said: [String: String], _ chunk: Chunk) -> [Run] {
        let text = said[chunk.piece.id] ?? chunk.piece.text
        guard !chunk.slots.isEmpty else { return [.init(words: text)] }
        var runs: [Run] = [], at = text.startIndex
        func add(_ words: Substring) {
            let plain = words.replacing(/⟦\s*\d*\s*[|｜]?/, with: "").replacing("⟧", with: "")
            if !plain.isEmpty { runs.append(.init(words: String(plain))) }
        }
        for match in text.matches(of: /⟦\s*(\d+)\s*[|｜]([^⟦⟧]*)⟧/) {
            add(text[at..<match.range.lowerBound])
            if let n = Int(match.output.1), chunk.slots.contains(n) { runs.append(.init(words: String(match.output.2), slot: n)) } else { add(match.output.2) }
            at = match.range.upperBound
        }
        add(text[at...])
        return runs
    }

    /// 可替换的几个字换成定下来的叫法；丢了记号的，照中文的叫法、原文的叫法在字里找
    private func found(_ runs: [Run], _ chunk: Chunk, _ names: [String: String]) -> [Run] {
        var runs = runs
        for index in runs.indices { if let n = runs[index].slot { runs[index].words = names[words(slots[n])] ?? words(slots[n]) } }
        for n in chunk.slots where !runs.contains(where: { $0.slot == n }) {
            let name = words(slots[n])
            for wanted in [names[name] ?? name, name] {
                guard let index = runs.firstIndex(where: { $0.slot == nil && $0.words.contains(wanted) }) else { continue }
                let words = runs[index].words, range = words.range(of: wanted)!
                runs.replaceSubrange(index...index, with: [.init(words: String(words[..<range.lowerBound])), .init(words: names[name] ?? name, slot: n),
                                                           .init(words: String(words[range.upperBound...]))])
                break
            }
        }
        return runs
    }
}
