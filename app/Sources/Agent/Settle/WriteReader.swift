import Foundation

/// 把「写成一页」的回话照材料认一遍：要写的写了没有，标的、添的、数和命令有没有来处，每一句说法有没有着落，看不看得出是谁说的。
/// 「添」的那几句网页上找不找得到，外面打开看过了才认（Writer）。
struct WriteReader {
    /// 一段、整页、一句话最多几个字；还缺的最多几条
    static let longest = 320
    static let longestPage = 1100
    static let longestLine = 60
    static let mostGaps = 3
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

    init(_ answer: WriteAnswer, for question: WriteQuestion, found: [VerifyAnswer.Page: VerifyReader.Found]) {
        self.answer = answer
        self.question = question
        self.found = found
        // 网页上核到了的，也是来处
        let pages = answer.added.values.flatMap(\.pages).filter { found[$0] == .there }
        proof = SettleProof(([question.evidence] + pages.flatMap { [$0.url, $0.quote] }).joined(separator: "\n"),
                            counts: [question.page.voices] + question.page.facets.flatMap(\.claims).map(\.sources.count))
        for code in question.wanted + [WriteQuestion.start.code] {
            if let text = answer.bodies[code] { read(code, text) } else if question.wanted.contains(code), !isIdle(code) { must[code] = ["\(code) 没写"] }
        }
        readPage()
        readLine()
        let bare = answer.gaps.filter(\.why.isEmpty).map { "「\($0.text)」" }
        if !bare.isEmpty { better[Self.gaps] = ["没写为什么觉得该有：\(bare.joined())，照「还缺：……｜为什么」写"] }
    }

    // MARK: - 结果

    /// 收得下的几面，照页上的先后，「从哪开始」在最前
    var kept: [String] { ([WriteQuestion.start.code] + question.wanted).filter { answer.bodies[$0] != nil && must[$0] == nil } }

    /// 有毛病的几段；only 是只要不改收不了的
    func troubled(only: Bool = false) -> Set<String> { Set(must.keys).union(only ? [] : Array(better.keys)) }

    /// 告诉它的：一句一句，前面写着是哪一段
    func troubles(_ parts: Set<String>) -> [String] {
        parts.sorted(by: WriteAnswer.before).flatMap { code in [must, better].flatMap { $0[code] ?? [] }.map { code + "：" + $0 } }
    }

    /// 这一段有多不好：重交反而写坏了的，照原来的
    func weight(_ part: String) -> Int { (must[part]?.count ?? 0) * 100 + (better[part]?.count ?? 0) }

    /// 「添」的一句，网页上真找得到的几处
    func proved(_ code: String) -> [VerifyAnswer.Page] { (answer.added[code]?.pages ?? []).filter { found[$0] == .there } }

    /// 核不到的几句「添」
    func unproven(_ code: String) -> Set<String> {
        Set(KnowledgePage.cited(answer.bodies[code] ?? "").filter { $0.first == "N" && !unproven(added: $0).isEmpty })
    }

    /// 标在哪一面都算有着落：这一回写的、不用它写的、说了为什么不写的，上一版就没写进去、这回没再提的。
    /// 光说挪去哪、那一面又没写到的不算
    private var placed: Set<String> {
        let written = answer.bodies.filter { names.contains($0.key) }.values.flatMap(KnowledgePage.cited)
        return Set(written).union(question.standing.compactMap(question.code)).union(answer.unused.keys).union(question.left)
    }

    /// 只能挪去这一回也写了的一面：挪去不动的那一面，那边又得重写，来回挪就没完了
    var moves: [String: String] { answer.moves.filter { question.claim($0.key) != nil && answer.bodies[$0.value] != nil && names.contains($0.value) } }

    private var names: Set<String> { Set(question.wanted + [WriteQuestion.start.code]) }

    /// 从没写过、说法又一句都用不上的一面，可以空着
    private func isIdle(_ code: String) -> Bool { question.facet(code)?.text.isEmpty == true && question.asked(code).allSatisfy(placed.contains) }

    // MARK: - 一面一面

    private mutating func read(_ code: String, _ text: String) {
        var wrong: [String] = [], nicer: [String] = []
        let cited = KnowledgePage.cited(text), plain = Self.plain(text)
        let strange = cited.filter { question.claim($0) == nil && answer.added[$0] == nil && $0 != WriteQuestion.gone }
        if cited.contains(WriteQuestion.gone) { wrong.append("还留着标了 [^\(WriteQuestion.gone)] 的话：撑着它的说法已经拿掉了，这句话也去掉") }
        if !strange.isEmpty { wrong.append("标了 \(strange.joined(separator: "、"))，材料里没有这个号，也没写「添」") }
        wrong += cited.filter { $0.first == "N" && answer.added[$0] != nil }.flatMap(unproven(added:))
        let missing = proof.missing(in: text)
        if !missing.isEmpty { wrong.append(Self.unknown(missing) + "。数、命令、网址照 S 里的原样写，没有的去掉") }

        let placed = placed, lost = question.asked(code).filter { !placed.contains($0) }
        if let one = lost.first {
            nicer.append("\(lost.joined(separator: "、")) 没着落：写进正文、标上 [^\(one)] 这样的记号；用不上的写一行「没写：\(one)｜为什么」")
        }
        let unnamed = cited.filter { isUnnamed($0, plain) }
        if !unnamed.isEmpty { nicer.append("\(unnamed.joined(separator: "、")) 是一个人说的，这一段看不出是谁说的") }
        if text.prefixMatch(of: /(?:[-*]\s+|[0-9]+[.、]\s*)?\*\*[^*\n]+\*\*/) == nil { nicer.append("开头少一句加粗的结论") }
        if cited.isEmpty { nicer.append("一处出处都没标：有出处的话，后面标上 [^S12] 这样的记号") }
        let size = Self.size(text), most = max(Self.longest, Self.size(question.facet(code)?.text ?? ""))
        if size > most { nicer.append("写了 \(size) 个字，太长：\(most) 个字以内") }
        nicer += wording(plain)
        if !wrong.isEmpty { must[code] = wrong }
        if !nicer.isEmpty { better[code] = nicer }
    }

