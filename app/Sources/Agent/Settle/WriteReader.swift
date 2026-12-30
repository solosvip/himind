import Foundation

/// 把「写成一页」的回话照材料认一遍：要写的写了没有，标的、添的、数和命令有没有来处，每一句说法有没有着落，样子对不对（WriteForms）。
/// 「添」的那几句网页上找不找得到，外面打开看过了才认（Writer）。
struct WriteReader {
    /// 一段（表、两栏清单不算）、一句话最多几个字；还缺的最多几条
    static let longest = 320
    static let longestLine = 70
    static let mostGaps = 4
    /// 「一句话」「还缺」和 F1、F2 一样，各算一段
    static let line = "一句话"
    static let gaps = "还缺"

    /// 不改就收不了的，哪一段、一句一句
    private(set) var must: [String: [String]] = [:]
    /// 最好改的：多问一回还这样，照收
    private(set) var better: [String: [String]] = [:]

    let answer: WriteAnswer
    private let question: WriteQuestion
    private let found: [VerifyAnswer.Page: VerifyReader.Found]
    private let proof: SettleProof

    init(_ given: WriteAnswer, for question: WriteQuestion, found: [VerifyAnswer.Page: VerifyReader.Found]) {
        var answer = given
        // 可以改的那一节照原样抄了回来，等于没改
        for code in question.open where !question.wanted.contains(code) && answer.bodies[code] == question.coded(question.facet(code)?.text ?? "") {
            answer.bodies[code] = nil
        }
        self.answer = answer
        self.question = question
        self.found = found
        // 网页上核到了的，也是来处
        let pages = answer.added.values.flatMap(\.pages).filter { found[$0] == .there }
        proof = SettleProof(([question.evidence] + pages.flatMap { [$0.url, $0.quote] }).joined(separator: "\n"),
                            counts: [question.page.voices] + question.page.facets.flatMap(\.claims).map(\.sources.count))
        for code in question.open + [WriteQuestion.start.code] {
            if let text = answer.bodies[code] { read(code, text) } else if question.wanted.contains(code), !isIdle(code) { must[code] = ["\(code) 没写"] }
        }
        for one in question.page.sections { read(one.code, one.now) }
        readPage()
        readLine()
        let bare = answer.gaps.filter(\.why.isEmpty).map { "「\($0.text)」" }
        if !bare.isEmpty { better[Self.gaps] = ["没写为什么觉得该有：\(bare.joined())，照「还缺：……｜为什么」写"] }
    }

    // MARK: - 结果

    /// 收得下的几面，照页上的先后，「从哪开始」在最前
    var kept: [String] { ([WriteQuestion.start.code] + question.open).filter { answer.bodies[$0] != nil && must[$0] == nil } }

    /// 「结论」「常见误解」「有争议」这一回换成什么；空的是收掉。页上没有正文的，也就没得挑、没得比，跟着收
    var sections: [(code: String, name: String, id: String?, text: String)] {
        let page = question.page, blank = kept.isEmpty && page.own.isEmpty && page.facets.allSatisfy { $0.text.isEmpty && $0.own.isEmpty }
        return page.sections.compactMap { code, name, now in
            guard blank || must[code] == nil else { return nil }
            let text = blank || answer.emptied.contains(code) ? "" : answer.bodies[code]
            guard let text, !text.isEmpty || !now.text.isEmpty else { return nil }
            return (code, name, now.id, text)
        }
    }

    /// 页上还没有「结论」，这回也没写成（没什么可选的，或者写坏了）：照样开一面空的，正文已经是一行一件事了，页上照它在不在认；
    /// 下回也不再整页重写
    var opensVerdict: Bool {
        !kept.isEmpty && question.page.verdict.map { $0.id == nil } == true && !sections.contains { $0.code == WriteQuestion.verdict.code }
    }

    /// 有毛病的几段；only 是只要不改收不了的
    func troubled(only: Bool = false) -> Set<String> { Set(must.keys).union(only ? [] : Array(better.keys)) }

    /// 告诉它的：一句一句，前面写着是哪一段
    func troubles(_ parts: Set<String>, only: Bool = false) -> [String] {
        parts.sorted(by: WriteAnswer.before).flatMap { code in (only ? [must] : [must, better]).flatMap { $0[code] ?? [] }.map { code + "：" + $0 } }
    }

    /// 这一段有多不好：重交反而写坏了的，照原来的
    func weight(_ part: String) -> Int { (must[part]?.count ?? 0) * 100 + (better[part]?.count ?? 0) }

    /// 「添」的一句，网页上真找得到的几处
    func proved(_ code: String) -> [VerifyAnswer.Page] { (answer.added[code]?.pages ?? []).filter { found[$0] == .there } }

