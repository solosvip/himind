import Foundation

/// 「写最上面那几样」交回来的。「结论」「常见误解」「还缺」和写整页的写法一样，借 WriteAnswer 读；每节一句、补的名字自己读。
struct TopAnswer: Sendable, Equatable {
    struct Name: Sendable, Equatable {
        var label: String
        var short: String
    }

    /// J0、M0 → 正文，出处还是这一问里的号
    var bodies: [String: String] = [:]
    /// 写了「没有」的
    var emptied: Set<String> = []
    /// F1 → 那一句
    var briefs: [String: String] = [:]
    /// S9 → 小名字、短句
    var labels: [String: Name] = [:]
    var gaps: [WriteAnswer.Gap] = []
    var filled: Set<String> = []

    static func read(_ text: String, names: [String: String]) -> TopAnswer {
        var answer = TopAnswer(), rest: [Substring] = []
        for line in SettleText.unwrapped(text).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            if let found = line.wholeMatch(of: /[\s>*•-]*补[\s*]*(S[0-9]+)[\s*]*[｜|：:]([^｜|]*)[｜|](.+)/) {
                answer.labels[String(found.output.1)] = .init(label: said(found.output.2), short: said(found.output.3))
            } else if let found = line.wholeMatch(of: /[\s#>*•-]*(F[0-9]+)(?![0-9.])([^：:。，]{0,20})[：:](.+)/), names[String(found.output.1)] != nil {
                answer.briefs[String(found.output.1)] = said(found.output.3)
            } else {
                rest.append(line)
            }
        }
        let read = WriteAnswer.read(rest.joined(separator: "\n"), names: names)
        for (code, text) in read.bodies {
            if code.first == "F" { answer.briefs[code] = answer.briefs[code] ?? said(text.prefix { !$0.isNewline }) } else { answer.bodies[code] = text }
        }
        (answer.emptied, answer.gaps, answer.filled) = (read.emptied, read.gaps, read.filled)
        return answer
    }

    /// 一句话：加粗、记号、说明书里的〔〕、句末的句号去掉
    private static func said(_ text: some StringProtocol) -> String {
        let bare = String(text).replacing(/\[\^[^\]\s]+\]/, with: "").replacing("**", with: "").trimmingCharacters(in: .whitespaces)
        return KnowledgeWording.ended(SettleText.stripped(bare))
    }

    /// 其中几样，照交回来的样子写回去：再问时带上
    func written(_ parts: Set<String>) -> String {
        parts.sorted(by: WriteAnswer.before).map { code in
            switch code.first {
            case "F": "\(code)：" + (briefs[code] ?? "（没写）")
            case "S": "补 \(code)｜" + (labels[code].map { "\($0.label)｜\($0.short)" } ?? "（没写）")
            default: "\(code)\n" + (bodies[code] ?? (emptied.contains(code) ? "没有" : "（没写）"))
            }
        }.joined(separator: "\n")
    }

    /// 重写的那几样换上去，别的照旧
    func taking(_ parts: Set<String>, from other: TopAnswer) -> TopAnswer {
        var merged = self
        for code in parts {
            switch code.first {
            case "F": merged.briefs[code] = other.briefs[code] ?? briefs[code]
            case "S": merged.labels[code] = other.labels[code] ?? labels[code]
            // 没交的，留着原来那份
            case _ where other.bodies[code] == nil && !other.emptied.contains(code): continue
            default:
                merged.bodies[code] = other.bodies[code]
                if other.emptied.contains(code) { merged.emptied.insert(code) } else { merged.emptied.remove(code) }
            }
        }
        if merged.gaps.isEmpty { merged.gaps = other.gaps }
        merged.filled.formUnion(other.filled)
        return merged
    }
}

/// 照材料认一遍：标的号、写的数有没有来处，样子对不对（WriteForms），每一节、每一行要补的都交了没有。
struct TopReader {
    let answer: TopAnswer
    /// 哪一样（J0、M0、F1、S9）→ 不改就收不了的、最好改的
    private(set) var must: [String: [String]] = [:]
    private(set) var better: [String: [String]] = [:]
    /// 「常见误解」里站得住的几条（TopMyths），不带抄来的那一行
    private let myths: String?
    private let question: TopQuestion

    init(_ answer: TopAnswer, for question: TopQuestion) {
        (self.answer, self.question) = (answer, question)
        myths = answer.bodies[WriteQuestion.myths.code].map { TopMyths.kept($0, question.page) }
        let proof = SettleProof(question.evidence, counts: [question.page.voices] + question.page.rows.compactMap(\.spots))
        let people = Set(question.page.rows.flatMap(\.who))
        for (code, _, now) in question.page.sections { read(code, now, proof, people) }
        for index in question.page.facets.indices { brief("F\(index + 1)", proof) }
        for code in question.nameless { label(code) }
    }

