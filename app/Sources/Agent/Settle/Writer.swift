import Foundation

/// 写一页：问、读、核「添」的那几句，有毛病的那几段退回去重交，最多两回。
/// 还不行的那几面不换，照旧显示上一版，别的面照收。
struct Writer: Sendable {
    struct Result: Sendable {
        var steps: [Knowledge.Settle.Step] = []
        /// 要写、没写成的几面叫什么，差在哪
        var failed: [String] = []
        var troubles: [String] = []
        /// 要写的一面都没写成
        var isBlank = false
        var model = ""
        var searched: [String] = []
    }

    /// 还有不改收不了的，最多退几回；只是最好改的，退一回
    static let rounds = 2

    let ask: SettleAsk
    let web: WebQuotes
    /// 写的那天：2026-12-23
    let today: String

    func write(_ question: WriteQuestion) async throws -> Result {
        let guide = SettleGuides.write(online: question.online)
        let first = try await ask(SettleText.question(guide, question.material), question.online)
        var asked = [first], read = await check(.read(first.text, names: question.names), question, asked)
        for round in 0..<Self.rounds {
            let parts = read.troubled(only: round > 0)
            guard !parts.isEmpty else { break }
            let again = SettleText.Again(answer: read.answer.written, ask: Self.again(read, parts))
            asked.append(try await ask(SettleText.question(guide, question.material, again: again), question.online))
            let other = WriteAnswer.read(asked.last!.text, names: question.names)
            var better = await check(read.answer.replacing(parts, with: other), question, asked)
            // 重交反而写坏了的那几段，照原来的
            let worse = parts.filter { better.weight($0) > read.weight($0) }
            if !worse.isEmpty { better = await check(read.answer.replacing(parts.subtracting(worse), with: other), question, asked) }
            read = better
        }
        read = await salvaged(read, question, asked)

        var result = Result(model: first.model, searched: asked.flatMap(\.searched))
        let wanted = question.wanted + question.page.sections.filter { $0.now.state == .must }.map(\.code), failed = wanted.filter { read.must[$0] != nil }
        result.failed = failed.compactMap { question.names[$0] }
        result.isBlank = !failed.isEmpty && failed.count == wanted.count
        result.troubles = read.troubles(Set(failed + question.page.sections.map(\.code).filter { read.must[$0] != nil }), only: true)
        result.steps = WriteSteps(read, for: question, today: today).steps
        return result
    }

    private static func again(_ read: WriteReader, _ parts: Set<String>) -> String {
        let names = parts.sorted(by: WriteAnswer.before)
        return "这几处不对：\n" + read.troubles(parts).map { "- " + $0 }.joined(separator: "\n")
            + "\n\n照上面的说明改好，只交这几段：\(names.joined(separator: "、"))，用到的「添」「查过」「没写」「挪」跟着交。别的几段不变，不用再写；别的话也不写。"
    }

    /// 退了两回，毛病只剩下核不到的那几句「添」：去掉它们，这一面照收，不为一句可有可无的话整面不写
    private func salvaged(_ read: WriteReader, _ question: WriteQuestion, _ asked: [SettleAnswer]) async -> WriteReader {
        var read = read
        for part in read.must.keys.sorted() {
            let codes = read.unproven(part)
            guard !codes.isEmpty else { continue }
            let better = await check(read.answer.dropping(codes, from: part), question, asked)
            if better.must[part] == nil { read = better }
        }
        return read
    }

    private func check(_ answer: WriteAnswer, _ question: WriteQuestion, _ asked: [SettleAnswer]) async -> WriteReader {
        let used = Set(answer.bodies.values.flatMap(KnowledgePage.cited))
        let pages = answer.added.filter { used.contains($0.key) }.values.flatMap(\.pages)
        let found = await web.prove(pages, given: question.given, online: question.online, opened: asked.flatMap(\.opened))
        return WriteReader(answer, for: question, found: found)
    }
}
