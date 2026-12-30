import Foundation

// 助手和用户说过的话（AssistantRecords）。写了要让窗口知道的，推送里说一声（ChangeFeed.recordAssistant）。
extension Library {
    /// 现在这段对话：要点、要点以后的原话都在里面
    func assistantTalk() throws -> AssistantRecords.Talk? { try database.assistant.current() }

    /// all 是连要点管着的那些原话也要（给窗口看的）；不写只要要点以后的
    func assistantLines(of talk: Int64, all: Bool = false) throws -> [AssistantRecords.Line] {
        try database.assistant.lines(of: talk, after: all ? 0 : database.assistant.talk(talk)?.through ?? 0)
    }

    func assistantLine(_ id: Int64) throws -> AssistantRecords.Line? { try database.assistant.line(id) }

    /// 用户说了一句：接在现在这段后面，还没有就开一段
    func hearAssistant(_ said: String) throws -> AssistantRecords.Line {
        let line = try database.together {
            try database.assistant.add(said, to: (database.assistant.current() ?? database.assistant.begin(at: now())).id, at: now())
        }
        changes.recordAssistant()
        return line
    }

    func endAssistantLine(_ id: Int64, _ state: AssistantRecords.State, answer: String, problem: String? = nil) throws {
        try database.assistant.end(id, state, answer: answer, problem: problem, at: now())
        changes.recordAssistant()
    }

    func noteAssistant(_ round: AssistantRecords.Round, in talk: Int64) throws { try database.assistant.note(round, in: talk, at: now()) }

    func setAssistantGist(_ gist: String, through line: Int64, of talk: Int64) throws { try database.assistant.setGist(gist, through: line, of: talk) }

    func closeAssistantTalk() throws {
        try database.assistant.close(at: now())
        changes.recordAssistant()
    }
}
