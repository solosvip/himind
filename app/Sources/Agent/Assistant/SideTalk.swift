import Foundation

/// 聊天以外另开的一段来回（写报告、整理收藏）：开得了会话的接着说，开不了的把前面的一起再带一遍。每一问都记账（assistant_rounds）
struct SideTalk: Sendable {
    let library: Library
    let line: AssistantRecords.Line
    let asker: any AIAsker
    private var talk: (any AITalk)?
    private var messages: [AIClient.Message] = []

    init(library: Library, line: AssistantRecords.Line, asker: any AIAsker) { (self.library, self.line, self.asker) = (library, line, asker) }

    /// rules 是从头到尾都算数的规矩。开不成的回为什么
    mutating func open(_ rules: String) async -> AIClient.Failure? {
        switch await asker.talk(rules) {
        case .success(let opened): talk = opened
        case .failure(let failure): return failure
        case nil: messages = [.init(role: "system", content: rules)]
        }
        return nil
    }

    mutating func ask(_ text: String, did: AssistantHands.Did, _ heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
        let began = ContinuousClock.now, result: Result<String, AIClient.Failure>, sent: Int
        if let talk {
            sent = text.count
            result = await talk.say(text, heard: heard)
        } else {
            messages.append(.init(role: "user", content: text))
            sent = messages.reduce(0) { $0 + $1.content.count }
            result = await asker.askLong(messages, heard: heard)
            if case .success(let reply) = result { messages.append(.init(role: "assistant", content: reply)) }
        }
        var round = AssistantRecords.Round(line: line.id, model: asker.name, sent: sent, got: 0,
                                           milliseconds: Int((ContinuousClock.now - began) / .milliseconds(1)), did: [did])
        switch result {
        case .success(let reply): round.got = reply.count
        case .failure(let failure): round.problem = failure.message
        }
        do { try await library.noteAssistant(round, in: line.talk) } catch { AgentLog.write("助手：另开的这一问没记上：\(error)") }
        return result
    }

    mutating func close() async {
        await talk?.close()
        talk = nil
        messages = []
    }
}
