import Foundation

// 交给 AI 的话怎么拼（docs/adr/0029）：只看记着的，不管问的是哪一家。
// 接口、ChatGPT 账号没有会话，每句把要带的一起发（messages），从头到尾不变的放最前面；开得了会话的，头一句带上前面说过的（opening），以后只交新的（said）。
struct AssistantScript: Sendable {
    /// 更早那些话的要点
    var gist: String?
    /// 要点以后、这一句以前的原话，从早到晚
    var past: [AssistantRecords.Line]
    var line: AssistantRecords.Line
    var timeZone: TimeZone

    /// 从头到尾都算数的规矩
    static let rules = """
        你帮用户用好他自己存下的收藏、知识库和提示词。
        - 用中文答，说大白话。先说结论，几句话说完；他要细的再细说。
        - 只说你看到的：这段聊天里说过的、交给你的材料里写着的。不知道就说不知道，不猜，不编。
        - 前面说过的都算数：他定过的照着做，后说的改掉先说的。他说「第二处」「那条」「昨天那个」，先在前面说过的里找是哪一个，找得到就直接照那个说，拿不准才反问。
        - 不写标题、粗体、表格；要分点就一行一个「- 」。
        """

    /// 没有会话的：规矩、要点、原话、这一句
    var messages: [AIClient.Message] {
        let system = gist.map { Self.rules + "\n\n更早说过的话，记成了要点：\n" + $0 } ?? Self.rules
        return [.init(role: "system", content: system)] + past.flatMap { one in
            [.init(role: "user", content: Self.said(one, timeZone)), .init(role: "assistant", content: Self.answered(one))]
        } + [.init(role: "user", content: said)]
    }

    /// 开了一段会话，头一句：前面说过的写清哪句是谁说的
    var opening: String {
        guard gist != nil || !past.isEmpty else { return said }
        var parts = ["下面是这段聊天前面说过的，接着往下说，不用重复。"]
        if let gist { parts.append("【更早说过的，记成了要点】\n" + gist) }
        if !past.isEmpty { parts.append(Self.transcript(past, timeZone)) }
        return (parts + ["【前面说过的到这里为止，下面是用户刚说的】\n" + said]).joined(separator: "\n\n")
    }

    /// 会话开着，只交这一句
    var said: String { Self.said(line, timeZone) }

    private static func said(_ line: AssistantRecords.Line, _ zone: TimeZone) -> String {
        "（\(LocalTime.minute(line.askedAt, zone))）\n\(line.said)"
    }

    private static func answered(_ line: AssistantRecords.Line) -> String {
        let answer = line.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let left = switch line.state {
        case .done: ""
        case .running, .stopped: answer.isEmpty ? "（没有答，用户停下了）" : "（说到这里，用户停下了）"
        case .failed: answer.isEmpty ? "（没有答成）" : "（说到这里断了）"
        }
        return [answer, left].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func transcript(_ lines: [AssistantRecords.Line], _ zone: TimeZone) -> String {
        lines.map { "【用户】\(said($0, zone))\n【你】\n\(answered($0))" }.joined(separator: "\n\n")
    }

    // MARK: - 压

    static func size(_ line: AssistantRecords.Line) -> Int { line.said.count + line.answer.count }

    /// 压前几句：最近的留够 keep 个字；spare 是最后几句再长也留着。0 是没有可压的
    static func folding(_ lines: [AssistantRecords.Line], keep: Int, spare: Int) -> Int {
        var left = 0
        for (index, line) in lines.enumerated().reversed() {
            left += size(line)
            if left > keep { return min(index + 1, max(lines.count - spare, 0)) }
        }
        return 0
    }

    /// 把一段聊天压成要点的那一问：接着原来的要点，加上这几句
    static func condensing(_ lines: String, gist: String?) -> [AIClient.Message] {
        let rules = """
            下面是用户和他的助手说过的话。把它记成要点，以后助手只看这份要点接着说，看不到原话。
            最先写还算数的规矩：用户定过的做法、说过不要动的东西，照他的原话记。再写做过、改过什么，说到的东西各叫什么名字、编号是多少，还有哪几件没办完。
            先后说得不一样的，只记后来的。日期照原话写。寒暄、已经作废的不写。原来的要点里还算数的都要留着，不能丢。
            一行一件，不超过 1200 字。只写要点本身。
            """
        let said = [gist.map { "【原来的要点】\n" + $0 }, "【接着说的】\n" + lines].compactMap(\.self).joined(separator: "\n\n")
        return [.init(role: "system", content: rules), .init(role: "user", content: said)]
    }

    /// 太长的一截只留头尾
    static func clipped(_ text: String, to most: Int) -> String {
        guard text.count > most else { return text }
        return "\(text.prefix(most * 2 / 3))\n（中间省略 \(text.count - most) 字）\n\(text.suffix(most / 3))"
    }
}