    /// 「添」的一句差什么；空的是核到了
    private func unproven(added code: String) -> [String] {
        guard let one = answer.added[code] else { return [] }
        guard question.online else { return ["这一问不能上网，「添 \(code)」不收：把它和用到它的话去掉，缺的写进「还缺」"] }
        let proved = proved(code)
        guard !proved.isEmpty else {
            let wrong = one.garbled.map { "「查过」写的是「\($0)」，要照「网址｜「照抄的一句原话」｜它说的是什么」写" }
                + one.pages.map { VerifyReader.trouble($0, found[$0] ?? .unseen) + "；没有就把「添 \(code)」和用到它的话去掉" }
            return wrong.isEmpty ? ["「添 \(code)」没写「查过」：在哪一页看到的、原话是什么"] : wrong
        }
        let missing = SettleProof(proved.flatMap { [$0.url, $0.quote] }.joined(separator: "\n")).missing(in: one.text)
        return missing.isEmpty ? [] : ["「添 \(code)」里的 \(missing.joined(separator: "、"))，「查过」抄的那句原话里没有：抄带着它的那一行"]
    }

    /// 一个人说的、一个人的看法，这一段里得看得出是谁。整页只有一处来源的，写「作者」也算
    private func isUnnamed(_ code: String, _ text: String) -> Bool {
        guard let claim = question.claim(code), claim.mark == .single || claim.mark == .opinion else { return false }
        if question.page.voices <= 1, text.contains(/作者|有人|一位/) { return false }
        let calls = claim.sources.filter { $0.relation != .against }.compactMap(\.from.name).flatMap(Self.calls), letters = SettleText.letters(text)
        return !calls.isEmpty && !calls.contains(where: letters.contains)
    }

    /// 一个人怎么叫都算：Mira Lunden 写成 Mira 也行，括号里的不用写
    private static func calls(_ name: String) -> [String] {
        let short = String(name.prefix { !"（(｜|".contains($0) }), words = short.split(whereSeparator: \.isWhitespace).filter { $0.count > 2 }.map(String.init)
        return ([name, short] + words).map(SettleText.letters).filter { $0.count > 1 }
    }

    /// 说话的样子
    private func wording(_ text: String) -> [String] {
        var said = text.split(separator: "\n").filter { !$0.drop(while: \.isWhitespace).hasPrefix(">") }.joined(separator: "\n")
        var found: [String] = []
        if question.numbers.spoken(said, source: question.evidence) != said { found.append("把 S12、F2 这种号写进了句子里，读的人看不懂") }
        // 引号里教人照着念的「我」照留
        said = said.replacing(/「[^」\n]*」|『[^』\n]*』|“[^”\n]*”|"[^"\n]*"|`[^`\n]*`/, with: "")
        let people = Set(question.page.facets.flatMap(\.claims).flatMap(\.sources).flatMap { [$0.from.author, $0.from.who ?? ""] })
        for name in people where !name.isEmpty { said = said.replacingOccurrences(of: name, with: "") }
        let words = said.replacing(/其他|吉他|他人|自我/, with: "")
            .matches(of: /[他她]们?|我们?|收藏里|文章(?:里|中)?(?:介绍|提到|讲)|总之|综上|已证实|单一来源/).map { String($0.output) }
        if !words.isEmpty { found.append("写了「\(Set(words).sorted().joined(separator: "」「"))」：说到人写名字，记号的名字、套话不写") }
        return found
    }

    // MARK: - 整页

    private mutating func readPage() {
        let page = question.page, codes = page.facets.indices.map { "F\($0 + 1)" }
        let sizes = zip(codes, page.facets).map { code, facet in
            let text = facet.writes ? answer.bodies[code] ?? facet.text : facet.text
            return (code: code, old: Self.size(facet.text), new: Self.size(text), own: facet.own.map(Self.size).reduce(0, +))
        }
        let total = sizes.map { $0.new + $0.own }.reduce(0, +) + page.own.map(Self.size).reduce(0, +) + Self.size(answer.bodies[WriteQuestion.start.code] ?? "")
        guard total > Self.longestPage, let most = sizes.filter({ $0.new > $0.old }).max(by: { $0.new < $1.new }) else { return }
        better[most.code, default: []].append("整页 \(total) 个字，太长：把这一段收短，整页一千字以内")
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
        let missing = proof.missing(in: line), size = Self.size(line)
        if !missing.isEmpty { must[Self.line] = [Self.unknown(missing)] }
        if size > Self.longestLine { better[Self.line] = ["写了 \(size) 个字，太长：六十个字以内"] }
    }

    private static func unknown(_ missing: [String]) -> String { "材料里找不到这几样：" + missing.joined(separator: "、") }

    static func isSame(_ line: String) -> Bool { SettleText.letters(line) == "不变" }

    // MARK: - 小件

    /// 只留给人读的字：记号、代码块去掉
    private static func plain(_ text: String) -> String {
        SettleText.fenced(text).filter { !$0.inside }.map { String($0.line) }.joined(separator: "\n").replacing(/\[\^[^\]\s]+\]/, with: "")
    }

    /// 几个字：代码块、网址不算
    private static func size(_ text: String) -> Int { SettleText.width(plain(text).replacing(/https?:\/\/[^\s）)]+/, with: "")) }
}
