import Foundation

/// 写好的一页，标着出处的几行回原文里对（知识库第 42 张）：抄得出原话的才算有出处，抄不出的当它自己补的；标了出处、里面的数原文里没有的不写。
/// 和页上原来的几行比过，没动的不再写一遍
struct KeepProof: Sendable {
    /// 要对的一行：第几节第几行，标着哪几条
    private struct Line: Sendable {
        let section: Int, row: Int
        let keys: [String]
    }

    private struct Source: Sendable {
        let finder: QuoteFinder
        let text: String
    }

    /// 换掉、拿掉了的旧句，要它说为什么
    private struct Swap: Sendable {
        let section: Int, row: Int
        let old: String, new: String
    }

    private(set) var draft: KeepDraft
    private let numbers: KeepNumbers
    private let sources: [String: Source]
    /// 数也可以从旧页、说过的话里来
    private let told: String
    /// 能放在哪几根主干下面；新的一页才问
    private let trunks: [String]
    /// 题目写成了一整句话：要它另起一个短的
    private var isLong = false
    private var lines: [Line] = []
    private var swaps: [Swap] = []
    /// 还要对原话的那几行，行号从 1 起
    private(set) var left: [Int] = []
    private var faults: [Int: String] = [:]

    private static let longestName = 16

    /// olds 是给它看过的几页；materials 是标得着的几条的全文
    init(_ page: KeepPage, olds: [KeepOld], numbers: KeepNumbers, materials: [ReportMaterial], talk: String, trunks: [String], home: String) {
        let old = olds.first { KeepOld.bare($0.name) == KeepOld.bare(page.title) } ?? olds.first { $0.isSame(as: page) }
        (self.numbers, self.trunks) = (numbers, old == nil ? trunks : [])
        sources = Dictionary(materials.map { one in
            let full = one.full ?? one.page
            return (one.source.key, Source(finder: QuoteFinder(full), text: one.page + "\n" + full))
        }, uniquingKeysWith: { a, _ in a })
        told = [old?.told(numbers) ?? "", talk].joined(separator: "\n")
        draft = .init(topic: old?.id, name: old?.name ?? page.title.orNil ?? KnowledgeWording.head(of: page.line), line: page.line, trunk: home)
        isLong = old == nil && draft.name.count > Self.longestName
        if let old, KeepOld.bare(old.line) == KeepOld.bare(page.line) { draft.line = "" }
        var taken: Set<String> = []
        var noted: [KeepDraft.Handy] = []
        for section in page.sections {
            if let one = Self.noted(section, old) {
                noted.append(one)
                continue
            }
            var made = KeepDraft.Section(name: section.name, head: section.head)
            for row in section.rows {
                let was = old?.row(like: row, in: section.name, besides: taken), keys = row.cites.compactMap { numbers[$0] }
                if let was { taken.insert(was.claim) }
                var one = KeepDraft.Row(label: row.label, text: row.text, cells: row.cells)
                let at = (draft.sections.count, made.rows.count)
                if row.isGone {
                    guard let was else { continue }
                    one.was = .gone(was.claim)
                    swaps.append(.init(section: at.0, row: at.1, old: was.text, new: ""))
                } else if let was, KeepOld.bare(was.text) == KeepOld.bare(row.text) {
                    // 一个字没动的：又有新的几条这么说才写
                    let fresh = keys.filter { !was.keys.contains($0) && sources[$0] != nil }
                    guard !fresh.isEmpty else { continue }
                    one.was = .same(was.claim)
                    lines.append(.init(section: at.0, row: at.1, keys: fresh))
                } else {
                    // 换掉的一句还标着旧的那几条：它们的原话照抄过来，只对新的
                    let carried = was.map { was in keys.filter(was.keys.contains) } ?? [], fresh = keys.filter { !carried.contains($0) && sources[$0] != nil }
                    one.cites = carried.map { .init(key: $0, isWhole: false) }
                    if let was {
                        one.was = .changed(was.claim)
                        swaps.append(.init(section: at.0, row: at.1, old: was.text, new: row.text))
                    }
                    if !fresh.isEmpty || !carried.isEmpty { lines.append(.init(section: at.0, row: at.1, keys: fresh)) }
                }
                made.rows.append(one)
            }
            if !made.rows.isEmpty { draft.sections.append(made) }
        }
        draft.handy = noted + Self.handy(page, old)
        left = lines.indices.filter { !lines[$0].keys.isEmpty }.map { $0 + 1 }
    }

    /// 一样的不再写一份；说明没写的照旧
    private static func handy(_ page: KeepPage, _ old: KeepOld?) -> [KeepDraft.Handy] {
        page.handy.compactMap { one in
            let was = old?.handy.first { KeepOld.bare($0.handy.title) == KeepOld.bare(one.title) }
            if let was, was.isHis || was.handy.text == one.text && (one.note.isEmpty || one.note == was.handy.note) { return nil }
            return .init(id: was?.id, handy: .init(title: was?.handy.title ?? one.title, note: one.note.orNil ?? was?.handy.note ?? "", text: one.text))
        }
    }

