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
    /// 「查过」的几页一处都没核到的，「查过」「原来那句」没照样子写的：退一回；再不行，剩下的凭据够就照收，那几处不要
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
        if !question.online, let mark = line.mark, isAlone(mark, line, claim) {
            verdicts[code] = alone(mark, line, claim)
            return
        }
        // 不上网时，撑着它的那几处自己的网址不算「查过」：来源里已经列着了
        let kept = pages.filter { $0.found == .there && (question.online || !Self.isHeld($0.page, by: claim)) }.map(\.page), places = question.places(code)
        // 有一处核到了就够，没核到的那处不要；一处都没有的才退回去。不上网的，剩下的凭据够就不为它退
        let form = question.online ? "出处｜叫什么｜网址｜「照抄的一句原话」｜它说的是什么" : "第三方｜D1｜「照抄的一句原话」"
        let loose = kept.isEmpty ? line.garbled.map { "「查过」写的是「\($0)」，要照「\(form)」写" }
            + pages.map { Self.lost($0.page, $0.found, online: question.online) } : []
        var gone = question.online ? loose : []
        gone += line.blurred.map { "「原来那句」写的是「\($0)」，要照「C1 有遗漏｜差在哪」写" }
        for one in Set(line.remarks.flatMap(\.places)).subtracting(places.map(\.code)).sorted() { gone.append("「原来那句」写的 \(one) 不在这一句下面") }
        if !gone.isEmpty { lost[code] = gone }
        guard let mark = line.mark else {
            must[code] = [line.said.isEmpty ? "没写「记号」" : "「记号」写的是「\(line.said)」，不是那\(question.online ? "六" : "五")种里的一种"]
            return
        }
        let short = question.online ? evidence(mark, line, claim, kept) : lacking(mark, line, claim, kept)
        let wrong = [line.why.isEmpty ? "没写「为什么」" : nil, short].compactMap { $0 }
        if !wrong.isEmpty { must[code] = wrong }

        var nicer = question.online ? [] : loose
        if line.why.count > Self.longest { nicer.append("「为什么」\(line.why.count) 个字，太长：一句话说清，四十来个字") }
        if ([line.why, line.text ?? ""] + line.remarks.map(\.note)).contains(where: { $0.contains { "他她".contains($0) } }) {
            nicer.append("写了「他」「她」：换成名字；原文没写是谁的，写「没写是谁」")
        }
        nicer += kept.filter { $0.says.isEmpty && !Self.chinese($0.quote) }.map { "「\($0.quote.prefix(20))」是外文，后面写一句它说的是什么" }
        nicer += kept.filter { $0.role == nil }.map { "\($0.url) 前面写清是「出处」还是「第三方」、叫什么" }
        if line.text != nil, line.remarks.isEmpty, !places.isEmpty { nicer.append("写了「改成」，也写一行「原来那句」：\(places[0].code) 差在哪") }
        if !nicer.isEmpty { better[code] = nicer }

        guard must[code] == nil else { return }
        guard let mark = mark.kept else {
            unchecked.insert(code)
            return
        }
        verdicts[code] = .init(mark: mark, why: shown(line.why), text: rewritten(line, claim),
                               checked: kept.map { page in
                                   .init(url: page.url, says: page.says.isEmpty ? page.quote : page.says, quote: page.quote, on: today, role: page.role,
                                         name: page.name.isEmpty ? nil : page.name)
                               }, earlier: earlier(claim, kept), remarks: remarks(mark, line, places))
    }

    // MARK: - 不上网时

    /// 只算一处来源的：它自己这么标，写成「没查」也是这一种；标了别的、材料里没有反着说的、它又说不出是哪一处的，是凭记忆说的，不为它再问一回
    private func isAlone(_ mark: VerifyAnswer.Mark, _ line: VerifyAnswer.Line, _ claim: VerifyQuestion.Claim) -> Bool {
        if mark == .single || mark == .unchecked { return true }
        return line.pages.isEmpty && line.garbled.isEmpty && claim.against.isEmpty && !isBacked(mark, claim, [])
    }

    /// 新来的依据由程序写：是谁那一处。树上的老句子不动：早就证实了的，不因为这一回没比出来就降下去；
    /// 本来就是单一来源的，它说得出两处为什么只算一个来源才换依据
    private func alone(_ mark: VerifyAnswer.Mark, _ line: VerifyAnswer.Line, _ claim: VerifyQuestion.Claim) -> SettlePlan.Verdict? {
        let text = mark == .single ? rewritten(line, claim) : nil
        switch claim.key {
        case .fresh: return .init(mark: .single, why: KnowledgeWording.alone(claim.supports.first?.name), text: text)
        case .old:
            guard mark == .single, claim.mark == .single, claim.supports.count > 1, !line.why.isEmpty else { return nil }
            return .init(mark: .single, why: shown(line.why), text: text, earlier: earlier(claim, []))
        }
    }

    /// 记号在材料里有没有凭据。两个不相干的人都这么说才算已证实，光有它自己那一处的（哪怕收藏的就是官网）不算；
    /// 早就证实了的老句子有人说得相反，它掂量过还算数的，照旧。
    /// 有利害关系的人，是在夸自己卖的，还是说一件和它不相干的事，程序看不出，听 AI 的；只要这么说的里头有一个不沾利害关系
    private func isBacked(_ mark: VerifyAnswer.Mark, _ claim: VerifyQuestion.Claim, _ kept: [VerifyAnswer.Page]) -> Bool {
        switch mark {
        case .confirmed:
            let others = question.elsewhere.filter { other in kept.contains { SettleSource.same(other.url, $0.url) } }
            guard claim.mark != .confirmed else { return true }
            let voices = Set(claim.supports.filter { !$0.isHearsay }.map(\.voice) + others.map(\.voice))
            return voices.count > 1 && (claim.supports.contains(where: \.fair) || !others.isEmpty)
        case .wrong: return !kept.isEmpty
        case .disputed: return !kept.isEmpty || !(claim.against.isEmpty || claim.supports.isEmpty)
        case .single, .unchecked: return false
        case .opinion: return true
        }
    }

    /// 记号要的凭据它没写对，说清差哪一处
    private func lacking(_ mark: VerifyAnswer.Mark, _ line: VerifyAnswer.Line, _ claim: VerifyQuestion.Claim, _ kept: [VerifyAnswer.Page]) -> String? {
        guard isBacked(mark, claim, kept) else {
            let one = mark == .confirmed ? "另一个不相干的人说的" : "说得不一样的"
            return "标了\(mark.rawValue)，「查过」里没有\(one)那一处：写上它的号和照抄的原话；没有就记「单一来源」"
        }
        return mark == .wrong && line.text == nil ? Self.unfixed : nil
    }

    private static func isHeld(_ page: VerifyAnswer.Page, by claim: VerifyQuestion.Claim) -> Bool {
        claim.supports.contains { SettleSource.same($0.url, page.url) }
    }

    /// 「改成」的那句；和原来一样的不算改
    private func rewritten(_ line: VerifyAnswer.Line, _ claim: VerifyQuestion.Claim) -> String? {
        line.text.map(shown).flatMap { SettleText.letters($0) == SettleText.letters(claim.text) ? nil : $0 }
    }

    /// 老句子以前打开网页核过的几处，不上网再比一回也留着
    private func earlier(_ claim: VerifyQuestion.Claim, _ kept: [VerifyAnswer.Page]) -> [Knowledge.Check] {
        question.online ? [] : claim.checked.filter { old in !kept.contains { SettleSource.same($0.url, old.url) && $0.quote == old.quote } }
    }

    /// 号换成那一句、那条收藏，末尾的标点收拾好
    private func shown(_ text: String) -> String { KnowledgeWording.ended(question.numbers.spoken(text, source: question.source)) }

    /// 收藏里原来的几句各差在哪；上回记着差、这回没再说的，是对得上了
    private func remarks(_ mark: Knowledge.Mark, _ line: VerifyAnswer.Line, _ places: [VerifyQuestion.Place]) -> [SettlePlan.Verdict.Remark] {
        let sides = places.filter { !$0.against }
        return places.filter { !$0.source.said.isEmpty }.compactMap { place in
            if let one = line.remarks.last(where: { $0.places.contains(place.code) }) {
                return .init(said: place.source.said, fault: one.fault, note: shown(one.note))
            }
            // 标了有误、又没说原来那句怎么样：只有一处这么说的，错的就是它
            if mark == .wrong, line.remarks.isEmpty, sides == [place] { return .init(said: place.source.said, fault: .wrong, note: shown(line.why)) }
            // 不上网的看不出它对上了，上回记着的不动
            return place.source.fault == nil || !question.online ? nil : .init(said: place.source.said)
        }
    }

    private static func lost(_ page: VerifyAnswer.Page, _ found: Found, online: Bool) -> String {
        guard online else { return "材料里\(page.name.isEmpty ? page.url : page.name)那一处没有「\(page.quote)」这句话：原话一字不差地抄；没有就别写" }
        return trouble(page, found) + "；没有就别写这一页，记号照剩下的凭据给"
    }

    /// 一处「查过」差在哪。「写成一页」里添的那几句也照它说
    static func trouble(_ page: VerifyAnswer.Page, _ found: Found) -> String {
        guard SettleText.letters(page.quote).count >= shortest else { return "「\(page.quote)」太短，认不出是哪一句：照抄长一点的一整句" }
        return found == .missing ? "\(page.url) 那一页上没有「\(page.quote)」这句话：照抄一句真有的"
            : "\(page.url) 打不开，没核到「\(page.quote)」：换一页打得开的"
    }

    private static let unfixed = "标了有误，要写「改成」：对的是怎么回事"

    /// 上网的那一问，记号和凭据配不上的，说清差什么
    private func evidence(_ mark: VerifyAnswer.Mark, _ line: VerifyAnswer.Line, _ claim: VerifyQuestion.Claim, _ pages: [VerifyAnswer.Page]) -> String? {
        switch mark {
        case .confirmed:
            let voices = Set(claim.supports.filter { $0.fair && !$0.isHearsay }.map(\.voice))
            guard voices.count < 2, !pages.contains(where: { !Self.isOwnWord($0, claim) }) else { return nil }
            return pages.isEmpty ? "标了已证实，可没有核得到的网页，收藏里也没有两个互不相干的人这么说"
                : "标了已证实，可查过的只有这么说的人自己发的那条：找别处的出处、别人试过的写进「查过」，没有就记「单一来源」"
        case .wrong:
            if pages.isEmpty { return "标了有误，要有一个写得不一样的原始出处，写进「查过」" }
            return line.text == nil ? Self.unfixed : nil
        case .disputed:
            guard pages.isEmpty, claim.against.isEmpty || claim.supports.isEmpty else { return nil }
            return "标了有争议，另一边是谁说的没写：写进「查过」，没有就不是有争议"
        case .unchecked: return line.pages.isEmpty ? nil : "写了没查，又给了查过的网页：查过就照查到的给记号"
        case .single, .opinion: return nil
        }
    }

    /// 这么说的人自己发的一条：就是撑着它的那条收藏（发在推特、小红书这种谁都能发的地方），或者同一个人的另一条收藏。拿它证明不了他说得对
    private static func isOwnWord(_ page: VerifyAnswer.Page, _ claim: VerifyQuestion.Claim) -> Bool {
        let voices = Set(claim.supports.map(\.voice))
        return claim.supports.contains { SettleSource.isPost($0.item) && SettleSource.same($0.url, page.url) }
            || claim.elsewhere.contains { SettleSource.isPost($0.item) && voices.contains($0.voice) && SettleSource.same($0.url, page.url) }
    }

    static func chinese(_ text: String) -> Bool { text.unicodeScalars.contains { ("\u{4E00}"..."\u{9FFF}").contains($0) } }
}
