import Foundation

/// 「写最上面那几样」的一问（知识库第 35 张）：正文是照表排的一行一件事，AI 只写「结论」「常见误解」、每节收着时的那一句、还缺什么，
/// 顺手给没有小名字的几行补上。F1、S1、G1 是这一问里临时编的号；J0、M0 和写整页时一样（WriteQuestion）。
struct TopQuestion: Sendable {
    /// 写过的，整页够这么多条才写；头一回判过用不着结论的，涨到这么多倍再问
    static let least = 8, grown = 1.5
    /// 全给一遍装不下的，每行最多几个字
    static let longest = 40_000, trimmed = 160

    struct Row: Sendable, Equatable {
        var id: String
        var label: String?
        var short: String?
        var text: String
        var holds: String?
        var since: String?
        var doubt: String?
        var mark: Knowledge.Mark
        var why = ""
        /// 不止一处这么写，有的没写是谁：一共几处。别的情况空着
        var spots: Int?
        /// 谁说的、哪天
        var who: [String] = []
        var day: String?
        /// 利害关系
        var stakes: [String] = []
        /// 小名字、短句缺一样，用户又没改过这一句：让它补
        var needsName = false
    }

    struct Facet: Sendable, Equatable {
        var id: String
        var name: String
        /// 现在收着时写的那一句
        var line: String?
        var rows: [Row] = []
    }

    /// 不算数了的一句：换成了哪一句，为什么
    struct Struck: Sendable, Equatable {
        var text: String
        var isWrong: Bool
        var why: String
        var became: String?
    }

    struct Page: Sendable, Equatable {
        var id: String
        var name: String
        var place = ""
        /// 开头那句：它是什么
        var what = ""
        var voices = 0
        var facets: [Facet] = []
        var struck: [Struck] = []
        var gaps: [WriteQuestion.Gap] = []
        /// 两节现在的样子；用户改过、删过的不再写，是 nil
        var verdict: WriteQuestion.Section?
        var myths: WriteQuestion.Section?
        /// 老页：几节里还有写成一段段的正文，这一回换成一行一件事
        var hasProse = false

        var sections: [(code: String, name: String, now: WriteQuestion.Section)] {
            [(WriteQuestion.verdict, verdict), (WriteQuestion.myths, myths)].compactMap { one, now in now.map { (one.code, one.name, $0) } }
        }
        var rows: [Row] { facets.flatMap(\.rows) }
    }

    let page: Page
    let material: String
    let numbers: SettleNumbers
    /// 材料里收藏自己的字，不带我们编的号：写的数照它对
    let evidence: String
    private let codes: [String: String]
    private let rows: [String: Row]

    init(_ page: Page, today: String) {
        self.page = page
        var codes: [String: String] = [:], rows: [String: Row] = [:], numbers = SettleNumbers()
        for row in page.rows {
            let code = "S\(codes.count + 1)"
            (codes[row.id], rows[code]) = (code, row)
            numbers.add(code, call: row.label ?? KnowledgeWording.head(of: row.text))
        }
        for (index, facet) in page.facets.enumerated() { numbers.add("F\(index + 1)", call: facet.name) }
        for one in [WriteQuestion.verdict, WriteQuestion.myths] { numbers.add(one.code, call: one.name) }
        for (index, gap) in page.gaps.enumerated() { numbers.add("G\(index + 1)", call: gap.text) }
        (self.codes, self.rows, self.numbers) = (codes, rows, numbers)
        let whole = Self.material(page, today, codes, limit: 2000)
        material = whole.count <= Self.longest ? whole : Self.material(page, today, codes, limit: Self.trimmed)
        evidence = Self.evidence(page, today)
    }

    // MARK: - 号

    /// F1 → 水温；J0、M0 没让它写的也认得，写了不收
    var names: [String: String] {
        let own = [WriteQuestion.verdict, WriteQuestion.myths].map { ($0.code, $0.name) }
        return Dictionary(page.facets.enumerated().map { ("F\($0 + 1)", $1.name) } + own, uniquingKeysWith: { a, _ in a })
    }

