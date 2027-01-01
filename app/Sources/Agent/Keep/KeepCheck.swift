import Foundation

/// 写好的一页逐行核对（知识库第 42 张）：出处是哪一条、原话是不是那一条里真有的一句、句子里的数材料里有没有、外文的原话有没有写意思。
/// 没对上的只退那几行重写一回，还对不上就不写
struct KeepCheck {
    /// 没对上的一行：为什么
    struct Fault {
        let spot: KeepDraft.Spot
        let why: String
    }

    /// 一条收藏：全文里找原话，认数也照它
    private struct Source {
        let finder: QuoteFinder
        let text: String
    }

    private let sources: [String: Source]
    /// 补旧页时页上原来的字：数也可以从那里来
    private let old: String
    private let asked: String

    init(_ writing: KeepWriting) {
        sources = Dictionary(writing.materials.map { one in
            let full = one.full ?? one.page
            return (one.source.key, Source(finder: QuoteFinder(full), text: one.page + "\n" + full))
        }, uniquingKeysWith: { a, _ in a })
        old = writing.old?.body ?? ""
        asked = [writing.use.text, writing.order, writing.idea].joined(separator: "\n")
    }

    /// 对上了的原话换成原文里的那一句；回哪几行没对上。「拿去用」里有材料里没有的数，整份不要
    func run(_ draft: KeepDraft) -> (draft: KeepDraft, faults: [Fault]) {
        var draft = draft, faults: [Fault] = []
        for spot in draft.spots {
            let (row, why) = checked(draft[spot], spot)
            draft[spot] = row
            if let why { faults.append(.init(spot: spot, why: why)) }
        }
        return (draft, faults)
    }

    private func checked(_ row: KeepDraft.Row, _ spot: KeepDraft.Spot) -> (KeepDraft.Row, String?) {
        var row = row, problems: [String] = []
        guard !row.cites.isEmpty else { return (row, "没有写出处") }
        for index in row.cites.indices {
            let cite = row.cites[index]
            guard let source = sources[cite.key] else {
                problems.append("材料里没有编号 \(cite.key)")
                continue
            }
            row.cites[index].kept = source.finder.kept(cite.quote)
            if row.cites[index].kept == nil {
                // 抄对了、编号写错了的，认它真在的那一条
                if let other = sources.first(where: { $0.value.finder.kept(cite.quote) != nil }) {
                    (row.cites[index].key, row.cites[index].kept) = (other.key, other.value.finder.kept(cite.quote))
                } else {
                    problems.append("\(cite.key) 里没有这一句原话「\(cite.quote.prefix(40))」，要一字不差地抄")
                }
            }
            if let kept = row.cites[index].kept {
                if ChineseText.hasHan(kept.text) { row.cites[index].sense = "" } else if cite.sense.isEmpty, kept.text.contains(where: \.isLetter) {
                    problems.append("「\(kept.text.prefix(30))」不是中文，要写「意思」")
                }
            }
        }
        // 有一处对上就站得住，没对上的那几处不要了
        // 外文的原话要带着中文意思
        let sound = row.cites.filter { cite in
            guard let kept = cite.kept?.text else { return false }
            return !cite.sense.isEmpty || ChineseText.hasHan(kept) || !kept.contains(where: \.isLetter)
        }
        if !sound.isEmpty { (row.cites, problems) = (sound, []) }
        let numbers = SettleNumerals((sound.map { sources[$0.key]?.text ?? "" } + [old, asked]).joined(separator: "\n"))
        let unknown = sound.isEmpty ? [] : numbers.unknown(in: [row.label, row.text].joined(separator: "\n"))
        if !unknown.isEmpty { problems.append("\(unknown.joined(separator: "、"))在写着的出处里找不到") }
        return (row, problems.isEmpty ? nil : problems.joined(separator: "；"))
    }

    /// 「拿去用」里材料没有的数
    func unknown(in handy: KeepDraft.Handy) -> [String] {
        SettleNumerals((sources.values.map(\.text) + [old, asked]).joined(separator: "\n")).unknown(in: handy.text)
    }

    // MARK: - 退回去重写

    /// 只说没对上的几行，从 1 编号
    static func redo(_ draft: KeepDraft, _ faults: [Fault], _ numbers: [String]) -> String {
        let lines = faults.enumerated().map { index, fault in
            let row = draft[fault.spot], name = row.label.isEmpty ? "" : "\(row.label)："
            return "\(index + 1). \(name)\(row.text)\n   问题：\(fault.why)"
        }
        var parts = ["himind 拿原文核对过，这几行没有对上："] + [lines.joined(separator: "\n")]
        if !numbers.isEmpty { parts.append("「拿去用」的正文里，\(numbers.joined(separator: "、"))在材料里找不到：换成材料里有的，或者写成〔……〕让他自己填。") }
        parts.append("""
            只重写这几行，别的不动。原话回材料里重新抄；换一句也行，只要真撑得住这一行；材料里真没有的，写「删」。\
            表里的一行，把几格写在「格」里，「句」空着。
            交这一个 JSON：
            {"改":[{"行":1,"删":false,"名":"……","句":"……","格":[],"出处":[{"编号":"……","原话":"……","意思":""}]}]\(numbers.isEmpty ? "" : #","拿去用":"……""#)}
            """)
        return parts.joined(separator: "\n\n")
    }

    /// 照它重写的换上；没提到的、写了「删」的去掉
    static func redone(_ draft: KeepDraft, _ faults: [Fault], _ fields: KeepFields) -> KeepDraft {
        var draft = draft, gone = Set(faults.map(\.spot))
        for one in fields.rows("改") {
            guard let index = one.number("行"), faults.indices.contains(index - 1), !one.flag("删") else { continue }
            let spot = faults[index - 1].spot
            var row = draft[spot]
            row.cites = KeepWriting.cites(one)
            if row.cells.isEmpty {
                row.text = KnowledgeWording.ended(one.text("句", most: 120)).orNil ?? row.text
                if case .section = spot { row.label = KeepWriting.bare(one.text("名", most: 14)).orNil ?? row.label }
            } else if one.raw["格"].array?.isEmpty == false {
                row.cells = KeepWriting.cells(one, row.cells.count)
                row.text = row.cells.joined(separator: "，")
            }
            draft[spot] = row
            gone.remove(spot)
        }
        let text = fields.whole("拿去用")
        if !text.isEmpty { draft.handy?.text = text }
        return draft.without(gone)
    }
}
