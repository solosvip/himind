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
        /// 「算下来」的拿它里面的数再算一遍
        fileprivate let body: String

        /// asked 是他问的那句：里面写着的数也算有来处
        init(full: String?, given: String, asked: String) {
            finder = full.map(QuoteFinder.init)
            body = full ?? given
            days = SettleNumerals(given + "\n" + asked)
            numerals = SettleNumerals(given.replacing(/[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}(?:[ T][0-9]{1,2}:[0-9]{2})?/, with: " ") + "\n" + asked)
        }

        /// 这一句里哪几个数没有来处，汉字写的也算
        func unknown(in text: String) -> [String] {
            numerals.unknown(in: ReportSums.arabic(text)).filter { one in
                one.prefixMatch(of: /[0-9]{4}\s?[-\/年]|[0-9]{1,2}\s?[月日号]/) == nil || !days.unknown(in: one).isEmpty
            }
        }
    }

    /// 对不上的一句
    struct Fault: Equatable, Sendable {
        /// 整份报告里第几句
        let at: Int
        let sentence: String
        let why: [String]
        /// 字都对，只是去掉记号就读不通：重写不好的，把原话写出来
        var isRough = false
    }

    let sources: [String: Source]
    /// 改一段的时候：他自己补充的话不用写出处，写明是他说的
    var told = false

    /// 核对一遍：回换好原话的正文，和对不上的几句
    func run(_ report: ReportText) -> (report: ReportText, faults: [Fault]) {
        var report = report, faults: [Fault] = [], at = 0
        let texts = report.blocks.map(ReportText.texts), cited = texts.map { $0.flatMap { AssistantCites.all(in: $0).map(\.key) } }
        report.rewrite { text, place in
            // 小数字紧跟着前面的字，两个挨着，中间不空格、不夹逗号
            let text = text.replacing(/\s+\[\[/, with: "[[").replacing(/\]\][，、,]?\s*\[\[/, with: "]][["), units = Self.sentences(text)
            let bare = AssistantCites.all(in: text).isEmpty && needsSource(text, place) && !units.allSatisfy(Self.isLack)
            return units.enumerated().map { index, unit in
                defer { at += 1 }
                var (unit, why) = quoted(plainly(unit))
                why += numbers(in: unit, cited[place.block], beside: texts[place.block])
                if bare, index == units.count - 1, why.isEmpty { why = ["这一段没写凭哪一条的哪句话"] }
                unit = ReportGap.filled(unit)
                let isRough = why.isEmpty && ReportGap.isLeft(in: unit, inCell: place.kind == .cell)
                if isRough { why = ["他看到的是「\(AssistantCites.bare(unit).trimmingCharacters(in: .whitespacesAndNewlines))」，话没说完：把原话的意思用中文写进句子里"] }
                if !why.isEmpty { faults.append(.init(at: at, sentence: unit.trimmingCharacters(in: .whitespacesAndNewlines), why: why, isRough: isRough)) }
                return unit
            }.joined()
        }
        return (report, faults)
    }

    /// 重写过的换上去：nil 是它自己说去掉。叫弱的模型改一句，它常把整段又写一遍：这一段里已经有的那几句不要，全是有过的就当去掉
    static func redone(_ report: ReportText, _ new: [Int: String?]) -> ReportText {
        var new = new, from = 0, whole = report
        whole.rewrite { text, _ in
            let units = sentences(text), here = from..<(from + units.count)
            from = here.upperBound
            var had = Set(here.filter { new[$0] == nil }.map { said(units[$0 - here.lowerBound]) })
            for at in here {
                guard case .some(.some(let one)) = new[at] else { continue }
                let left = sentences(one).filter { had.insert(said($0)).inserted }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
                // 加粗的星号只剩一半的，露给用户看就是两个星号
                new[at] = .some(left.isEmpty ? nil : left.ranges(of: "**").count.isMultiple(of: 2) ? left : left.replacing("**", with: ""))
            }
            return text
        }
        return change(report) { at, _, unit in new[at] ?? unit }
    }

    /// 一句说的字：标点、空格、出处不算
    private static func said(_ unit: String) -> String { AssistantCites.bare(unit).filter { $0.isLetter || $0.isNumber } }

    /// 还对不上的几句去掉；只是读不通的，把原话写出来
    static func settled(_ report: ReportText, without faults: [Fault]) -> ReportText {
        let wrong = Dictionary(faults.map { ($0.at, $0) }, uniquingKeysWith: { a, _ in a })
        return change(report) { at, _, unit in wrong[at].map { $0.isRough ? ReportGap.spoken(unit) : nil } ?? unit }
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

    /// 写着的数，引的那几条里都没有；这一块一条都没引的，和全部材料比。写了「算下来」的，照写着的数算得出来就行
    private func numbers(in unit: String, _ cited: [String], beside texts: [String]) -> [String] {
        let plain = AssistantCites.bare(unit)
        guard plain.contains(where: \.isNumber) else { return [] }
        let near = Set(cited).compactMap { sources[$0] }, all = near.isEmpty ? Array(sources.values) : near
        guard let first = all.first else { return [] }
        let unknown = all.dropFirst().reduce(first.unknown(in: plain)) { left, one in
            guard !left.isEmpty else { return left }
            let more = Set(one.unknown(in: plain))
            return left.filter(more.contains)
        }
        guard plain.contains(Self.reckoned), !unknown.isEmpty else { return unknown.map { "「\($0)」在引的那几条里没有" } }
        // 旁边那一段里只拿有来处的几截：不拿编的数去算编的数
        let sound = texts.flatMap { AssistantCites.bare($0).split(whereSeparator: "，。；,;".contains) }.filter { one in
            all.contains { $0.unknown(in: String(one)).isEmpty }
        }
        return ReportSums(near.map(\.body) + [sound.joined(separator: "\n")]).wrong(unknown, in: plain)
            .map { "「\($0)」照写着的几个数算不出来，写清是拿哪几个数算的，算对" }
    }

    /// 「两位都是自己的经验，原文没说哪个对」：说的是原文里没有什么，指不出哪一句
    private static func isLack(_ unit: String) -> Bool { unit.contains(/(?:原文|收藏|这几条|两条|两位)(?:里|中)?(?:都|也)?(?:没|未)/) }

    /// 编号只在记号里：「半亩阳台（x/123）说」括号里那截拿掉
    private func plainly(_ unit: String) -> String {
        guard unit.contains(/[（(]/) else { return unit }
        return sources.keys.reduce(unit) { left, key in ["（\(key)）", "(\(key))"].reduce(left) { $0.replacing($1, with: "") } }
    }

    /// 自己算出来的数，它要写上这几个字
    static let reckoned = "算下来"
    /// 用户自己补充的，写上这几个字
    static let told = "你说的"

    /// 这一段要不要写出处：开头那段答话（底下一节节写着）、说没弄清的、引出下面几点的、表格里的、图下面的、他自己补充的不用
    private func needsSource(_ text: String, _ place: ReportText.Place) -> Bool {
        guard place.block > 0, !place.unsettled, place.kind == .text || place.kind == .item, !(told && text.contains(Self.told)) else { return false }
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
            // 括号里的不拆开：「（意思是先浇水；再施肥。）」换掉半句，剩下半句就挂在外面
            if let end = "（(".contains(text[at]) ? rest.prefix(while: { $0 != "\n" }).firstIndex(where: "）)".contains) : nil {
                ended = "。！？!?；;".contains(text[text.index(before: end)])
                at = text.index(after: end)
                continue
            }
            let letter = text[at], stop = "。！？!?；;\n".contains(letter)
            // 「水温有讲究。[[…]]，还容易发酸」：句号后面的记号接着往下说，是一句
            if ended, "，、,".contains(letter) { ended = false }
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
