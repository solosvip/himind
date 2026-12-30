import Foundation
import Shared

/// 模型报回来的，一样样核对（提示词第 01 张）：行号、开头结尾那几个字、分类、图和视频的号、可替换处、时间段，都要在原文里找得着。
/// 开头结尾对不上的那一条不要（missed）；别的几样不对的，拿掉不对的那一样、这条照留。哪里不对都记在 troubles 里，拿去再问一回。
struct PromptAnswer: Sendable, Equatable {
    typealias Unfit = IntroAnswer.Unfit
    typealias Limits = PromptAsk.Limits

    var found: [PromptFinding] = []
    var missed = 0
    /// 一条都没有：为什么
    var none: String?
    var troubles: [String] = []

    /// made 是前面几块圈出来的。回的不是那个对象，整份不用
    static func read(_ reply: String, of text: PromptText, in range: Range<Int>, categories: [PromptAsk.Category],
                     made: [PromptFinding] = []) throws(Unfit) -> PromptAnswer {
        let said = try IntroAnswer.object(in: reply)
        guard let list = said["prompts"].array else { throw Unfit(why: "没有 prompts 这一项") }
        var answer = PromptAnswer(), heads: [Int: PromptText.Spot] = [:]
        for (index, one) in list.enumerated() {
            var check = Check(text: text, range: range, categories: categories, said: one)
            let title = Check.words(one["title"]), name = "第 \(index + 1) 条" + (title.isEmpty ? "" : "「\(title)」") + "："
            do {
                let finding = try check.finding()
                heads[index + 1] = finding.parts.first?.start
                // 同一段字报了两遍的留先报的
                if !answer.found.contains(where: { $0.same(as: finding) }) { answer.found.append(finding) }
            } catch {
                answer.missed += 1
                answer.troubles.append(name + error.why)
            }
            answer.troubles += check.troubles.map { name + $0 }
        }
        // 它说的「前面第几条」换成那一条的头在哪：没圈准的、说成自己的不算；不是画图的也不算，续集不把上一集收成前一步
        let pictures = answer.found.filter { $0.kind == .image }.compactMap { $0.parts.first?.start }
        let drawn = PromptAsk.drawn(made).map { $0.parts.first?.start }
        func used(_ one: JSONValue) -> PromptText.Spot? {
            guard let n = Check.number(one) else { return nil }
            if one.string?.contains(PromptAsk.drawnMark) == true { return drawn.indices.contains(n - 1) ? drawn[n - 1] : nil }
            return heads[n].flatMap { pictures.contains($0) ? $0 : nil }
        }
        for (index, one) in list.enumerated() {
            guard let head = heads[index + 1], let at = answer.found.firstIndex(where: { $0.parts.first?.start == head }) else { continue }
            let uses = (one["uses"].array ?? []).compactMap(used).filter { $0 != head }
            if !uses.isEmpty { answer.found[at].uses = uses }
        }
        if list.isEmpty { answer.none = Check.words(said["none"]) }
        return answer
    }

    /// 再问那一回只报了改过的几条、或者把本来对的抄错了：上一回对上了、这一回没有的补回来
    func filled(from earlier: PromptAnswer) -> PromptAnswer {
        var whole = self
        let back = earlier.found.filter { one in !found.contains { $0.overlaps(one) || $0.same(as: one) } }
        whole.found += back
        whole.missed = max(0, missed - back.count)
        return whole
    }
}

/// 核对一条
private struct Check {
    typealias Unfit = PromptAnswer.Unfit
    typealias Limits = PromptAnswer.Limits

    let text: PromptText
    let range: Range<Int>
    let categories: [PromptAsk.Category]
    let said: JSONValue
    /// 不对、又不至于整条不要的
    private(set) var troubles: [String] = []

    init(text: PromptText, range: Range<Int>, categories: [PromptAsk.Category], said: JSONValue) {
        (self.text, self.range, self.categories, self.said) = (text, range, categories, said)
    }

