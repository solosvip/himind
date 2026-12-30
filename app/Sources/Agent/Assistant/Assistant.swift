import Foundation
import Shared
import Synchronization

/// 助手（docs/adr/0028、0029）：用户说一句，接着前面的问他给「助手」选的模型，边写边留着给窗口看。
/// - 说的、答的先记进资料库再交出去；AI 那边的会话（AITalk）只为快，最多开一段。
/// - 会话和记着的对得上才接着说：同一段对话、模型没换、要点没重压过、上一句就是它答的。对不上就照记着的另开。
/// - 原话攒多了，答完以后把更早的压成要点，不挡着下一句。模型说太长，当场压掉一半再问一回。
actor Assistant {
    /// 都是多少个字。各家一次能收多长不知道，定一个都收得下的
    struct Limits: Sendable {
        /// 要点以后的原话攒到 most 就压，最近的留 keep
        var most = 30_000, keep = 8_000
        /// 一段会话里来回加起来到了就照记着的另开一段
        var session = 120_000
        /// 要点最长留多少
        var gist = 3_000
        /// 接着说的那一问多快就断了，算会话早就没了（不是这一句的事），另开一段再问一回
        var quick: Duration = .seconds(30)
    }

    private struct Session {
        let talk: any AITalk
        /// 哪一段对话、选的哪个模型、开的时候要点管到哪一句
        let id: Int64, chosen: [String?], gist: Int64
        /// 最近一句是它答的哪一句
        var last: Int64
        var used = 0
    }

    private struct Answering {
        let line: Int64
        let draft: Draft
        let task: Task<Void, Never>
    }

    /// 写到哪了：模型写一截加一截
    private final class Draft: Sendable {
        private let written = Mutex("")
        var text: String { written.withLock { $0 } }
        func add(_ piece: String) { written.withLock { $0 += piece } }
        func clear() { written.withLock { $0 = "" } }
    }

    private let library: Library
    private let models: AIModelBook
    private let limits: Limits
    /// 有一句正要记、正在答：这时候再说一句回 409
    private var taken = false
    private var answering: Answering?
    private var session: Session?
    private var folding: Task<Bool, Never>?
    /// 没压成的那回原话有多长：再攒四分之一才又试，不每句都白问一回
    private var unfolded = 0

    init(library: Library, models: AIModelBook, limits: Limits = Limits()) {
        (self.library, self.models, self.limits) = (library, models, limits)
    }

    // MARK: - 给窗口的

    func talk() async throws -> AssistantAPI.Talk {
        guard let talk = try await library.assistantTalk() else { return .init(lines: []) }
        return .init(lines: try await library.assistantLines(of: talk.id, all: true).map(shown))
    }

    func line(_ id: Int64) async throws -> AssistantAPI.Line? { try await library.assistantLine(id).map(shown) }

    func say(_ text: String) async throws -> AssistantAPI.Line {
        guard !taken else { throw Rejection(status: 409, message: "上一句还没有答完") }
        taken = true
        do {
            guard let asker = try await models.asker(for: .assistant) else {
                throw Rejection(status: AssistantAPI.noModelStatus, message: AssistantAPI.noModel)
            }
            let chosen = try await library.chosenModel(for: .assistant), line = try await library.hearAssistant(text), draft = Draft()
            answering = Answering(line: line.id, draft: draft, task: Task { await self.answer(line, asker, chosen, draft) })
            return shown(line)
        } catch {
            taken = false
            throw error
        }
    }

    func halt() async throws -> AssistantAPI.Talk {
        await quiet()
        return try await talk()
    }

    func fresh() async throws -> AssistantAPI.Talk {
        await quiet()
        await leave()
        try await library.closeAssistantTalk()
        return try await talk()
    }

    /// 后台要停了：答到一半的留着已经写出来的
    func stop() async {
        await quiet()
        folding?.cancel()
        _ = await folding?.value
        await leave()
    }

    /// 答完了、压完了（检查用）
    func idle() async {
        while let answering { await answering.task.value }
        _ = await folding?.value
    }

    private func quiet() async {
        answering?.task.cancel()
        await answering?.task.value
    }

    /// 正在答的带上写到哪了；记着「正在答」、其实没人在答的，是上回答到一半关了
    private func shown(_ line: AssistantRecords.Line) -> AssistantAPI.Line {
        let mine = answering?.line == line.id || (taken && answering == nil)
        let state = line.state == .running && !mine ? .stopped : line.state
        return .init(id: line.id, said: line.said, askedAt: line.askedAt, state: state,
                     answer: line.state == .running && answering?.line == line.id ? answering?.draft.text ?? "" : line.answer, problem: line.problem)
    }

    // MARK: - 答一句

    private func answer(_ line: AssistantRecords.Line, _ asker: any AIAsker, _ chosen: [String?], _ draft: Draft) async {
        let result = await reply(to: line, asker, chosen, draft)
        do {
            switch result {
            case .success(let text): try await library.endAssistantLine(line.id, .done, answer: text)
            case .failure where Task.isCancelled: try await library.endAssistantLine(line.id, .stopped, answer: draft.text)
            case .failure(let failure): try await library.endAssistantLine(line.id, .failed, answer: draft.text, problem: failure.plain)
            }
        } catch {
            AgentLog.write("助手：答完了没记上：\(error)")
        }
        (answering, taken) = (nil, false)
        if case .success = result { foldLater(line.talk, asker) }
    }

    private func reply(to line: AssistantRecords.Line, _ asker: any AIAsker, _ chosen: [String?], _ draft: Draft) async -> Result<String, AIClient.Failure> {
        var again = (fresh: false, shorter: false)
        while true {
            let began = ContinuousClock.now, resumed: Bool, result: Result<String, AIClient.Failure>
            do { (result, resumed) = try await put(line, asker, chosen, draft) } catch {
                AgentLog.write("助手：读不出前面说过的：\(error)")
                return .failure(.init(message: "无法读取之前的对话，详细信息已记录在后台日志中"))
            }
            guard case .failure(let failure) = result, draft.text.isEmpty, !Task.isCancelled else { return result }
            if failure.reach == .shorter, !again.shorter {
                again.shorter = true
                guard await halve(line, asker) else { return result }
            } else if resumed, !again.fresh, failure.reach == .unsure, failure.temporary == nil, .now - began < limits.quick {
                again.fresh = true
            } else {
                return result
            }
        }
    }

    /// 交一回：接得上就接着说，接不上另开；没有会话这回事的，把要带的一起发
    private func put(_ line: AssistantRecords.Line, _ asker: any AIAsker, _ chosen: [String?],
                     _ draft: Draft) async throws -> (Result<String, AIClient.Failure>, resumed: Bool) {
        guard let talk = try await library.assistantTalk() else { throw Rejection(status: 404, message: "这段对话已经收起") }
        let past = try await library.assistantLines(of: talk.id).filter { $0.id < line.id }
        let script = AssistantScript(gist: talk.gist, past: past, line: line, timeZone: library.timeZone)
        let before = past.last?.id ?? talk.through
        if let session, session.talk.isOpen, session.id == talk.id, session.chosen == chosen, session.gist == talk.through, session.last == before,
           session.used < limits.session {
            return (await say(script.said, on: session, line, asker, draft), true)
        }
        await leave()
        switch await asker.talk(AssistantScript.rules) {
        case .success(let opened):
            let session = Session(talk: opened, id: talk.id, chosen: chosen, gist: talk.through, last: before)
            return (await say(script.opening, on: session, line, asker, draft), false)
        case .failure(let failure): return (.failure(failure), false)
        case nil:
            let messages = script.messages, began = ContinuousClock.now
            let result = await asker.ask(messages) { draft.add($0) }
            await note(line.talk, line.id, asker, messages.reduce(0) { $0 + $1.content.count }, result.map { .init(text: $0) }, began)
            return (result, false)
        }
    }

    private func say(_ text: String, on opened: Session, _ line: AssistantRecords.Line, _ asker: any AIAsker,
                     _ draft: Draft) async -> Result<String, AIClient.Failure> {
        session = opened
        let began = ContinuousClock.now, result = await opened.talk.say(text) { draft.add($0) }
        await note(line.talk, line.id, asker, text.count, result.map { .init(text: $0) }, began)
        guard case .success(let answer) = result else {
            await leave()
            return result
        }
        session?.last = line.id
        session?.used += text.count + answer.count
        return result
    }

    /// 会话关掉；没开着的什么也不做
    private func leave() async {
        let left = session
        session = nil
        await left?.talk.close()
    }

    private func note(_ talk: Int64, _ line: Int64?, _ asker: any AIAsker, _ sent: Int, _ result: Result<AIClient.Reply, AIClient.Failure>,
                      _ began: ContinuousClock.Instant) async {
        let took = (ContinuousClock.now - began) / .milliseconds(1), problem: String?, reply: AIClient.Reply?
        switch result {
        case .success(let got): (reply, problem) = (got, nil)
        case .failure(let failure): (reply, problem) = (nil, failure.message)
        }
        let round = AssistantRecords.Round(line: line, model: asker.name, sent: sent, got: reply?.text.count ?? 0, milliseconds: Int(took), cost: reply?.cost,
                                           problem: problem)
        do { try await library.noteAssistant(round, in: talk) } catch { AgentLog.write("助手：这一问没记上：\(error)") }
    }

    // MARK: - 压成要点

    /// 答完了看一眼：原话攒够了就在后面压
    private func foldLater(_ talk: Int64, _ asker: any AIAsker) {
        guard folding == nil else { return }
        folding = Task {
            let did = await foldIfLong(talk, asker)
            folding = nil
            return did
        }
    }

    private func foldIfLong(_ talk: Int64, _ asker: any AIAsker) async -> Bool {
        guard let lines = try? await library.assistantLines(of: talk) else { return false }
        let size = lines.reduce(0) { $0 + AssistantScript.size($1) }
        guard size > max(limits.most, unfolded + unfolded / 4) else { return false }
        let did = await fold(talk, asker, keep: limits.keep)
        unfolded = did ? 0 : size
        return did
    }

    /// 模型说太长了：后面正压着就等它压完，不然当场压掉一半。回变短了没有
    private func halve(_ line: AssistantRecords.Line, _ asker: any AIAsker) async -> Bool {
        if let folding, await folding.value { return true }
        guard let past = try? await library.assistantLines(of: line.talk).filter({ $0.id < line.id }), !past.isEmpty else { return false }
        return await fold(line.talk, asker, keep: min(limits.keep, past.reduce(0) { $0 + AssistantScript.size($1) } / 2), before: line.id)
    }

    private func fold(_ talk: Int64, _ asker: any AIAsker, keep: Int, before line: Int64 = .max) async -> Bool {
        do {
            // 平常压的时候最近一句总留着；答到一半嫌长的，正在答的那句本来就在外面
            let lines = try await library.assistantLines(of: talk).filter { $0.id < line && $0.state != .running }
            var rest = lines.prefix(AssistantScript.folding(lines, keep: keep, spare: line == .max ? 1 : 0))
            var gist = try await library.assistantTalk().flatMap { $0.id == talk ? $0.gist : nil }
            guard let last = rest.last?.id else { return false }
            var most = limits.most
            while !rest.isEmpty {
                var size = 0
                let bite = rest.prefix { size += AssistantScript.size($0); return size <= most }, taken = bite.isEmpty ? rest.prefix(1) : bite
                let said = AssistantScript.clipped(AssistantScript.transcript(Array(taken), library.timeZone), to: most + most / 2)
                let messages = AssistantScript.condensing(said, gist: gist), began = ContinuousClock.now
                let result = await asker.askLong(messages)
                await note(talk, nil, asker, messages.reduce(0) { $0 + $1.content.count }, result, began)
                switch result {
                case .success(let reply):
                    let text = reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return false }
                    gist = String(text.prefix(limits.gist))
                    rest = rest.dropFirst(taken.count)
                case .failure(let failure) where failure.reach == .shorter && most > 1000: most /= 2
                case .failure(let failure):
                    AgentLog.write("助手：前面的话没压成要点，下回再压：\(failure.message)")
                    return false
                }
            }
            try await library.setAssistantGist(gist ?? "", through: last, of: talk)
            return true
        } catch {
            AgentLog.write("助手：前面的话没压成要点：\(error)")
            return false
        }
    }
}
