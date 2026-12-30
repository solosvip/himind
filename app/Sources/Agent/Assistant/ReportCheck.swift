import Foundation

/// 写好的报告逐句核对（助手第 06 张）：照抄的原话回原文里找，找得到的换成原文里那一句；写着的数在它引的那几条里有没有；一整段没写出处的。
/// 对不上的先让 AI 重写那几句（redo），还对不上就去掉（settled）。对不对得上只由程序说了算。
struct ReportCheck: Sendable {
    /// 交给它读过的一条
    struct Source: Sendable {
        /// 收藏的全文，原话在里面找；知识库、提示词只认编号，不用抄原话
        let finder: QuoteFinder?
        /// 交过去的那些字里有哪些数，日子不算：数会换单位认，「10 月」的 10 当成 10 周，编的「70 天」就混过去了
        private let numerals: SettleNumerals
        /// 连日子一起。只给「10 月 22 日」「2026 年」这种说日子的认
        private let days: SettleNumerals

        /// asked 是他问的那句：里面写着的数也算有来处
        init(full: String?, given: String, asked: String) {
            finder = full.map(QuoteFinder.init)
            days = SettleNumerals(given + "\n" + asked)
            numerals = SettleNumerals(given.replacing(/[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}(?:[ T][0-9]{1,2}:[0-9]{2})?/, with: " ") + "\n" + asked)
        }

        /// 这一句里哪几个数没有来处
        func unknown(in text: String) -> [String] {
            numerals.unknown(in: text).filter { $0.prefixMatch(of: /[0-9]{4}\s?[-\/年]|[0-9]{1,2}\s?[月日号]/) == nil || !days.unknown(in: $0).isEmpty }
        }
    }

    /// 对不上的一句
    struct Fault: Equatable, Sendable {
        /// 整份报告里第几句
        let at: Int
        let sentence: String
        let why: [String]
        /// 只是没写出处：别的都对
        var bare = false
    }

    let sources: [String: Source]
    /// 改一段的时候：他自己补充的话不用写出处，写明是他说的
    var told = false

    /// 核对一遍：回换好原话的正文，和对不上的几句
    func run(_ report: ReportText) -> (report: ReportText, faults: [Fault]) {
        var report = report, faults: [Fault] = [], at = 0
        let cited = report.blocks.map { block in ReportText.texts(in: block).flatMap { AssistantCites.all(in: $0).map(\.key) } }
        report.rewrite { text, place in
            let units = Self.sentences(text)
            let bare = AssistantCites.all(in: text).isEmpty && Self.needsSource(text, place) && !(told && text.contains(Self.told))
            return units.enumerated().map { index, unit in
                defer { at += 1 }
                var (unit, why) = quoted(unit)
                why += numbers(in: unit, cited[place.block])
                let unsourced = bare && index == units.count - 1 && why.isEmpty
                if unsourced { why = ["这一段没写凭哪一条的哪句话"] }
                if !why.isEmpty { faults.append(.init(at: at, sentence: unit.trimmingCharacters(in: .whitespacesAndNewlines), why: why, bare: unsourced)) }
                return unit
            }.joined()
        }
        return (report, faults)
    }

    /// 重写过的换上去：nil 是它自己说去掉。开头那一段说去掉的先留着，再核对一回，去不去掉照 settled
    static func redone(_ report: ReportText, _ new: [Int: String?]) -> ReportText {
        change(report) { at, place, unit in
            guard let said = new[at] else { return unit }
            return said ?? (place.block == 0 ? unit : nil)
        }
    }

    /// 还对不上的几句去掉。开头那一段没写出处的留着：没有它，这份报告就没有答话
    static func settled(_ report: ReportText, without faults: [Fault]) -> ReportText {
        let wrong = Dictionary(faults.map { ($0.at, $0) }, uniquingKeysWith: { a, _ in a })
        return change(report) { at, place, unit in
            guard let fault = wrong[at] else { return unit }
            return fault.bare && place.block == 0 ? unit : nil
        }
    }

    /// 引了别的哪一条的那几句拿掉
    static func citing(only known: Set<String>, _ report: ReportText) -> ReportText {
        change(report) { _, _, unit in AssistantCites.all(in: unit).allSatisfy { known.contains($0.key) } ? unit : nil }
    }

    // MARK: - 一句里

