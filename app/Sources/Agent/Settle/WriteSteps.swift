import Foundation

/// 写好的一页，变成交给「存」的一步步。先开「从哪开始」那一面、添上查来的几句，再换正文；挪一句放在换正文后面：
/// 先挪的话，搬空了的那一面会被收掉，它的正文就没处写。
struct WriteSteps {
    typealias Step = Knowledge.Settle.Step

    private(set) var steps: [Step] = []
    private let question: WriteQuestion
    private let answer: WriteAnswer
    /// 要写的几面、查来的几句现在的号：F0 → $1，N1 → $2
    private var made: [String: String] = [:]

    init(_ read: WriteReader, for question: WriteQuestion, today: String) {
        (self.question, answer) = (question, read.answer)
        let kept = read.kept, topic = question.page.id
        for code in kept { made[code] = question.facet(code)?.id }
        if kept.contains(WriteQuestion.start.code) {
            made[WriteQuestion.start.code] = ref()
            steps.append(Step(op: .facet, topic: topic, name: WriteQuestion.start.name, ref: made[WriteQuestion.start.code], first: true))
        }
        for code in kept { for one in KnowledgePage.cited(answer.bodies[code] ?? "") where made[one] == nil { add(one, read.proved(one), to: code, today) } }
        for code in kept { steps.append(Step(op: .write, facet: made[code], text: real(answer.bodies[code] ?? ""))) }
        leave(kept, read.moves, question.wanted.filter { read.must[$0] != nil })
        for (code, to) in read.moves.sorted(by: { WriteAnswer.before($0.key, $1.key) }) {
            guard let claim = question.claim(code), let facet = made[to] else { continue }
            steps.append(Step(op: .move, facet: facet, claim: claim.id))
        }

        if let line = answer.line, !line.isEmpty, !question.page.lineOwned, !WriteReader.isSame(line), read.weight(WriteReader.line) < 100 {
            let said = shown(line.replacing(/\[\^[^\]\s]+\]/, with: ""))
            if said != question.page.line { steps.append(Step(op: .line, topic: topic, text: said)) }
        }
        fill(topic)
    }

    private func ref() -> String { "$\(made.values.count(where: { $0.hasPrefix("$") }) + 1)" }

    /// 查来的一句，放在头一回用到它的那一面。没有哪条收藏这么说，出处是核到的那几页
    private mutating func add(_ code: String, _ proved: [VerifyAnswer.Page], to facet: String, _ today: String) {
        guard let one = answer.added[code] else { return }
        let checked = proved.map { Knowledge.Check(url: $0.url, says: $0.says.isEmpty ? $0.quote : $0.says, quote: $0.quote, on: today) }
        made[code] = ref()
        steps.append(Step(op: .claim, facet: made[facet], text: said(one.text), mark: .confirmed, why: "查证时补充", checked: checked, ref: made[code]))
    }

    /// 这一回哪儿都没写到的几句，写明为什么（页上别处还引着的，「存」自己认得出来）。它没说的也留一笔，不然下回又当成新来的、一直重写；
    /// 上一版就写着为什么的，没改口就照旧。没写成的几面里的、要挪去那几面的不记：下回接着写
    private mutating func leave(_ kept: [String], _ moves: [String: String], _ failed: [String]) {
        let written = Set(kept.flatMap { KnowledgePage.cited(answer.bodies[$0] ?? "") })
        for facet in question.wanted where !failed.contains(facet) {
            for claim in question.facet(facet)?.claims ?? [] {
                guard let code = question.code(claim.id), !written.contains(code), !failed.contains(moves[code] ?? "") else { continue }
                let why = answer.unused[code].map(said) ?? ""
                if why.isEmpty, claim.unused != nil { continue }
                steps.append(Step(op: .unused, claim: claim.id, why: why.isEmpty ? "未说明原因" : why))
            }
        }
    }

    /// 补上了的去掉，还缺的添上。一共最多三条：每回都换个说法再写一遍，会越攒越多
    private mutating func fill(_ topic: String) {
        let filled = answer.filled.sorted(by: WriteAnswer.before).compactMap(question.gap), open = question.page.gaps.filter { gap in !filled.contains(gap) }
        steps += filled.map { Step(op: .filled, gap: $0.id) }
        var known = Set(open.map { SettleText.letters($0.text) })
        for gap in answer.gaps where known.count < WriteReader.mostGaps && known.insert(SettleText.letters(gap.text)).inserted {
            steps.append(Step(op: .gap, topic: topic, text: said(gap.text), why: said(gap.why)))
        }
    }

    /// 出处换回真的号；写进句子里的号换成那一处的名字
    private func real(_ text: String) -> String {
        shown(text.replacing(/\[\^([^\]\s]+)\]/) { match in
            let code = String(match.output.1)
            return (question.claim(code)?.id ?? made[code]).map { "[^\($0)]" } ?? ""
        })
    }

    private func shown(_ text: String) -> String { question.numbers.spoken(text, source: question.evidence) }

    /// 单独一句的（添的说法、没写进去的原因、还缺的），末尾的标点也收拾好
    private func said(_ text: String) -> String { KnowledgeWording.ended(shown(text)) }
}
