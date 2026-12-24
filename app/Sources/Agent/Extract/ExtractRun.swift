import Foundation

// 照一个方向问一条收藏（知识库第 02 张）：长的分几回问、合在一起；读不出来、「从」「到」对不上原文的，再问一回。
// 真拆和试跑走的都是这一套。一个方向问一回，不把几个方向拼成一问：一处读不出来几个方向一起白问，用户自己写的方向也会互相串。
struct ExtractRun {
    enum Outcome {
        case answer(ExtractAnswer)
        /// 问了两回都读不成条目：AI 的原话
        case unreadable(String)
        case failed(AIClient.Failure)
    }

    let asker: any AIAsker
    /// 方向的名字、拼好的说明、带不带「说法」那几条
    let name: String
    let instructions: String
    let settles: Bool
    /// 收藏全文开头那几行、接着的正文
    let head: String
    let body: String

    /// 问过的几段（照那一段原文记）：整队等过以后接着问没问成的，问成的不再花钱
    enum Memo: Sendable {
        case answer(ExtractAnswer)
        /// 这一段太长，分两半问
        case halve
    }

    typealias SoFar = [String: Memo]

    /// 太长的对半分开再问：最多分两回，不到这么长的不再分
    static let halvings = 2
    static let smallest = 4000

    func run(most: Int = ExtractPrompt.most, known: SoFar = [:]) async -> (outcome: Outcome, spent: ExtractSpent, soFar: SoFar) {
        var spent = ExtractSpent(), all = ExtractAnswer(), nones: [String] = [], soFar = known
        var waiting = ExtractPrompt.chunks(head: head, body: body, most: most).map { (text: $0, halved: 0) }
        while !waiting.isEmpty {
            let (chunk, halved) = waiting.removeFirst()
            func halves() -> [(text: String, halved: Int)] { ExtractPrompt.halve(chunk).map { (text: $0, halved: halved + 1) } }
            let answer: ExtractAnswer
            switch soFar[chunk] {
            case .answer(let before)?: answer = before
            case .halve?:
                waiting.insert(contentsOf: halves(), at: 0)
                continue
            case nil:
                switch await ask(head + "\n\n" + chunk, &spent) {
                case .answer(let got):
                    soFar[chunk] = .answer(got)
                    answer = got
                case .failed(let failure) where failure.reach == .shorter && halved < Self.halvings && chunk.count >= Self.smallest:
                    soFar[chunk] = .halve
                    waiting.insert(contentsOf: halves(), at: 0)
                    continue
                case let other: return (other, spent, soFar)
                }
            }
            all.entries += answer.entries
            all.dropped += answer.dropped
            if let none = answer.none { nones.append(none) }
        }
        if all.entries.isEmpty { all.none = nones.first }
        return (.answer(all), spent, soFar)
    }

    /// 一段收藏问到能用为止，最多两回
    private func ask(_ text: String, _ spent: inout ExtractSpent) async -> Outcome {
        let message = ExtractPrompt.message(direction: name, instructions: instructions, settles: settles, text: text)
        var first: ExtractAnswer?, note = ""
        for attempt in 1...2 {
            let asked = message + note
            let reply: AIClient.Reply
            switch await asker.askLong([.init(role: "user", content: asked)]) {
            case .success(let said): reply = said
            case .failure(let failure):
                spent.count(sent: asked, nil)
                // 头一回读成了、只差几处「从」「到」：再问没问成就用头一回的
                return first.map(Outcome.answer) ?? .failed(failure)
            }
            spent.count(sent: asked, reply)
            guard !Task.isCancelled else { return .failed(.init(message: "已停止")) }
            guard let read = ExtractAnswer.read(reply.text, source: text) else {
                if attempt == 2 { return first.map(Outcome.answer) ?? .unreadable(reply.text) }
                note = "\n\n上一回交回来的读不成条目。请照上面的样子交回，前后别写别的话。"
                continue
            }
            if read.lost.isEmpty || attempt == 2 { return .answer(read) }
            first = read
            note = "\n\n上一回「从」「到」里这几处对不上原文，请照原文一字不差地重抄，两头挑只出现一回的；整份重新交回：\n"
                + read.lost.map { "- 「\($0.words)」：原文里" + ($0.times == 0 ? "找不到" : "有 \($0.times) 处") }.joined(separator: "\n")
        }
        return .failed(.init(message: "没问成"))
    }
}
