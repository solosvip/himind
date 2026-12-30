import Foundation

/// 「写成一页」的一问：一个主题，哪几面要写，每一面有哪几句说法、各是谁说的、凭什么。F1、S1、G1 是这一问里临时编的号；
/// J0、M0、V0 是页上不归哪个方面的三节：「结论」「常见误解」「有争议」。
struct WriteQuestion: Sendable {
    /// 页上没有「从哪开始」的，它可以自己加一段，写成 F0
    static let start = (code: "F0", name: "从哪开始")
    static let verdict = (code: "J0", name: KnowledgePage.verdict), myths = (code: "M0", name: KnowledgePage.myths)
    static let clashes = (code: "V0", name: KnowledgePage.clashes)
    /// 现在的正文里引着、可是已经拿掉了、挪走了的说法，记号写成 [^删]：靠它说的话要一起去掉
    static let gone = "删"
    /// 材料太长时一档一档少带：每句最多几处来源、每处几句原话、一句多长
    static let limits = [(5, 3, 300), (3, 2, 200), (2, 1, 160)]
    static let longest = 40_000

    struct Source: Sendable, Equatable {
        var relation: Knowledge.Relation = .same
        var from: SettleSource
    }

    struct Claim: Sendable, Equatable {
        var id: String
        var text: String
        var kind: Knowledge.Kind
        var mark: Knowledge.Mark
        var why = ""
        var sources: [Source] = []
        var checked: [Knowledge.Check] = []
        /// 上一版没写进正文，为什么
        var unused: String?
    }

    struct Facet: Sendable, Equatable {
        var id: String
        var name: String
        /// 不写的只给它看现在的正文
        var writes: Bool
        /// 用不着写、可也能改的：头一节讲的是整页是什么，别的节变了，它可能就说得不对、不全了
        var mayWrite = false
        /// AI 上回写的那一段，出处是真的号，拿掉了的也还写着；还没写过是空的
        var text = ""
        /// 用户自己写的几段
        var own: [String] = []
        var claims: [Claim] = []

        /// 交了就收
        var isOpen: Bool { writes || mayWrite }
    }

    /// 「结论」「常见误解」「有争议」里的一节：讲的是各个方面里的说法，自己一句都没有
    struct Section: Sendable, Equatable {
        enum State: String, Sendable {
            /// 它讲的那几句变了；从没定过结论的一页，「结论」也是
            case must = "要写"
            case may = "可以改"
            /// 页上还没有
            case new = "可以写"
        }

        /// 页上有过这一节的，它的号
        var id: String?
        var state = State.new
        /// AI 现在的字，出处是真的号
        var text = ""
    }

    struct Gap: Sendable, Equatable {
        var id: String
        var text: String
    }

    /// 撑着这一页的一份条目
    struct Entry: Sendable, Hashable {
        var title: String
        var author: String
        var day: String
        var summary: String
        var stake: String?
    }

    /// 一个主题现在的样子
    struct Page: Sendable, Equatable {
        var id: String
        var name: String
        /// 咖啡 › 冲煮
        var place = ""
        var line = ""
        /// 一句话是用户自己写的
        var lineOwned = false
        /// 几处来源，数的是人
        var voices = 0
        var gaps: [Gap] = []
        var entries: [Entry] = []
        var facets: [Facet] = []
        /// 用户自己写的、不归哪一面的几段
        var own: [String] = []
        /// 三节现在的样子；用户改过、删过的不再写，是 nil
        var verdict: Section?
        var myths: Section?
        var clashes: Section?
        /// 早先写的「要点」是哪一面：这一回收掉
        var old: String?
        /// 里头有用户自己的文件、自己写的字：这一问不开上网，搜一句就等于发出去一句
        var isPrivate = false

        /// 让它写的几节，照页上的先后
        var sections: [(code: String, name: String, now: Section)] {
            [(WriteQuestion.verdict, verdict), (WriteQuestion.myths, myths), (WriteQuestion.clashes, clashes)]
                .compactMap { one, now in now.map { (one.code, one.name, $0) } }
        }