    private mutating func read(_ code: String, _ now: WriteQuestion.Section, _ proof: SettleProof, _ people: Set<String>) {
        let isVerdict = code == WriteQuestion.verdict.code
        guard let text = body(code) else {
            if now.state == .must, !isEmptied(code) {
                must[code] = [now.text.isEmpty ? "没写：什么情况选什么、要付出什么，写成三栏的表；没什么可选可做的，底下写「没有」"
                    : "没写：它讲的那几句变了，照现在的重写；用不着了，底下写「没有」"]
            }
            return
        }
        let form = isVerdict ? WriteForms.verdict(text) : WriteForms.myths(text), cited = KnowledgePage.cited(text)
        var wrong: [String] = []
        if cited.contains(WriteQuestion.gone) { wrong.append("还留着标了 [^\(WriteQuestion.gone)] 的话：撑着它的那一行已经拿掉了，这句话也去掉") }
        let strange = cited.filter { question.row($0) == nil && $0 != WriteQuestion.gone }
        if !strange.isEmpty { wrong.append("标了 \(strange.joined(separator: "、"))，材料里没有这个号") }
        let untrue = isVerdict ? cited.filter { question.row($0)?.mark == .wrong } : []
        if !untrue.isEmpty { wrong.append("\(untrue.joined(separator: "、")) 标着有误，不能拿来定选哪个") }
        let missing = proof.missing(in: text)
        if !missing.isEmpty { wrong.append("材料里找不到这几样：\(missing.joined(separator: "、"))。数、命令、网址照 S 里的原样写，没有的去掉") }
        wrong += form.must
        var nicer = form.better + WriteReader.wording(WriteReader.plain(text), question.numbers, question.evidence, people: people)
        if isVerdict { nicer += alone(text) }
        if !wrong.isEmpty { must[code] = wrong }
        if !nicer.isEmpty { better[code] = nicer }
    }

    /// 写着「只有一处这么说」的一行，标的几句其实都不止一处这么写
    private func alone(_ text: String) -> [String] {
        text.split(separator: "\n").compactMap { line in
            let cited = KnowledgePage.cited(String(line)), rows = cited.compactMap(question.row)
            guard !rows.isEmpty, rows.allSatisfy({ $0.spots != nil }), line.contains(/(?:只有|仅)一(?:处|个来源)/) else { return nil }
            return "\(cited.joined(separator: "、")) 不止一处这么写，「只有一处」这句去掉"
        }
    }

    private mutating func brief(_ code: String, _ proof: SettleProof) {
        guard let text = answer.briefs[code], !text.isEmpty else {
            better[code] = ["没写这一节的一句"]
            return
        }
        let missing = proof.missing(in: text)
        if !missing.isEmpty { must[code] = ["材料里找不到这几样：" + missing.joined(separator: "、")] }
        if PageForm.width(text) > WriteForms.longestLead { better[code] = ["太长：二十五个字以内"] }
    }

    /// 补的名字、短句：读的那一问也是这么长（StudyCheck）。数要是这一行里有的
    private mutating func label(_ code: String) {
        guard let row = question.row(code) else { return }
        guard let one = answer.labels[code], !one.label.isEmpty, !one.short.isEmpty else {
            better[code] = ["没补小名字和短句"]
            return
        }
        let missing = SettleProof([row.text, row.holds ?? "", row.label ?? ""].joined(separator: "\n")).missing(in: one.label + "，" + one.short)
        var wrong = missing.isEmpty ? [] : ["这一行里没有这几样：" + missing.joined(separator: "、")]
        if SettleText.width(one.label) > StudyCheck.longest.label { wrong.append("小名字太长：最多九个字") }
        if SettleText.width(one.short) > StudyCheck.longest.short { wrong.append("短句太长：二十来个字") }
        if !wrong.isEmpty { must[code] = wrong }
    }

    // MARK: - 结果

    /// 这一节收得下的字；一条都站不住的，当没写
    func body(_ code: String) -> String? { code == WriteQuestion.myths.code ? myths?.orNil : answer.bodies[code] }

    /// 说了「没有」的；一定要重写的「常见误解」，交回来一条都站不住的也算
    func isEmptied(_ code: String) -> Bool {
        answer.emptied.contains(code) || (code == WriteQuestion.myths.code && myths == "" && question.section(code)?.state == .must)
    }

    func troubled(only: Bool) -> Set<String> { Set(must.keys).union(only ? [] : Array(better.keys)) }

    func troubles(_ parts: Set<String>) -> [String] {
        parts.sorted(by: WriteAnswer.before).flatMap { code in ((must[code] ?? []) + (better[code] ?? [])).map { code + "：" + $0 } }
    }

    func weight(_ part: String) -> Int { (must[part]?.count ?? 0) * 100 + (better[part]?.count ?? 0) }

    /// 两节里写坏了、收不下的：叫什么
    var failed: [String] { question.page.sections.filter { must[$0.code] != nil }.map(\.name) }
}