    mutating func finding() throws(Unfit) -> PromptFinding {
        guard let kind = PromptAPI.Kind(rawValue: Self.words(said["kind"]).lowercased()) else { throw Unfit(why: "kind 要写 image、video、web、text 里的一个") }
        let parts = try self.parts(said["parts"])
        guard let first = parts.first, let line = text.line(first.start.row) else { throw Unfit(why: "parts 是空的，没说从哪圈到哪") }
        let copied = copy(parts)
        guard copied.contains(where: { !$0.isWhitespace }) else { throw Unfit(why: "圈的地方一个字都没有") }
        var found = PromptFinding(kind: kind, category: category(kind), title: title(copied), line: [.web, .text].contains(kind) ? purpose(kind) : nil,
                                  parts: parts, text: copied)
        found.translation = translation(besides: copied)
        found.model = model()
        found.images = numbers("images", .image)
        found.videos = numbers("videos", .video)
        found.inputs = numbers("references", .image)
        found.references = max(-1, Self.number(said["refs"]) ?? 0)
        if found.references == 0 { found.references = found.inputs.count }
        // 参考图不是照它做出来的
        found.images.removeAll(where: found.inputs.contains)
        let units = Units(copied)
        found.slots = slots(units, other: found.translation ?? "")
        found.segments = kind == .video ? segments(units) : []
        (found.origin, found.quoted) = (line.origin, line.quoted)
        return found
    }

    // MARK: 圈的几截

    private func parts(_ value: JSONValue) throws(Unfit) -> [PromptFinding.Part] {
        var parts: [PromptFinding.Part] = []
        for one in value.array ?? [] {
            guard let from = Self.number(one["from"]) else { throw Unfit(why: "没写从第几行起") }
            let to = Self.number(one["to"]) ?? from
            let start = try spot(Self.words(one["start"]), from, .head), end = try spot(Self.words(one["end"]), to, .tail)
            guard start.before(end) else { throw Unfit(why: "第 \(from) 行到第 \(to) 行，结尾跑到开头前面去了") }
            guard text.line(start.row)?.origin == text.line(end.row)?.origin else { throw Unfit(why: "第 \(from) 行和第 \(to) 行，一个在正文里、一个在图里") }
            parts += text.apart(from: start, to: end).map { .init(start: $0.start, end: $0.end) }
        }
        return parts
    }

    private func spot(_ words: String, _ number: Int, _ edge: PromptText.Edge) throws(Unfit) -> PromptText.Spot {
        switch text.find(words, number: number, edge: edge, in: range) {
        case .spot(let spot): return spot
        case .many(let count): throw Unfit(why: "第 \(number) 行里「\(words)」出现了 \(count) 次，分不出是哪一处，多抄几个字")
        case .none: throw Unfit(why: "第 \(number) 行里找不到「\(words)」，要照抄那一行里的字")
        }
    }