    /// 「拿去用」的那一份只写了要改哪儿的（「第 3 条要改」）：接在它的说明后面
    private static func noted(_ section: KeepPage.Section, _ old: KeepOld?) -> KeepDraft.Handy? {
        guard let was = old?.handy.first(where: { KeepOld.bare($0.handy.title) == KeepOld.bare(section.name) }), !was.isHis else { return nil }
        let more = section.rows.filter { !$0.isGone }.map(\.whole).filter { !was.handy.note.contains($0) }
        guard !more.isEmpty else { return nil }
        var handy = was.handy
        handy.note = KnowledgeWording.joined([handy.note] + more)
        return .init(id: was.id, handy: handy)
    }

    // MARK: - 问

    /// 有没有要它对的、要它说的
    var isNeeded: Bool { !left.isEmpty || !swaps.isEmpty || !trunks.isEmpty }

    func ask() -> String {
        var parts = ["这一页要存进去了。"], sample: [String] = []
        if !left.isEmpty {
            parts.append("""
                下面几行标着出处，回那一条里把原话找出来。他以后点开这一行，看到的就是这句原话：
                \(left.map(listed).joined(separator: "\n"))

                标着几条的，一条抄一句：
                - 「原话」一字不差地抄，十到六十个字，不改、不拼、不省略。那一条里真没有这个意思的，空着。
                - 「合」抄完拿原话和这一行比：说的是一回事写「是」；原话只说到一部分写「一部分」；原话说的不是这样写「不是」。
                - 「谁」是那条的作者自己说的空着；是他转述别人说的，写那个人。
                - 「意思」原话不是中文的，写它的中文意思；是中文的空着。
                「类」四选一：做法、事实、数据、观点。
                """)
            sample.append(#""行":[{"号":\#(left[0]),"类":"做法","出处":[{"条":1,"原话":"","合":"","谁":"","意思":""}]}]"#)
        }
        if !swaps.isEmpty {
            let list = swaps.enumerated().map { "\($0.offset + 1). 原来：\($0.element.old)\n   " + ($0.element.new.isEmpty ? "拿掉了" : "现在：\($0.element.new)") }
            parts.append("这几行和原来的不一样了，「为什么」写一句话，二十个字左右，说清是哪里不对、哪里更准：\n" + list.joined(separator: "\n"))
            sample.append(#""换掉":[{"号":1,"为什么":""}]"#)
        }
        if !trunks.isEmpty {
            parts.append("「放在」这一页归在哪一类下面，从这几个里挑一个，照抄：\(trunks.joined(separator: "、"))")
            sample.append(#""放在":"""#)
        }
        if isLong {
            parts.append("「题目」现在这一页的标题是一整句话，另起一个名字：讲的是哪件事，十个字以内。")
            sample.append(#""题目":"""#)
        }
        parts.append("「图」不看图就不明白的，写是哪几条的号，最多三条；没有就空着。")
        sample.append(#""图":[]"#)
        return (parts + ["交这一个 JSON，前后不写别的字：\n{\(sample.joined(separator: ","))}"]).joined(separator: "\n\n")
    }

    private func listed(_ number: Int) -> String {
        let line = lines[number - 1], row = draft.sections[line.section].rows[line.row]
        return "\(number). " + (row.label.isEmpty || !row.cells.isEmpty ? "" : "\(row.label)：") + row.text + line.keys.map(numbers.mark).joined()
    }

    // MARK: - 听

    /// 它抄回来的：对得上的记下；没对上的留在 left 里，再要一回
    mutating func hear(_ fields: KeepFields) {
        faults = [:]
        for one in fields.rows("行") {
            guard let number = one.number("号"), left.contains(number) else { continue }
            let line = lines[number - 1]
            var row = draft.sections[line.section].rows[line.row]
            // 再要一回时，这一行可以换个说法
            let canChange = switch row.was {
            case nil, .changed: row.cells.isEmpty
            case .same, .gone: false
            }
            let change = canChange ? KeepOld.unnamed(KnowledgeWording.ended(one.text("改成")), row.label) : ""
            row.kind = Knowledge.Kind(rawValue: one.text("类")) ?? row.kind
            var why: [String] = []
            for cite in one.rows("出处") {
                let quote = cite.whole("原话")
                guard let key = cite.number("条").flatMap({ numbers[$0] }), !quote.isEmpty else { continue }
                guard let (real, kept) = found(quote, in: key) else {
                    why.append("\(numbers.mark(key)) 里没有「\(quote.prefix(40))」这一句")
                    continue
                }
                let match = cite.text("合")
                guard !match.hasPrefix("不") else {
                    why.append("\(numbers.mark(real)) 的原话「\(kept.text.prefix(40))」说的不是这样")
                    continue
                }
                var said = kept
                said.zh = ChineseText.hasHan(kept.text) ? nil : KnowledgeWording.ended(cite.text("意思")).orNil
                if !row.cites.contains(where: { $0.key == real && $0.quote?.text == kept.text }) {
                    row.cites.append(.init(key: real, quote: said, who: cite.text("谁", most: 30), isWhole: match.isEmpty || match == "是"))
                }
            }
            if !row.cites.contains(where: { $0.quote != nil }), let (key, quote) = verbatim([change, row.text], in: line.keys) {
                row.cites.append(.init(key: key, quote: quote))
            }
            // 换了说法，要拿得出原话才算
            if !change.isEmpty, row.cites.contains(where: { $0.quote != nil }) { row.text = change }
            if row.cites.isEmpty, why.isEmpty { why.append("一句原话都没有抄") }
            let numerals = unknown(in: row)
            if !numerals.isEmpty { why.append("\(numerals.joined(separator: "、"))在原话那几条里找不到") }
            draft.sections[line.section].rows[line.row] = row
            if row.cites.isEmpty || !numerals.isEmpty { faults[number] = why.joined(separator: "；") }
        }
        left = left.filter { number in
            faults[number] != nil || draft.sections[lines[number - 1].section].rows[lines[number - 1].row].cites.allSatisfy { $0.quote == nil }
        }
        for one in fields.rows("换掉") {
            guard let at = one.number("号").map({ $0 - 1 }), swaps.indices.contains(at) else { continue }
            draft.sections[swaps[at].section].rows[swaps[at].row].why = one.text("为什么", most: 60)
        }
        let name = fields.text("题目").trimmingCharacters(in: CharacterSet(charactersIn: "「」《》。 "))
        if isLong, !name.isEmpty, name.count <= Self.longestName {
            draft.line = draft.line.orNil ?? KnowledgeWording.ended(draft.name)
            (draft.name, isLong) = (name, false)
        }
        let trunk = fields.text("放在").trimmingCharacters(in: CharacterSet(charactersIn: "「」 "))
        if trunks.contains(trunk) { draft.trunk = trunk }
        for key in fields.numbers("图").compactMap({ numbers[$0] }).prefix(3) where !draft.shots.contains(key) { draft.shots.append(key) }
    }

    /// 抄对了、条数写错了的，认它真在的那一条；抄错了一两个字的，认那一条里真有的那一句
    private func found(_ quote: String, in key: String) -> (key: String, quote: KeptQuote)? {
        if let kept = sources[key]?.finder.kept(quote) { return (key, kept) }
        return sources.lazy.compactMap { other, source in source.finder.kept(quote).map { (other, $0) } }.first
            ?? sources[key]?.finder.near(quote).map { (key, $0) }
    }

    /// 没抄原话，可这一行自己就是原文里的一句：它就是原话
    private func verbatim(_ texts: [String], in keys: [String]) -> (key: String, quote: KeptQuote)? {
        texts.lazy.filter { $0.count >= 6 }.flatMap { text in
            keys.lazy.compactMap { key in sources[key]?.finder.kept(text).map { (key, $0) } }
        }.first
    }

    private func unknown(in row: KeepDraft.Row) -> [String] {
        SettleNumerals((row.cites.map { sources[$0.key]?.text ?? "" } + [told]).joined(separator: "\n")).unknown(in: row.label + "\n" + row.text)
    }

    /// 没对上的那几行再要一回
    func again() -> String {
        """
        这几行没有对上：
        \(left.map { "\(listed($0))\n   \(faults[$0] ?? "没有抄原话")" }.joined(separator: "\n"))

        回那一条里重新抄；原文里真不是这么说的，在「改成」里把这一行改成原文说的那样。材料里没有人说过的，「原话」空着，算你自己补的。
        交这一个 JSON，前后不写别的字：
        {"行":[{"号":\(left.first ?? 1),"改成":"","类":"做法","出处":[{"条":1,"原话":"","合":"","谁":"","意思":""}]}]}
        """
    }

    // MARK: - 收尾

    /// 还是没对上的：里面的数找不到来处的不写，别的算它自己补的
    func done() -> KeepDraft {
        var draft = draft, gone: Set<[Int]> = []
        for line in lines {
            var row = draft.sections[line.section].rows[line.row]
            row.cites.removeAll { $0.quote == nil && row.was == nil }
            if !unknown(in: row).isEmpty {
                gone.insert([line.section, line.row])
                draft.dropped += 1
            } else if case .same = row.was, row.cites.isEmpty {
                gone.insert([line.section, line.row])
            } else {
                draft.sections[line.section].rows[line.row] = row
            }
        }
        for at in draft.sections.indices {
            draft.sections[at].rows = draft.sections[at].rows.enumerated().filter { !gone.contains([at, $0.offset]) }.map(\.element)
        }
        draft.sections.removeAll(where: \.rows.isEmpty)
        return draft
    }
}