        /// 整页几个字
        var size: Int { (own + facets.flatMap { [$0.text] + $0.own } + sections.map(\.now.text)).map { PageForm.size($0) }.reduce(0, +) }
        /// 整页最多几个字：开头几条、一张表先占个底，再照说法多少放宽，一句约 20 个字
        var longest: Int { min(1600, max(700, 300 + 20 * facets.map(\.claims.count).reduce(0, +))) }
        /// 各节一起重写的一回
        var isWhole: Bool { facets.allSatisfy(\.writes) }
        /// 这一回写到几个字为止。只补几句的一回照它现在有多长，不然每来一条收藏就瘦一圈，把有用的也删了；可也不能一回回涨上去，最多放宽四分之一
        var most: Int { isWhole ? longest : min(max(longest, size), longest * 5 / 4) }
    }

    let page: Page
    let material: String
    let numbers: SettleNumbers
    /// 材料里收藏和说法自己的字，不带我们编的号：正文里的数、命令、网址照它对
    let evidence: String
    /// 真的号 → S1
    private let codes: [String: String]
    private let claims: [String: Claim]
    /// 用户那几段里引过的，不用它再讲
    private let told: Set<String>

    /// 能不能去官网补缺
    let online: Bool

    init(_ page: Page, online: Bool, today: String) {
        self.page = page
        self.online = online && !page.isPrivate
        var codes: [String: String] = [:], claims: [String: Claim] = [:], numbers = SettleNumbers()
        for claim in page.facets.flatMap(\.claims) {
            let code = "S\(codes.count + 1)"
            (codes[claim.id], claims[code]) = (code, claim)
            numbers.add(code, call: String(KnowledgeTurn.brief(claim.text).dropFirst().dropLast()))
        }
        for (index, facet) in page.facets.enumerated() { numbers.add("F\(index + 1)", call: facet.name) }
        for one in [Self.start, Self.verdict, Self.myths, Self.clashes] { numbers.add(one.code, call: one.name) }
        for (index, gap) in page.gaps.enumerated() { numbers.add("G\(index + 1)", call: gap.text) }
        let told = Set((page.own + page.facets.flatMap(\.own)).flatMap(KnowledgePage.cited))
        (self.codes, self.claims, self.numbers, self.told) = (codes, claims, numbers, told)
        evidence = Self.evidence(page, [today], codes)
        let head = ["今天是 \(today)。"]
        material = Self.limits.lazy.map { Self.material(page, head, codes, told, $0) }.first { $0.count <= Self.longest }
            ?? Self.material(page, head, codes, told, Self.limits.last!)
    }

    // MARK: - 号

    /// 要写的几面：F1、F3
    var wanted: [String] { page.facets.indices.filter { page.facets[$0].writes }.map { "F\($0 + 1)" } }
    /// 交了就收的几面：要写的，和可以改的
    var open: [String] { page.facets.indices.filter { page.facets[$0].isOpen }.map { "F\($0 + 1)" } }

    /// F1 → 水温；F0 是「从哪开始」，J0、M0、V0 是那三节：没让它写的也认得，写了不收
    var names: [String: String] {
        let own = [Self.start, Self.verdict, Self.myths, Self.clashes].map { ($0.code, $0.name) }
        return Dictionary(page.facets.enumerated().map { ("F\($0 + 1)", $1.name) } + own, uniquingKeysWith: { a, _ in a })
    }

    func facet(_ code: String) -> Facet? { code.first == "F" ? Self.at(code, page.facets) : nil }
    func section(_ code: String) -> Section? { page.sections.first { $0.code == code }?.now }
    func claim(_ code: String) -> Claim? { claims[code] }