    /// 核不到的几句「添」
    func unproven(_ code: String) -> Set<String> {
        Set(KnowledgePage.cited(answer.bodies[code] ?? "").filter { $0.first == "N" && !unproven(added: $0).isEmpty })
    }

    /// 标在哪一面都算有着落：这一回写的、不用它写的、说了为什么不写的，上一版就没写进去、这回没再提的。写在「常见误解」「有争议」里的也算，
    /// 「结论」只说选哪个，凭什么下面还得讲，不算。光说挪去哪、那一面又没写到的不算
    private var placed: Set<String> {
        let written = (Array(answer.bodies.filter { names.contains($0.key) }.values) + [WriteQuestion.myths, WriteQuestion.clashes].map { after($0.code) })
            .flatMap(KnowledgePage.cited)
        let standing = question.standing(besides: Set(answer.bodies.keys)).compactMap(question.code)
        return Set(written).union(standing).union(answer.unused.keys).union(question.left)
    }

    /// 只能挪去这一回也写了的一面：挪去不动的那一面，那边又得重写，来回挪就没完了
    var moves: [String: String] { answer.moves.filter { question.claim($0.key) != nil && answer.bodies[$0.value] != nil && names.contains($0.value) } }

    /// 几面换成什么先后，一面不少；本来就这样排的是空的。它没写到的几面照旧接在后面，「从哪开始」没写到也还在最前
    var order: [String] {
        let all = question.page.facets.indices.map { "F\($0 + 1)" }
        let known = answer.order.filter(all.contains).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let rest = all.filter { !known.contains($0) }, isStart = { (code: String) in question.facet(code)?.name == WriteQuestion.start.name }
        let sorted = rest.filter(isStart) + known + rest.filter { !isStart($0) }
        return known.isEmpty || sorted == all ? [] : sorted
    }

    private var names: Set<String> { Set(question.open + [WriteQuestion.start.code]) }

    /// 三节里的一节写完以后的字：没重交的，照现在的
    private func after(_ code: String) -> String {
        answer.emptied.contains(code) ? "" : answer.bodies[code] ?? question.coded(question.section(code)?.text ?? "")
    }

    /// 从没写过、说法又一句都用不上的一面，可以空着
    private func isIdle(_ code: String) -> Bool { question.facet(code)?.text.isEmpty == true && question.asked(code).allSatisfy(placed.contains) }

    // MARK: - 一面一面

    private mutating func read(_ code: String, _ text: String) {
        let wrong = groundless(text), cited = KnowledgePage.cited(text)
        var nicer: [String] = []
        let placed = placed, lost = question.asked(code).filter { !placed.contains($0) }
        if let one = lost.first {
            nicer.append("\(lost.joined(separator: "、")) 没着落：写进正文、标上 [^\(one)] 这样的记号；用不上的写一行「没写：\(one)｜为什么」")
        }
        nicer += WriteForms.rows(text)
        if cited.isEmpty { nicer.append("一处出处都没标：有出处的话，后面标上 [^S12] 这样的记号") }
        let size = PageForm.size(text, prose: true), most = max(Self.longest, PageForm.size(question.facet(code)?.text ?? "", prose: true))
        if Self.isLong(size, most) { nicer.append("写了 \(size) 个字，太长：\(most) 个字以内") }
        nicer += WriteForms.tables(text) + wording(Self.plain(text))
        if !wrong.isEmpty { must[code] = wrong }
        if !nicer.isEmpty { better[code] = nicer }
    }

    /// 「结论」「常见误解」「有争议」：没交的照旧，记着要写的得有个交代。样子写坏了页上就散了，不收
    private mutating func read(_ code: String, _ now: WriteQuestion.Section) {
        let isClashes = code == WriteQuestion.clashes.code, isVerdict = code == WriteQuestion.verdict.code, text = answer.bodies[code]
        var wrong: [String] = [], nicer: [String] = []
        if let text {
            let form = isClashes ? (must: WriteForms.clashes(text), better: unnamed(text)) : isVerdict ? WriteForms.verdict(text) : WriteForms.myths(text)
            wrong = groundless(text) + form.must
            let untrue = isVerdict ? KnowledgePage.cited(text).filter { question.claim($0)?.mark == .wrong } : []
            if !untrue.isEmpty { wrong.append("\(untrue.joined(separator: "、")) 标着有误，不能拿来定选哪个") }
            if kept.isEmpty, KnowledgePage.cited(text).contains(where: { $0.first == "N" }) { wrong.append("「添」的一句没处放：别的几段都没写，这儿就别用它") }
            nicer = form.better + wording(Self.plain(text))
        } else if now.state == .must, !answer.emptied.contains(code) {
            wrong = [now.text.isEmpty ? "没写：什么情况选什么、要付出什么，写成三栏的表；没什么可选可做的，底下写「没有」"
                : "没写：它讲的那几句变了，照现在的重写；用不着了，底下写「没有」"]
        }
        let told = Set(KnowledgePage.cited(after(code))).union(answer.unused.keys), silent = question.due(code).filter { !told.contains($0) }
        if !silent.isEmpty {
            nicer.append(silent.joined(separator: "、") + (isClashes ? " 标着有争议，这一节里没有：写成一件，几方各说什么、怎么看"
                : " 标着有误，这一节里没有：信的人多的写成一行，不多的写一行「没写：\(silent[0])｜为什么」"))
        }
        if !wrong.isEmpty { must[code] = wrong }
        if !nicer.isEmpty { better[code] = nicer }
    }