    /// 照抄的原话对一遍，对得上的换成原文里那一句
    private func quoted(_ unit: String) -> (String, why: [String]) {
        var why: [String] = []
        let checked = AssistantCites.rewritten(unit) { cite in
            guard let source = sources[cite.key] else {
                why.append("没有给过你编号 \(cite.key)")
                return cite
            }
            guard let finder = source.finder else { return .init(key: cite.key) }
            guard let quote = cite.quote else {
                why.append("\(cite.key) 后面没有照抄原话")
                return cite
            }
            guard let place = finder.kept(quote) else {
                why.append("「\(quote)」在 \(cite.key) 里找不到")
                return cite
            }
            return .init(key: cite.key, quote: place.text)
        }
        return (checked, why)
    }

    /// 写着的数，引的那几条里都没有；这一块一条都没引的，和全部材料比
    private func numbers(in unit: String, _ cited: [String]) -> [String] {
        let plain = AssistantCites.bare(unit)
        guard plain.contains(where: \.isNumber), !plain.contains(Self.reckoned) else { return [] }
        let near = Set(cited).compactMap { sources[$0] }, all = near.isEmpty ? Array(sources.values) : near
        guard let first = all.first else { return [] }
        let unknown = all.dropFirst().reduce(first.unknown(in: plain)) { left, one in
            guard !left.isEmpty else { return left }
            let more = Set(one.unknown(in: plain))
            return left.filter(more.contains)
        }
        return unknown.map { "「\($0)」在引的那几条里没有" }
    }

    /// 自己算出来的数，它要写上这几个字
    static let reckoned = "算下来"
    /// 用户自己补充的，写上这几个字
    static let told = "你说的"

    /// 这一段要不要写出处：说没弄清的、引出下面几点的、表格里的、图下面的不用
    private static func needsSource(_ text: String, _ place: ReportText.Place) -> Bool {
        guard !place.unsettled, place.kind == .text || place.kind == .item else { return false }
        return text.count >= 12 && !(text.last.map { "：:".contains($0) } ?? true)
    }

    // MARK: - 一句句

    private static func change(_ report: ReportText, _ change: (Int, ReportText.Place, String) -> String?) -> ReportText {
        var report = report, at = 0
        report.rewrite { text, place in
            var units: [String] = [], cut = false
            for unit in sentences(text) {
                let new = change(at, place, unit)
                at += 1
                if let new { units.append(new) } else { cut = true }
            }
            guard cut else { return units.joined() }
            // 去掉的在末尾：前面那句的分号换成句号
            let left = units.joined().trimmingCharacters(in: .whitespacesAndNewlines)
            if left.isEmpty { return place.kind == .cell ? "没写到" : "" }
            return left.last.map { "；;".contains($0) } == true && place.kind != .cell ? left.dropLast() + "。" : left
        }
        return report.trimmed
    }

    /// 一段字拆成一句句，接起来和原来一字不差。跟在句号后面的记号归前面那句；记号里的标点不算
    static func sentences(_ text: String) -> [String] {
        var units: [String] = [], start = text.startIndex, at = text.startIndex, ended = false
        while at < text.endIndex {
            let rest = text[at...]
            if rest.hasPrefix("[["), let close = rest.range(of: "]]") {
                at = close.upperBound
                continue
            }
            let letter = text[at], stop = "。！？!?；;\n".contains(letter)
            if ended, !stop, !letter.isWhitespace, !"」』”’）)】".contains(letter) {
                units.append(String(text[start..<at]))
                (start, ended) = (at, false)
            }
            if stop { ended = true }
            at = text.index(after: at)
        }
        if start < text.endIndex { units.append(String(text[start...])) }
        return units
    }
}

extension ReportText {
    /// 去掉几句以后空了的几样一起去掉：没字的段落、一步、整行没写到的表格，底下什么都没有的小标题
    var trimmed: ReportText {
        let kept = blocks.compactMap { block -> Block? in
            switch block {
            case .heading(let text): return text.isEmpty ? nil : block
            case .text(let text): return text.isEmpty ? nil : block
            case .list(let items, let ordered):
                let left = items.filter { !$0.text.isEmpty }
                return left.isEmpty ? nil : .list(left, ordered: ordered)
            case .table(let head, let rows):
                let left = rows.filter { row in row.dropFirst().contains { !$0.isEmpty && $0 != "没写到" } }
                return left.isEmpty ? nil : .table(head: head, rows: left)
            case .figures(let figures): return figures.isEmpty ? nil : block
            }
        }
        return .init(blocks: kept.enumerated().filter { index, block in
            guard case .heading = block else { return true }
            guard index + 1 < kept.count else { return false }
            if case .heading = kept[index + 1] { return false }
            return true
        }.map(\.element))
    }
}
