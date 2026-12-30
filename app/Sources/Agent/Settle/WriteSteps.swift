import Foundation

/// 写好的一页，变成交给「存」的一步步。先开页上还没有的几面（从哪开始、结论、常见误解、有争议）、添上查来的几句，再换正文；挪一句放在换正文后面：
/// 先挪的话，搬空了的那一面会被收掉，它的正文就没处写。
struct WriteSteps {
    typealias Step = Knowledge.Settle.Step

    private(set) var steps: [Step] = []
    private let question: WriteQuestion
    private let answer: WriteAnswer
    /// 要写的几面、查来的几句现在的号：F0 → $1，N1 → $2
    private var made: [String: String] = [:]
    /// 这一回以后，「结论」「常见误解」「有争议」里引着的几句
    private let summed: Set<String>

    init(_ read: WriteReader, for question: WriteQuestion, today: String) {
        (self.question, answer) = (question, read.answer)
        let kept = read.kept, sections = read.sections, topic = question.page.id
        let still = question.page.sections.filter { one in !sections.contains { $0.code == one.code } }.map { question.coded($0.now.text) }
        summed = Set((sections.map(\.text) + still).flatMap(KnowledgePage.cited))
        for code in kept { made[code] = question.facet(code)?.id }
        if kept.contains(WriteQuestion.start.code) { open(WriteQuestion.start, first: true) }
        // 「结论」「常见误解」在「从哪开始」上面，「有争议」接在最后：都是放到最前头，后开的在上，所以倒着开
        for one in sections.reversed() where !one.text.isEmpty {
            if one.id == nil { open((one.code, one.name), first: one.code != WriteQuestion.clashes.code) } else { made[one.code] = one.id }
        }
        if read.opensVerdict { open(WriteQuestion.verdict, first: true) }
        for code in kept { for one in KnowledgePage.cited(answer.bodies[code] ?? "") where made[one] == nil { add(one, read.proved(one), to: code, today) } }
        for section in sections {
            for one in KnowledgePage.cited(section.text) where made[one] == nil {
                if let facet = home(of: one, in: section.text, kept) { add(one, read.proved(one), to: facet, today) }
            }
        }
        for code in kept { steps.append(Step(op: .write, facet: made[code], text: real(answer.bodies[code] ?? ""))) }
        for one in sections {
            steps.append(one.text.isEmpty ? Step(op: .clear, facet: one.id) : Step(op: .write, facet: made[one.code], text: real(one.text)))
        }
        if let old = question.page.old { steps.append(Step(op: .clear, facet: old)) }
        // 换先后放在挪前头：挪空了的那一面会被收掉，就排不着它了
        if !kept.isEmpty, !read.order.isEmpty { steps.append(Step(op: .order, topic: topic, facets: read.order.compactMap { question.facet($0)?.id })) }
        leave(kept, read.moves, question.open.filter { read.must[$0] != nil })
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

    /// 页上还没有的一面
    private mutating func open(_ facet: (code: String, name: String), first: Bool) {
        made[facet.code] = ref()
        steps.append(Step(op: .facet, topic: question.page.id, name: facet.name, ref: made[facet.code], first: first ? true : nil))
    }

    /// 查来的一句只有「结论」「常见误解」「有争议」里用到的，放哪一面：和它讲同一件的那几句在哪面，就在哪面
    private func home(of code: String, in text: String, _ kept: [String]) -> String? {
        let lines = text.split(separator: "\n").map { KnowledgePage.cited(String($0)) }
        let clashes = PageForm.clashes(in: text).found.map { $0.cited + $0.sides.flatMap(\.cited) + $0.reads.flatMap(KnowledgePage.cited) }
        let near = (lines + clashes).filter { $0.contains(code) }.flatMap { $0 }
        return near.compactMap(question.home).first(where: kept.contains) ?? kept.first
    }

    /// 查来的一句，放在头一回用到它的那一面。没有哪条收藏这么说，出处是核到的那几页
    private mutating func add(_ code: String, _ proved: [VerifyAnswer.Page], to facet: String, _ today: String) {
        guard let one = answer.added[code] else { return }
        let checked = proved.map { page in
            Knowledge.Check(url: page.url, says: page.says.isEmpty ? page.quote : page.says, quote: page.quote, on: today, role: page.role ?? .origin,
                            name: page.name.isEmpty ? nil : page.name)
        }
        made[code] = ref()
        steps.append(Step(op: .claim, facet: made[facet], text: said(one.text), mark: .confirmed, why: "查证时补充", checked: checked, ref: made[code]))
    }

    /// 这一回哪儿都没写到的几句，写明为什么（页上别处还引着的，「存」自己认得出来）。它没说的也留一笔，不然下回又当成新来的、一直重写；
    /// 上一版就写着为什么的，没改口就照旧。没写成的几面里的、要挪去那几面的不记：下回接着写
    private mutating func leave(_ kept: [String], _ moves: [String: String], _ failed: [String]) {
        let written = Set(kept.flatMap { KnowledgePage.cited(answer.bodies[$0] ?? "") }).union(summed)
        let changed = question.open.filter { !failed.contains($0) && (question.wanted + kept).contains($0) }
        for facet in changed {
            for claim in question.facet(facet)?.claims ?? [] {
                guard let code = question.code(claim.id), !written.contains(code), !failed.contains(moves[code] ?? "") else { continue }
                let why = answer.unused[code].map(said) ?? ""
                if why.isEmpty, claim.unused != nil { continue }
                steps.append(Step(op: .unused, topic: question.page.id, claim: claim.id, why: why.isEmpty ? "未说明原因" : why))
            }
        }
        // 没换的那几面里的，从「有争议」里拿掉时说了为什么的：不记的话又轮到写，多问一回
        let asked = Set((question.wanted + changed).flatMap { question.facet($0)?.claims ?? [] }.map(\.id))
        for (code, why) in answer.unused.sorted(by: { WriteAnswer.before($0.key, $1.key) }) where !written.contains(code) && !why.isEmpty {
            guard let claim = question.claim(code), !asked.contains(claim.id) else { continue }
            steps.append(Step(op: .unused, topic: question.page.id, claim: claim.id, why: said(why)))
        }
    }

    /// 补上了的去掉，还缺的添上。一共最多四条：每回都换个说法再写一遍，会越攒越多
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