    /// 没有来处的：标的号、「添」的那几句、数和命令
    private func groundless(_ text: String) -> [String] {
        let cited = KnowledgePage.cited(text), strange = cited.filter { question.claim($0) == nil && answer.added[$0] == nil && $0 != WriteQuestion.gone }
        var wrong: [String] = []
        if cited.contains(WriteQuestion.gone) { wrong.append("还留着标了 [^\(WriteQuestion.gone)] 的话：撑着它的说法已经拿掉了，这句话也去掉") }
        if !strange.isEmpty { wrong.append("标了 \(strange.joined(separator: "、"))，材料里没有这个号，也没写「添」") }
        wrong += cited.filter { $0.first == "N" && answer.added[$0] != nil }.flatMap(unproven(added:))
        // 横条画多长算满，是它自己定的
        let missing = proof.missing(in: text.replacing(/[（(]\s*横条[^（）()\n]*[）)]/, with: ""))
        if !missing.isEmpty { wrong.append(Self.unknown(missing) + "。数、命令、网址照 S 里的原样写，没有的去掉") }
        return wrong
    }

    /// 「添」的一句差什么；空的是核到了
    private func unproven(added code: String) -> [String] {
        guard let one = answer.added[code] else { return [] }
        guard question.online else { return ["这一问不能上网，「添 \(code)」不收：把它和用到它的话去掉，缺的写进「还缺」"] }
        let proved = proved(code)
        guard !proved.isEmpty else {
            let wrong = one.garbled.map { "「查过」写的是「\($0)」，要照「出处｜叫什么｜网址｜「照抄的一句原话」｜它说的是什么」写" }
                + one.pages.map { VerifyReader.trouble($0, found[$0] ?? .unseen) + "；没有就把「添 \(code)」和用到它的话去掉" }
            return wrong.isEmpty ? ["「添 \(code)」没写「查过」：在哪一页看到的、原话是什么"] : wrong
        }
        let missing = SettleProof(proved.flatMap { [$0.url, $0.quote] }.joined(separator: "\n")).missing(in: one.text)
        return missing.isEmpty ? [] : ["「添 \(code)」里的 \(missing.joined(separator: "、"))，「查过」抄的那句原话里没有：抄带着它的那一行"]
    }

    /// 「有争议」里一个人说的几句，看不看得出是谁。正文不查：每一行后面页上自己会写是谁说的
    private func unnamed(_ text: String) -> [String] {
        let talk = PageForm.talk(text), plain = Self.plain(talk), codes = KnowledgePage.cited(talk).filter { isUnnamed($0, plain) }
        return codes.isEmpty ? [] : ["\(codes.joined(separator: "、")) 是一个人说的，这一段看不出是谁说的"]
    }

    /// 一个人说的、一个人的看法，这一段里得看得出是谁：说这话的人，查到的出处叫什么、「发布的人」「官方」这么写，都算。
    /// 整页只有一处来源的，写「作者」也算
    private func isUnnamed(_ code: String, _ text: String) -> Bool {
        guard let claim = question.claim(code), claim.mark == .single || claim.mark == .opinion else { return false }
        if question.page.voices <= 1, text.contains(/作者|有人|一位/) { return false }
        let origins = claim.checked.filter { $0.role == .origin }
        if !origins.isEmpty, text.contains(/发布(?:的人|者|页)|官方|官网/) { return false }
        let names = claim.sources.filter { $0.relation != .against }.compactMap(\.from.name) + origins.compactMap(\.name)
        let calls = names.flatMap(Self.calls), letters = SettleText.letters(text)
        return !calls.isEmpty && !calls.contains(where: letters.contains)
    }