    func row(_ code: String) -> Row? { rows[code] }
    func facet(_ code: String) -> Facet? { code.first == "F" ? Self.at(code, page.facets) : nil }
    func gap(_ code: String) -> WriteQuestion.Gap? { Self.at(code, page.gaps) }
    func section(_ code: String) -> WriteQuestion.Section? { page.sections.first { $0.code == code }?.now }
    /// 要补小名字的几行：S9
    var nameless: [String] { page.rows.filter(\.needsName).compactMap { codes[$0.id] } }

    private static func at<One>(_ code: String, _ all: [One]) -> One? {
        Int(code.dropFirst()).flatMap { all.indices.contains($0 - 1) ? all[$0 - 1] : nil }
    }

    // MARK: - 材料

    private static func material(_ page: Page, _ today: String, _ codes: [String: String], limit: Int) -> String {
        func coded(_ text: String) -> String {
            SettleText.sealed(text.replacing(/\[\^([^\]\s]+)\]/) { match in "[^\(codes[String(match.output.1)] ?? WriteQuestion.gone)]" })
        }
        var lines = ["今天是 \(today)。", "", "主题：\(SettleText.line(page.name))" + (page.place.isEmpty ? "" : "（\(SettleText.line(page.place))）")]
        if !page.what.isEmpty { lines.append("是什么：" + SettleText.line(page.what)) }
        lines.append("几处来源：\(page.voices)")
        lines += page.gaps.enumerated().map { "G\($0 + 1) " + SettleText.line($1.text) }
        for (index, facet) in page.facets.enumerated() {
            lines += ["", "# F\(index + 1) \(SettleText.line(facet.name))"]
            if let line = facet.line { lines.append("现在的一句：" + SettleText.line(line)) }
            lines += facet.rows.map { $0.line(codes[$0.id] ?? "", limit) }
        }
        if !page.struck.isEmpty {
            lines += ["", "# 划掉的"] + page.struck.map { one in
                let next = one.became.flatMap { codes[$0] }.map { " → " + $0 } ?? ""
                return "- \(SettleText.line(one.text, limit: limit))（\(one.isWrong ? "说错了" : "不再是这样")：\(SettleText.line(one.why, limit: limit))）" + next
            }
        }
        for (code, name, now) in page.sections {
            lines += ["", "# \(code) \(name)［\(now.state.rawValue)］"] + (now.text.isEmpty ? [] : ["现在写的：", coded(now.text)])
        }
        return lines.joined(separator: "\n")
    }

    private static func evidence(_ page: Page, _ today: String) -> String {
        var said = [today, page.name, page.place, page.what] + page.gaps.map(\.text)
        for facet in page.facets {
            said.append(facet.name)
            for row in facet.rows {
                said += [row.label, row.short, row.text, row.holds, row.since, row.doubt, row.why, row.day].compactMap { $0 } + row.who + row.stakes
            }
        }
        for one in page.struck { said += [one.text, one.why] }
        return said.joined(separator: "\n")
    }
}

private extension TopQuestion.Row {
    /// S1［提高水温］水温从 88 度提到 92 度，酸味会轻（只在浅烘的时候）［单一来源］小林，2026-11-02
    func line(_ code: String, _ limit: Int) -> String {
        let notes = [holds.map { "只在：" + $0 }, since.map { $0 + " 起" }, doubt.map { "说不准：" + $0 }].compactMap { $0 }.map { SettleText.line($0, limit: limit) }
        let by = [who.joined(separator: "、"), day ?? ""].filter { !$0.isEmpty }.joined(separator: "，")
        // 只写谁说的那几种「凭什么」，后面已经写着是谁了
        let because = spots != nil || why.hasPrefix("仅") || why.hasSuffix("都这么说") || why.hasPrefix("个人观点") || why.hasSuffix("的个人观点") ? "" : why
        return code + "［" + (needsName ? "没有名字" : SettleText.line(label ?? "")) + "］" + SettleText.line(text, limit: limit)
            + (notes.isEmpty ? "" : "（" + notes.joined(separator: "；") + "）")
            + "［" + (spots.map { "\($0) 处这么写，没写全是谁，也许是同一个人" } ?? mark.name) + "］" + SettleText.line(by)
            + (stakes.isEmpty ? "" : "。利害关系：" + SettleText.line(stakes.joined(separator: "；"), limit: limit))
            + (because.isEmpty ? "" : "。" + SettleText.line(because, limit: limit))
    }
}
