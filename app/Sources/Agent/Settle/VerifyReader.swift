import Foundation

/// 把「查证」的回话照材料认一遍：句数对不对、记号和凭据配不配。网页上找不找得到那句原话，外面打开看过了才认（Verifier）。
struct VerifyReader {
    /// 「为什么」最多几个字；原话短到几个字以内的，哪一页上都碰得上，不算
    static let longest = 60
    static let shortest = 4

    /// 一处「查过」核下来怎样
    enum Found: Sendable, Equatable {
        case there
        /// 那一页上没有这句话
        case missing
        /// 那一页打不开，AI 的记录里也没有打开过它
        case unseen
    }

    /// 收得下的几句；没查的、凭据不够的不在里头
    private(set) var verdicts: [String: SettlePlan.Verdict] = [:]
    /// 没查的
    private(set) var unchecked: Set<String> = []
    /// 不改就收不了的，一句一句
    private(set) var must: [String: [String]] = [:]
    /// 「查过」的几页一处都没核到、没照样子写的：退一回；再不行，剩下的凭据够就照收，那几页不要
    private(set) var lost: [String: [String]] = [:]
    /// 最好改的：不为它单独退，那一句正好要退回去才一起告诉它
    private(set) var better: [String: [String]] = [:]

    private let question: VerifyQuestion
    private let today: String

    /// codes 是这一回要它交的几句
    init(_ answer: VerifyAnswer, for question: VerifyQuestion, codes: [String], found: [VerifyAnswer.Page: Found], today: String) {
        self.question = question
        self.today = today
        for code in codes {
            guard let line = answer.lines[code], let claim = question.claim(code) else {
                must[code] = ["漏了 \(code) 这一段"]
                continue
            }
            read(code, line, claim, line.pages.map { ($0, found[$0] ?? .unseen) })
        }
    }

    /// 要退回去的几句，和一句一句错在哪
    var again: (codes: [String], troubles: [String]) {
        let codes = question.codes.filter { must[$0] != nil || lost[$0] != nil }
        return (codes, codes.flatMap { code in [must, lost, better].flatMap { $0[code] ?? [] }.map { code + "：" + $0 } })
    }

    private mutating func read(_ code: String, _ line: VerifyAnswer.Line, _ claim: VerifyQuestion.Claim, _ pages: [(page: VerifyAnswer.Page, found: Found)]) {
        let kept = pages.filter { $0.found == .there }.map(\.page)
        // 有一处核到了就够，没核到的那处不要；一处都没有的才退回去
        let gone = line.garbled.map { "「查过」写的是「\($0)」，要照「网址｜「照抄的一句原话」｜它说的是什么」写" } + pages.map { Self.lost($0.page, $0.found) }
        if kept.isEmpty, !gone.isEmpty { lost[code] = gone }
        guard let mark = line.mark else {
            must[code] = [line.said.isEmpty ? "没写「记号」" : "「记号」写的是「\(line.said)」，不是那六种里的一种"]
            return
        }
        let wrong = [line.why.isEmpty ? "没写「为什么」" : nil, evidence(mark, line, claim, kept)].compactMap { $0 }
        if !wrong.isEmpty { must[code] = wrong }

        var nicer: [String] = []
        if line.why.count > Self.longest { nicer.append("「为什么」\(line.why.count) 个字，太长：一句话说清，四十来个字") }
        if (line.why + (line.text ?? "")).contains(where: { "他她".contains($0) }) { nicer.append("写了「他」「她」：换成名字，或者「作者」") }
        nicer += kept.filter { $0.says.isEmpty && !Self.chinese($0.quote) }.map { "「\($0.quote.prefix(20))」是外文，后面写一句它说的是什么" }
        if !nicer.isEmpty { better[code] = nicer }

        guard must[code] == nil else { return }
        guard let mark = mark.kept else {
            unchecked.insert(code)
            return
        }
        func shown(_ text: String) -> String { KnowledgeWording.ended(question.numbers.spoken(text, source: question.source)) }
        let text = line.text.map(shown)
        verdicts[code] = .init(mark: mark, why: shown(line.why),
                               text: text.flatMap { SettleText.letters($0) == SettleText.letters(claim.text) ? nil : $0 },
                               checked: kept.map { .init(url: $0.url, says: $0.says.isEmpty ? $0.quote : $0.says, quote: $0.quote, on: today) })
    }

    private static func lost(_ page: VerifyAnswer.Page, _ found: Found) -> String { trouble(page, found) + "；没有就别写这一页，记号照剩下的凭据给" }

    /// 一处「查过」差在哪。「写成一页」里添的那几句也照它说
    static func trouble(_ page: VerifyAnswer.Page, _ found: Found) -> String {
        guard SettleText.letters(page.quote).count >= shortest else { return "「\(page.quote)」太短，认不出是哪一句：照抄长一点的一整句" }
        return found == .missing ? "\(page.url) 那一页上没有「\(page.quote)」这句话：照抄一句真有的"
            : "\(page.url) 打不开，没核到「\(page.quote)」：换一页打得开的"
    }

    /// 记号和凭据配不上的，说清差什么
    private func evidence(_ mark: VerifyAnswer.Mark, _ line: VerifyAnswer.Line, _ claim: VerifyQuestion.Claim, _ pages: [VerifyAnswer.Page]) -> String? {
        switch mark {
        case .confirmed:
            // 收藏本身就是原始出处的，「为什么」里写明它是
            let itself = line.why.contains("原始出处") && !line.why.contains(/(?:没|不)[^，。；]{0,8}原始出处/)
            guard pages.isEmpty, !itself, Set(claim.supports.filter(\.fair).map(\.voice)).count < 2 else { return nil }
            return "标了已证实，可没有核得到的网页，收藏里也没有两个互不相干的人这么说"
        case .wrong:
            if pages.isEmpty { return "标了有误，要有一个写得不一样的原始出处，写进「查过」" }
            return line.text == nil ? "标了有误，要写「改成」：对的是怎么回事" : nil
        case .disputed:
            guard pages.isEmpty, claim.against.isEmpty || claim.supports.isEmpty else { return nil }
            return "标了有争议，另一边是谁说的没写：写进「查过」，没有就不是有争议"
        case .unchecked: return line.pages.isEmpty ? nil : "写了没查，又给了查过的网页：查过就照查到的给记号"
        case .single, .opinion: return nil
        }
    }

    static func chinese(_ text: String) -> Bool { text.unicodeScalars.contains { ("\u{4E00}"..."\u{9FFF}").contains($0) } }
}