    private func copy(_ parts: [PromptFinding.Part]) -> String {
        parts.map { text.copy(from: $0.start, to: $0.end) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private mutating func translation(besides copied: String) -> String? {
        guard said["other"].array?.isEmpty == false else { return nil }
        do {
            let other = copy(try parts(said["other"]))
            return other.isEmpty || PromptFinding.key(other) == PromptFinding.key(copied) ? nil : other
        } catch {
            troubles.append("other：" + error.why)
            return nil
        }
    }

    // MARK: 写的几个字

    private mutating func category(_ kind: PromptAPI.Kind) -> String {
        let name = Self.words(said["category"])
        if name == PromptAsk.rest || categories.contains(where: { $0.kind == kind && $0.name == name }) { return name }
        troubles.append("分类表里 \(kind.rawValue) 底下没有「\(name)」")
        return PromptAsk.rest
    }

    private mutating func title(_ copied: String) -> String {
        let title = Self.words(said["title"])
        if title.isEmpty {
            troubles.append("没写 title")
            return String(copied.split(whereSeparator: \.isNewline).first?.prefix(Limits.title) ?? "")
        }
        if title.count > Limits.title { troubles.append("title 有 \(title.count) 个字，最多 12 个") }
        return ChineseText.spaced(title)
    }

    private mutating func purpose(_ kind: PromptAPI.Kind) -> String? {
        let line = Self.words(said["line"]), most = kind == .web ? Limits.webLine : Limits.line
        guard !line.isEmpty else {
            troubles.append("没写 line")
            return nil
        }
        if line.count > most { troubles.append("line 有 \(line.count) 个字，最多 \(most) 个") }
        return ChineseText.spaced(line) + (line.last.map { "。！？".contains($0) } == true ? "" : "。")
    }

    /// 原文里找不着的当没写明：不拿它的猜测当真，也不为这个再问一回。写了几个都能用的（「甲 / 乙」）也当没写明
    private func model() -> String? {
        let name = Self.words(said["model"]), quote = Self.words(said["said"])
        guard !name.isEmpty, !name.contains(where: "/、，|".contains) else { return nil }
        let whole = PromptFinding.key(text.numbers.compactMap { text.line($0)?.text }.joined(separator: "\n"))
        func written(_ words: String) -> Bool {
            let key = PromptFinding.key(words)
            return key.count > 1 && whole.contains(key)
        }
        if written(quote) { return Self.numbered(name, as: quote) }
        // 「GPT Image 2」在「GPT Image 2.5」里也找得着，那是另一版
        let longer = name.last?.isNumber == true ? (0...9).flatMap { [name + "\($0)", name + ".\($0)"] } : []
        return written(name) && !longer.contains(where: written) ? name : nil
    }

    /// 版本号照原文：原文写 2.5、它报成 2 的，写 2.5。两边都只有一个数字才改；丢了点的（「25」和「2.5」）是同一个，不改
    static func numbered(_ name: String, as quote: String) -> String {
        let version = /\d+(?:[.,]\d+)*/
        let ours = name.matches(of: version), theirs = quote.matches(of: version)
        guard ours.count == 1, theirs.count == 1 else { return name }
        let right = theirs[0].output.replacing(",", with: ".")
        return ours[0].output.filter(\.isNumber) == right.filter(\.isNumber) ? name : name.replacingCharacters(in: ours[0].range, with: right)
    }

    // MARK: 图、视频

    private mutating func numbers(_ field: String, _ kind: PromptText.Medium.Kind) -> [Int] {
        var kept: [Int] = []
        for one in said[field].array ?? [] {
            let n = Self.number(one) ?? 0
            if text.media.contains(where: { $0.kind == kind && $0.n == n }) {
                if !kept.contains(n) { kept.append(n) }
            } else {
                troubles.append("\(field) 里的 \(n) 不对，原文里没有〔\(kind == .image ? "图" : "视频") \(n)〕")
            }
        }
        return kept
    }

    // MARK: 可替换处、时间段

    /// 抄好的字，和每个字在 UTF-16 里从第几个起（网页照它认位置）
    private struct Units {
        let text: String
        let at: [Int]

        init(_ text: String) {
            self.text = text
            var at = [0]
            for scalar in text.unicodeScalars { at.append(at[at.count - 1] + UTF16.width(scalar)) }
            self.at = at
        }

        func span(_ range: Range<Int>) -> PromptAPI.Span { .init(at: at[range.lowerBound], length: at[range.upperBound] - at[range.lowerBound]) }
    }

    /// 同一处在字里出现几次就标几次：换一个，几处一起换。只在另一份里有的不用标
    private mutating func slots(_ units: Units, other: String) -> [PromptAPI.Span] {
        var spans: [PromptAPI.Span] = []
        for slot in (said["slots"].array ?? []).map(Self.words) where !slot.isEmpty {
            let places = slot.count > Limits.slot ? [] : PromptText.places(of: slot, in: units.text)
            if places.isEmpty, !other.contains(slot) { troubles.append("slots 里的「\(slot.prefix(30))」在圈出来的字里找不到") }
            spans += places.map(units.span)
        }
        // 重着的留大的
        return spans.sorted { ($0.at, -$0.length) < ($1.at, -$1.length) }.reduce(into: []) { kept, span in
            if span.at >= kept.last.map({ $0.at + $0.length }) ?? 0 { kept.append(span) }
        }
    }

    /// 时间段。它没标、标错了，字里又认得出一段接一段的，照字里的（PromptBeats），不为这个再问一回
    private mutating func segments(_ units: Units) -> [PromptAPI.Segment] {
        let before = troubles.count
        var beats = marked(units)
        if beats.isEmpty {
            beats = PromptBeats.read(units.text)
            if !beats.isEmpty { troubles.removeSubrange(before...) }
        }
        let ends = PromptBeats.ends(beats.map(\.at), in: Array(units.text.unicodeScalars)), lines = told(beats)
        return beats.indices.map { index in
            let beat = beats[index], span = units.span(beat.at..<ends[index])
            return .init(start: beat.from, end: beat.to, at: span.at, length: span.length, line: lines[index])
        }
    }

    /// 每一段在演什么：一段对一段；多一段少一段的，照从第几秒起对
    private mutating func told(_ beats: [PromptBeats.Beat]) -> [String?] {
        let list = said["segments"].array ?? [], lines = list.map { Self.words($0["line"]) }
        if list.isEmpty, !beats.isEmpty { troubles.append("圈出来的字里分了 \(beats.count) 段，segments 是空的，每段都要写上") }
        if lines.contains(where: \.isEmpty) { troubles.append("segments 里有 \(lines.count(where: \.isEmpty)) 段没写 line") }
        if let long = lines.first(where: { $0.count > Limits.beat }) { troubles.append("segments 里的 line「\(long)」太长，最多 14 个字") }
        return beats.indices.map { index in
            let at = list.count == beats.count ? index : list.firstIndex { Self.seconds($0["from"]) == beats[index].from }
            guard let line = at.map({ lines[$0] }), !line.isEmpty else { return nil }
            return ChineseText.spaced(line.trimmingCharacters(in: CharacterSet(charactersIn: "。，；、 ")))
        }
    }

    /// 它标的：一段接一段往后走的才算；有一段对不上，整个不要。几个镜头各从 0 秒写起的，接着前一个往后加
    private mutating func marked(_ units: Units) -> [PromptBeats.Beat] {
        let list = said["segments"].array ?? []
        guard list.count > 1 else { return [] }
        let scalars = Array(units.text.unicodeScalars)
        var beats: [PromptBeats.Beat] = [], base = 0.0, seen = -1
        for (index, one) in list.enumerated() {
            let words = Self.words(one["start"]), written = (from: Self.seconds(one["from"]) ?? -1, to: Self.seconds(one["to"]) ?? -1)
            // 「第1段 0-15 秒」里面又分「0-3 秒」：外面那层不要
            if let last = beats.last, written.from + base == last.from, written.to + base < last.to { beats.removeLast() }
            if written.from == 0, beats.first?.from == 0, let last = beats.last { base = last.to }
            let from = written.from + base, to = written.to + base
            guard written.from >= 0, to > from, from >= beats.last?.from ?? 0, to > beats.last?.to ?? 0 else {
                troubles.append("第 \(index + 1) 个时间段的秒数没有接着往后走")
                return []
            }
            guard let at = PromptText.places(of: words, in: units.text).first(where: { $0.lowerBound > seen })?.lowerBound else {
                troubles.append("第 \(index + 1) 个时间段的「\(words.prefix(30))」在圈出来的字里找不到")
                return []
            }
            seen = at
            beats.append(.init(from: from, to: to, at: PromptBeats.head(at, in: scalars)))
        }
        return beats.count > 1 ? beats : []
    }

    // MARK: 读几个字

    static func words(_ value: JSONValue) -> String { value.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }

    static func seconds(_ value: JSONValue) -> Double? {
        if case .double(let seconds) = value { return seconds }
        return value.int.map(Double.init) ?? value.string.flatMap { Double($0.filter { $0.isNumber || $0 == "." }) }
    }

    /// 写成「3」「图 3」的也认
    static func number(_ value: JSONValue) -> Int? {
        value.int.map(Int.init) ?? value.string.flatMap { words in words.firstMatch(of: /-?\d+/).flatMap { Int($0.output) } }
    }
}

extension Array where Element: Equatable {
    /// 里面有没有连着的这一段
    func contains(_ piece: [Element]) -> Bool {
        guard let lead = piece.first, count >= piece.count else { return false }
        return (0...(count - piece.count)).contains { self[$0] == lead && self[$0..<($0 + piece.count)].elementsEqual(piece) }
    }
}