    /// S5 在哪一面：F2
    func home(_ code: String) -> String? {
        guard let id = claims[code]?.id else { return nil }
        return page.facets.firstIndex { $0.claims.contains { $0.id == id } }.map { "F\($0 + 1)" }
    }
    func gap(_ code: String) -> Gap? { Self.at(code, page.gaps) }
    func code(_ claim: String) -> String? { codes[claim] }
    /// 正文里引的真的号，换成这一问里的；拿掉了的写成 [^删]
    func coded(_ text: String) -> String { Self.coded(text, codes) }
    private static func coded(_ text: String, _ codes: [String: String]) -> String {
        SettleText.sealed(text.replacing(/\[\^([^\]\s]+)\]/) { match in "[^\(codes[String(match.output.1)] ?? gone)]" })
    }

    private static func at<One>(_ code: String, _ all: [One]) -> One? {
        Int(code.dropFirst()).flatMap { all.indices.contains($0 - 1) ? all[$0 - 1] : nil }
    }

    /// 这一面里要它讲的几句：S1、S2
    func asked(_ code: String) -> [String] { (facet(code)?.claims ?? []).filter { !told.contains($0.id) }.compactMap { codes[$0.id] } }

    /// 一节里该讲到的几句：「常见误解」是标着有误的，「有争议」是标着有争议的
    func due(_ code: String) -> [String] { Self.due(code, page, told).compactMap { codes[$0.id] } }
    private static func due(_ code: String, _ page: Page, _ told: Set<String>) -> [Claim] {
        let marks: [String: Knowledge.Mark] = [myths.code: .wrong, clashes.code: .disputed]
        return page.facets.flatMap(\.claims).filter { $0.mark == marks[code] && !told.contains($0.id) }
    }

    /// 上一版就没写进去、写着为什么的几句：S9
    var left: Set<String> { Set(claims.filter { $0.value.unused != nil }.keys) }

    /// 这一回没换的几面、用户自己写的几段里引着的几句；changed 是换了的那几面
    func standing(besides changed: Set<String>) -> Set<String> {
        told.union(page.facets.enumerated().filter { !$1.writes && !changed.contains("F\($0 + 1)") }.flatMap { KnowledgePage.cited($0.element.text) })
    }

    /// 材料里就有的网址：给它看过的几段话
    func given(_ url: String) -> [String] {
        // 不写成一整串接起来的式子：那样编译器认它就要一两秒
        var said: [String] = []
        for claim in page.facets.flatMap(\.claims) {
            for one in claim.checked where SettleSource.same(one.url, url) { said += [one.quote ?? "", one.says] }
            for one in claim.sources.map(\.from) where SettleSource.same(one.url, url) { said += one.quotes + [one.text] }
        }
        return said
    }

    // MARK: - 材料

    private static func material(_ page: Page, _ head: [String], _ codes: [String: String], _ told: Set<String>, _ limit: (Int, Int, Int)) -> String {
        func coded(_ text: String) -> String { Self.coded(text, codes) }
        func described(_ claim: Claim) -> [String] {
            let sorts = claim.kind.rawValue == claim.mark.name ? claim.mark.name : "\(claim.kind.rawValue)，\(claim.mark.name)"
            return ["\(codes[claim.id] ?? "") \(SettleText.line(claim.text))［\(sorts)］\(SettleText.line(claim.why))"
                + (claim.unused.map { "（上一版没写进去：\(SettleText.line($0))）" } ?? "")]
                + claim.sources.prefix(limit.0).map { "　" + $0.line(quotes: limit.1, longest: limit.2) }
                + claim.checked.map { "　查过：" + $0.line(longest: limit.2) }
        }
        /// 不写的那几面的说法：要写的一段引着它，也得给它看现在是怎么说的
        let others = Dictionary(page.facets.filter { !$0.isOpen }.flatMap(\.claims).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var lines = head + ["", "主题：\(SettleText.line(page.name))（\(SettleText.line(page.place))）", "几处来源：\(page.voices)",
                  "整页最多 \(page.most) 个字，现在 \(page.size) 个"]
        lines.append((page.lineOwned ? "一句话（用户自己写的，不动，你写「不变」）：" : "一句话：") + (page.line.isEmpty ? "还没有" : SettleText.line(page.line)))
        lines += page.gaps.enumerated().map { "G\($0 + 1) " + SettleText.line($1.text) }
        if !page.entries.isEmpty { lines += ["", "# 来自"] + page.entries.map(\.line) }
        for text in page.own { lines += ["", "# 用户自己写的，不归哪个方面［不动］", coded(text)] }

        for (index, facet) in page.facets.enumerated() {
            lines += ["", "# F\(index + 1) \(SettleText.line(facet.name))［\(facet.writes ? "要写" : facet.mayWrite ? "可以改" : "不动")］"]
            for text in facet.own { lines += ["用户自己写的（一个字不动，也别再讲一遍，你写的接在它后面）：", coded(text)] }
            if !facet.text.isEmpty { lines += (facet.isOpen || !facet.own.isEmpty ? ["现在的正文："] : []) + [coded(facet.text)] }
            guard facet.isOpen else { continue }
            for claim in facet.claims where !told.contains(claim.id) { lines += described(claim) }
            let cited = KnowledgePage.cited(facet.text).compactMap { others[$0] }
            if !cited.isEmpty { lines += ["上面引着的、别的方面的："] + cited.flatMap(described) }
        }

        for (code, name, now) in page.sections {
            lines += ["", "# \(code) \(name)［\(now.state.rawValue)］"] + (now.text.isEmpty ? [] : ["现在写的：", coded(now.text)])
            // 要写的那几面里的，上面写过了；不写的那几面里的，在这儿说清
            var about = now.state == .must ? KnowledgePage.cited(now.text) : []
            let all = due(code, page, told)
            if let mark = all.first?.mark.name { lines.append("标着\(mark)的：" + all.compactMap { codes[$0.id] }.joined(separator: "、")) }
            about += all.map(\.id).filter { !about.contains($0) }
            let described = about.compactMap { others[$0] }.flatMap(described)
            if !described.isEmpty { lines += ["上面提到的、别的方面的："] + described }
        }
        return lines.joined(separator: "\n")
    }

    private static func evidence(_ page: Page, _ head: [String], _ codes: [String: String]) -> String {
        /// 只靠拿掉了的说法撑着的旧句子，里头的数不再算来处
        func standing(_ text: String) -> String {
            SettleText.sentences(text).filter { sentence in
                let cited = KnowledgePage.cited(sentence)
                return cited.isEmpty || cited.contains { codes[$0] != nil }
            }.joined()
        }
        var texts = head + [page.name, page.place, page.line] + page.gaps.map(\.text) + page.own + page.sections.map { standing($0.now.text) }
        texts += page.entries.flatMap { [$0.title, $0.author, $0.day, $0.summary, $0.stake ?? ""] }
        for facet in page.facets {
            texts += [facet.name, standing(facet.text)] + facet.own
            for claim in facet.claims {
                texts += [claim.text, claim.why] + claim.checked.flatMap { [$0.url, $0.says, $0.quote ?? "", $0.on] }
                texts += claim.sources.map(\.from).flatMap { [$0.title, $0.author, $0.day, $0.who ?? "", $0.url, $0.text, $0.stake ?? ""] + $0.quotes }
            }
        }
        return texts.joined(separator: "\n").replacing(/\[\^[^\]\s]+\]/, with: "")
    }
}