    /// 一个人怎么叫都算：Mira Lunden 写成 Mira 也行，lunden/kettle-notes 这样的仓库写成 lunden 也行，括号里的不用写。
    /// 光是一个数的不算名字
    private static func calls(_ name: String) -> [String] {
        let short = String(name.prefix { !"（(｜|".contains($0) }), words = short.split { $0.isWhitespace || $0 == "/" }.filter { $0.count > 2 }.map(String.init)
        return ([name, short] + words).map(SettleText.letters).filter { $0.count > 1 && $0.contains(where: \.isLetter) }
    }

    private func wording(_ text: String) -> [String] {
        let people = Set(question.page.facets.flatMap(\.claims).flatMap(\.sources).flatMap { [$0.from.author, $0.from.who ?? ""] })
        return Self.wording(text, question.numbers, question.evidence, people: people)
    }

    /// 说话的样子。people 是材料里的几个人：名字里带着「我」「他」的不算
    static func wording(_ text: String, _ numbers: SettleNumbers, _ evidence: String, people: Set<String>) -> [String] {
        var said = text.split(separator: "\n").filter { !$0.drop(while: \.isWhitespace).hasPrefix(">") }.joined(separator: "\n")
        var found: [String] = []
        if numbers.spoken(said, source: evidence) != said { found.append("把 S12、F2 这种号写进了句子里，读的人看不懂") }
        // 引号里教人照着念的「我」照留
        said = said.replacing(/「[^」\n]*」|『[^』\n]*』|“[^”\n]*”|"[^"\n]*"|`[^`\n]*`/, with: "")
        for name in people where !name.isEmpty { said = said.replacingOccurrences(of: name, with: "") }
        let words = said.replacing(/其他|吉他|他人|自我/, with: "")
            .matches(of: /[他她]们?|我们?|收藏里|文章(?:里|中)?(?:介绍|提到|讲)|总之|综上|已证实|单一来源/).map { String($0.output) }
        if !words.isEmpty { found.append("写了「\(Set(words).sorted().joined(separator: "」「"))」：说到人写名字，记号的名字、套话不写") }
        return found
    }

    // MARK: - 整页

    /// 整页太长的，叫最长的几节各去掉三分之一，去到够为止。各节一起重写的一回，写了的都算；平常只算这一回写长了的，没动过的叫它收也收不着。
    /// 「结论」那三节有几行、一行多长另外管着，不在这儿收
    private mutating func readPage() {
        let page = question.page, count = { (text: String) in PageForm.size(text) }
        let sizes = zip(1..., page.facets).map { number, facet in
            let code = "F\(number)", text = facet.isOpen ? answer.bodies[code] ?? facet.text : facet.text
            return (code: code, old: count(facet.text), new: count(text))
        }
        let others = page.own + page.facets.flatMap(\.own) + page.sections.map { after($0.code) } + [answer.bodies[WriteQuestion.start.code] ?? ""]
        let total = sizes.map(\.new).reduce(0, +) + others.map(count).reduce(0, +)
        guard Self.isLong(total, page.most) else { return }
        let written = sizes.filter { answer.bodies[$0.code] != nil && (page.isWhole || $0.new > $0.old) }
        var extra = total - page.most
        for one in written.sorted(by: { $0.new > $1.new }).prefix(3) where extra > 0 {
            better[one.code, default: []].append("整页 \(total) 个字，太长，最多 \(page.most) 个：这一节写了 \(one.new) 个字，去掉三分之一。"
                + "留下会让人改主意的、照着做要用的，别的写进「没写」")
            extra -= one.new / 3
        }
    }

    private mutating func readLine() {
        guard !question.page.lineOwned else { return }
        guard let line = answer.line, !line.isEmpty else {
            better[Self.line] = ["没写"]
            return
        }
        if Self.isSame(line) {
            if question.page.line.isEmpty { better[Self.line] = ["原来没有，不能写「不变」"] }
            return
        }
        let missing = proof.missing(in: line), size = PageForm.size(line)
        if !missing.isEmpty { must[Self.line] = [Self.unknown(missing)] }
        if size > Self.longestLine { better[Self.line] = ["写了 \(size) 个字，太长：五十个字以内"] }
    }

    private static func unknown(_ missing: [String]) -> String { "材料里找不到这几样：" + missing.joined(separator: "、") }

    static func isSame(_ line: String) -> Bool { SettleText.letters(line) == "不变" }

    // MARK: - 小件

    /// 超出不到一成的算了：为几十个字再问一回，不值
    private static func isLong(_ size: Int, _ most: Int) -> Bool { size * 10 > most * 11 }

    /// 只留给人读的字：记号、代码块去掉
    static func plain(_ text: String) -> String {
        SettleText.fenced(text).filter { !$0.inside }.map { String($0.line) }.joined(separator: "\n").replacing(/\[\^[^\]\s]+\]/, with: "")
    }
}
