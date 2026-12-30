import Foundation

/// 沉淀那几步问 AI 的一问：能不能上网由问的人定。online 是它真有没有上网的工具（只有一部分模型有）
struct SettleAnswer: Sendable {
    var text: String
    /// 哪个模型答的
    var model: String
    var online = false
    /// 搜过哪些词、打开过哪些网址
    var searched: [String] = []
    var opened: [String] = []
}

typealias SettleAsk = @Sendable (_ question: String, _ online: Bool) async throws -> SettleAnswer

/// 查证一问：问、读、核原话（上网的打开网页找，不上网的在材料里找），不对的那几句退一回。再不对的不凑：新来的照「只有这一处来源」放上去，树上的老句子不动。
struct Verifier: Sendable {
    /// 查下来的几句，和搜过什么
    struct Result: Sendable {
        /// 查出结果的；不在里头的，树上的老句子不动
        var verdicts: [VerifyQuestion.Key: SettlePlan.Verdict] = [:]
        /// 这条收藏的总评；没让它写的、没写的没有
        var review: VerifyAnswer.Review?
        var model = ""
        var searched: [String] = []
    }

    let ask: SettleAsk
    let web: WebQuotes
    /// 查的那天：2026-12-23
    let today: String

    func verify(_ question: VerifyQuestion) async throws -> Result {
        var result = Result()
        let guide = SettleGuides.verify(online: question.online), first = try await ask(SettleText.question(guide, question.material), question.online)
        let answer = VerifyAnswer.read(question.addressed(first.text)), read = await check(answer, question, question.codes, [first])
        var done = question.codes.map { ($0, read) }, review = answer.review
        (result.model, result.searched) = (first.model, first.searched)

        let again = read.again
        if !again.codes.isEmpty {
            // 只退那几句：别的已经对了，重写一遍反而会变
            let raw = answer.raw(again.codes), ask = "这几句不对：\n" + again.troubles.map { "- " + $0 }.joined(separator: "\n")
                + "\n\n照上面的说明改好，只交这几句：\(again.codes.joined(separator: "、"))。别的句子、别的话都不写。"
                + (question.review == nil ? "" : "最后照改好的重写一行「总评」。")
            let second = try await self.ask(SettleText.question(guide, question.material, again: .init(answer: raw.isEmpty ? first.text : raw, ask: ask)),
                                            question.online)
            let fixed = VerifyAnswer.read(question.addressed(second.text)), better = await check(fixed, question, again.codes, [first, second])
            done = question.codes.map { ($0, again.codes.contains($0) ? better : read) }
            review = fixed.review ?? review
            result.searched += second.searched
        }
        for (code, read) in done {
            guard let claim = question.claim(code) else { continue }
            let why = read.unchecked.contains(code) ? Self.unlooked : "未找到可核实的出处"
            result.verdicts[claim.key] = read.verdicts[code] ?? Self.fallback(claim, question.online ? why : nil)
        }
        func shown(_ text: String) -> String { KnowledgeWording.ended(question.numbers.spoken(text, source: question.source)) }
        if question.review != nil { result.review = review.map { .init(text: shown($0.text), why: shown($0.why)) } }
        return result
    }

    private static let unlooked = "未上网查证"

    /// 这一问没问成：几句都照没查的
    static func unchecked(_ question: VerifyQuestion) -> [VerifyQuestion.Key: SettlePlan.Verdict] {
        question.claims.reduce(into: [:]) { $0[$1.key] = fallback($1, question.online ? unlooked : nil) }
    }

    /// 新来的一句没查出结果：标什么由「存」照类别定，写清差在哪。why 是 nil 的本来就没打算上网查：单一来源，只写是谁那一处
    private static func fallback(_ claim: VerifyQuestion.Claim, _ why: String?) -> SettlePlan.Verdict? {
        guard case .fresh = claim.key else { return nil }
        let alone = KnowledgeWording.alone(claim.supports.first?.name)
        guard let why else { return .init(mark: .single, why: alone) }
        return .init(why: alone + "，" + why)
    }

    /// 网页一处一处打开核过，再认记号和凭据
    private func check(_ answer: VerifyAnswer, _ question: VerifyQuestion, _ codes: [String], _ asked: [SettleAnswer]) async -> VerifyReader {
        let found = await web.prove(codes.flatMap { answer.lines[$0]?.pages ?? [] }, given: question.given, online: question.online,
                                    opened: asked.flatMap(\.opened))
        return VerifyReader(answer, for: question, codes: codes, found: found, today: today)
    }
}
