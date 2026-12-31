import Foundation

/// 写一页最上面那几样（知识库第 35 张）：问、读、核对，不对的那几样退回去重写，最多两回；还不对的那一样不要，别的照收。
struct Topper: Sendable {
    struct Result: Sendable {
        var steps: [Knowledge.Settle.Step] = []
        /// 写完以后，页上有没有「结论」
        var hasVerdict = false
        /// 没写成的几节叫什么，差在哪
        var failed: [String] = []
        var troubles: [String] = []
        var model = ""
    }

    let ask: SettleAsk

    func write(_ question: TopQuestion) async throws -> Result {
        let first = try await ask(SettleText.question(SettleGuides.top, question.material), false)
        var read = TopReader(.read(first.text, names: question.names), for: question)
        for round in 0..<Writer.rounds {
            let parts = read.troubled(only: round > 0)
            guard !parts.isEmpty else { break }
            let asked = SettleText.question(SettleGuides.top, question.material, again: Self.again(read, parts))
            let better = try await ask(asked, false)
            // 重写反而写坏了的，照原来的
            let next = TopReader(.read(better.text, names: question.names), for: question)
            let good = parts.filter { next.weight($0) <= read.weight($0) }
            read = TopReader(read.answer.taking(good, from: next.answer), for: question)
        }
        let made = TopSteps(read, for: question)
        return .init(steps: made.steps, hasVerdict: made.hasVerdict, failed: read.failed,
                     troubles: read.troubles(read.troubled(only: true)), model: first.model)
    }

    /// 只带不对的那几样，也只要那几样
    private static func again(_ read: TopReader, _ parts: Set<String>) -> SettleText.Again {
        let names = parts.sorted(by: WriteAnswer.before).map { $0.first == "S" ? "补 " + $0 : $0 }
        let ask = "哪里不对：\n" + read.troubles(parts).map { "- " + $0 }.joined(separator: "\n")
            + "\n\n照上面的说明改好，只交这几样：\(names.joined(separator: "、"))。别的收下了，不要再交；别的话也不写。"
        return .init(answer: read.answer.written(parts), ask: ask, lead: SettleText.Again.onlyWrong)
    }
}

/// 写好的，变成交给「存」的一步步
struct TopSteps {
    typealias Step = Knowledge.Settle.Step

    private(set) var steps: [Step] = []
    private(set) var hasVerdict = false

    init(_ read: TopReader, for question: TopQuestion) {
        let answer = read.answer, page = question.page
        func shown(_ text: String) -> String { question.numbers.spoken(text, source: question.evidence) }
        func said(_ text: String) -> String { KnowledgeWording.ended(shown(text)) }
        func real(_ text: String) -> String {
            shown(text.replacing(/\[\^([^\]\s]+)\]/) { match in question.row(String(match.output.1)).map { "[^\($0.id)]" } ?? "" })
        }
        // 老页先换成一行一件事，再写上面的
        if page.hasProse { steps.append(Step(op: .rows, topic: page.id)) }
        hasVerdict = page.verdict.map { !$0.text.isEmpty } ?? true
        // 「结论」在「常见误解」上面：都是放到最前头，后开的在上，所以倒着来
        for (code, name, now) in page.sections.reversed() where read.must[code] == nil {
            let isVerdict = code == WriteQuestion.verdict.code
            if let text = read.body(code) {
                let facet = now.id ?? "$" + code
                if now.id == nil { steps.append(Step(op: .facet, topic: page.id, name: name, ref: facet, first: true)) }
                steps.append(Step(op: .write, facet: facet, text: real(text)))
                if isVerdict { hasVerdict = true }
            } else if read.isEmptied(code), let id = now.id, !now.text.isEmpty {
                steps.append(Step(op: .clear, facet: id))
                if isVerdict { hasVerdict = false }
            }
        }
        for (index, facet) in page.facets.enumerated() {
            let code = "F\(index + 1)"
            guard read.must[code] == nil, let text = answer.briefs[code].map(said), !text.isEmpty, text != facet.line else { continue }
            steps.append(Step(op: .brief, facet: facet.id, text: text))
        }
        for code in question.nameless where read.must[code] == nil {
            guard let row = question.row(code), let one = answer.labels[code], !one.label.isEmpty else { continue }
            steps.append(Step(op: .label, topic: page.id, claim: row.id, name: said(one.label), text: said(one.short)))
        }
        fill(answer, question, said)
    }

    /// 补上了的去掉，还缺的添上，一共最多四条
    private mutating func fill(_ answer: TopAnswer, _ question: TopQuestion, _ said: (String) -> String) {
        let filled = answer.filled.sorted(by: WriteAnswer.before).compactMap(question.gap), open = question.page.gaps.filter { !filled.contains($0) }
        steps += filled.map { Step(op: .filled, gap: $0.id) }
        var known = Set(open.map { SettleText.letters($0.text) })
        for gap in answer.gaps where known.count < WriteReader.mostGaps && known.insert(SettleText.letters(gap.text)).inserted {
            steps.append(Step(op: .gap, topic: question.page.id, text: said(gap.text), why: said(gap.why)))
        }
    }
}