private extension WriteQuestion.Entry {
    /// 《三杯都酸？先看水温》，小林，2026-11-02：88 度冲出来是酸的。利害关系：……
    var line: String {
        let head = ["《\(SettleText.line(title, limit: 80))》", author, day].filter { !$0.isEmpty }.joined(separator: "，")
        return SettleText.line(head + "：" + summary + (stake.map { $0.isEmpty ? "" : "利害关系：" + $0 } ?? ""))
    }
}

private extension WriteQuestion.Source {
    /// 小林，2026-11-02，亲历（补充：水烧开放一分钟再冲）：「……」「……」
    func line(quotes most: Int, longest: Int) -> String {
        let who = [from.author.isEmpty ? "没写是谁" : from.author, from.day, from.from?.said(by: from.who) ?? ""].filter { !$0.isEmpty }.joined(separator: "，")
        let quotes = (from.quotes.isEmpty ? [from.text] : Array(from.quotes.prefix(most))).map { "「" + SettleText.line($0, limit: longest) + "」" }.joined()
        let about = relation == .same ? "" : "（\(relation == .adds ? "补充" : "相反")：\(SettleText.line(from.text, limit: longest))）"
        return SettleText.line(who) + about + "：" + quotes
    }
}

extension Knowledge.Check {
    /// 第三方｜冲煮协会｜https://……｜「……」｜……
    func line(longest: Int) -> String {
        let said = [quote.map { "「" + $0 + "」" }, quote == says ? nil : says].compactMap { $0 }.filter { !$0.isEmpty && $0 != "「」" }
        let head = [role.map { $0 == .origin ? "出处" : "第三方" }, name, url].compactMap { $0 }.filter { !$0.isEmpty }
        return SettleText.line((head + said.map { String($0.prefix(longest)) }).joined(separator: "｜"))
    }
}

extension Knowledge.Mark {
    /// 说明书里的叫法
    var name: String { VerifyAnswer.Mark.allCases.first { $0.kept == self }?.rawValue ?? "" }
}
