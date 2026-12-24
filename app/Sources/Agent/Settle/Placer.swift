import Foundation

/// 「放哪」：一份条目问一回，不对的退一回；要新建主题的，再拿没给它看过的主题比一遍。
struct Placer: Sendable {
    struct Placed: Sendable {
        var plan: SettlePlan
        var model: String
        /// 它交回来的那一份，再问时带上
        fileprivate var answer = ""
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
        let answer = try await self.ask(SettleText.question(SettleGuides.place, question.material, again: .init(answer: placed.answer, ask: ask)), false)
        // 「新建」：比过了，还是新的。改坏了的也照原来那份：那份已经对过一遍
        let read = PlaceReader(answer.text, for: wider)
        return read.must.isEmpty ? .init(plan: read.plan, model: answer.model) : placed
    }

    private func place(_ question: PlaceQuestion) async throws -> Placed {
        let first = try await ask(SettleText.question(SettleGuides.place, question.material), false), read = PlaceReader(first.text, for: question)
        guard !(read.must + read.better).isEmpty else { return .init(plan: read.plan, model: first.model, answer: first.text) }
        let again = SettleText.Again.wrong(first.text, read.must + read.better)
        let second = try await ask(SettleText.question(SettleGuides.place, question.material, again: again), false)
        let better = PlaceReader(second.text, for: question)
        if better.must.isEmpty { return .init(plan: better.plan, model: second.model, answer: second.text) }
        // 头一回只是有几处不够好，第二回反倒写坏了：照头一回的
        if read.must.isEmpty { return .init(plan: read.plan, model: first.model, answer: first.text) }
        throw Failure(troubles: better.must)
    }
}
