import Foundation

/// 「放哪」：一份条目问一回，不对的那几句退一回；要新建主题的，再拿没给它看过的主题比一遍。
struct Placer: Sendable {
    struct Placed: Sendable {
        var plan: SettlePlan
        var model: String
        /// 它交回来的那一份，再问时带上
        fileprivate var answer = PlaceAnswer()
    }

    /// 两回都认不得：整份先放着
    struct Failure: Error, CustomStringConvertible {
        var troubles: [String]

        var description: String { "归类的回答有错：" + troubles.joined(separator: "；") }
    }

    let ask: SettleAsk

    func place(_ entry: Knowledge.Pending, on ground: SettleGround) async throws -> Placed {
        let question = PlaceQuestion(entry, on: ground), placed = try await place(question)
        guard let (wider, ask) = question.doubt(placed.plan) else { return placed }
        let again = SettleText.Again(answer: placed.answer.written, ask: ask)
        let answer = try await self.ask(SettleText.question(SettleGuides.place, question.material, again: again), false)
        // 「新建」：比过了，还是新的。改坏了的也照原来那份：那份已经对过一遍
        let new = Set(placed.plan.topics.map(\.code)), numbers = placed.answer.numbers(on: new)
        let read = PlaceReader(placed.answer.replacing(numbers, new, with: .read(answer.text)), for: wider)
        return read.must.isEmpty ? .init(plan: read.plan, model: answer.model) : placed
    }

    private func place(_ question: PlaceQuestion) async throws -> Placed {
        let first = try await ask(SettleText.question(SettleGuides.place, question.material), false), read = PlaceReader(first.text, for: question)
        guard !(read.must + read.better).isEmpty else { return .init(plan: read.plan, model: first.model, answer: read.answer) }
        let second = try await ask(SettleText.question(SettleGuides.place, question.material, again: Self.again(first.text, read)), false)
        let answer = PlaceAnswer.read(second.text)
        let better = PlaceReader(read.isMiscounted ? answer : read.answer.replacing(Self.numbers(read), read.coded, with: answer), for: question)
        if better.must.isEmpty { return .init(plan: better.plan, model: second.model, answer: better.answer) }
        // 头一回只是有几处不够好，第二回反倒写坏了：照头一回的
        if read.must.isEmpty { return .init(plan: read.plan, model: first.model, answer: read.answer) }
        throw Failure(troubles: better.must)
    }

    /// 要改的是第几句：自己不对的，和归在不对的那几段里的
    private static func numbers(_ read: PlaceReader) -> Set<Int> { read.numbered.union(read.answer.numbers(on: read.coded)) }

    private static func again(_ answer: String, _ read: PlaceReader) -> SettleText.Again {
        let troubles = read.must + read.better
        guard !read.isMiscounted else { return .wrong(answer, troubles) }
        let names = read.numbered.sorted().map { "第 \($0) 句" } + read.coded.sorted(by: WriteAnswer.before)
        return .init(answer: answer, ask: "这几处不对：\n" + troubles.map { "- " + $0 }.joined(separator: "\n")
            + "\n\n照上面的说明改好，只交这几处：\(names.joined(separator: "、"))，一句还是四行，号照原来的；改了用到新的 N、P 的，那一段跟着交。"
            + "别的收下了，不要再交；别的话也不写。")
    }
}
