import Foundation

// 交一回、听一回。开得了会话的接着说：会话和记着的对得上才算数——同一段聊天、模型没换、要点没重压过、上一回就是它答的；对不上照记着的另开。
extension Assistant {
    struct Session {
        /// 说到哪了：答完了哪一句，或者哪一句的第几回
        enum Spot: Equatable { case after(Int64), within(Int64, Int) }

        let talk: any AITalk
        /// 哪一段聊天、选的哪个模型、开的时候要点管到哪一句
        let id: Int64, chosen: [String?], gist: Int64
        var spot: Spot
        var used = 0
    }

    /// 答一句的来回：这一回要交的，和前几回
    struct Turn {
        let line: AssistantRecords.Line, chosen: [String?]
        var rounds: [AssistantScript.Round] = []
        /// 这一回的材料怎么来的
        private(set) var did: [AssistantHands.Did]
        /// 除了头一遍，还找过没有
        private(set) var hasSearched = false
        /// 打开过的网页，存过链接没有，提醒过没有
        private var pages: [String] = [], hasSaved = false, isReminded = false
        /// 用户说的那一句（只有头一回有）、材料、最后交代的一句
        private var said: String?, given: String

        /// 头一回：用户说的，加上先找的那一遍
        init(line: AssistantRecords.Line, chosen: [String?], said: String, _ first: (text: String, did: [AssistantHands.Did])) {
            (self.line, self.chosen, self.said, given, did) = (line, chosen, said, first.text, first.did)
            note(first.did)
        }

        private mutating func note(_ did: [AssistantHands.Did]) {
            pages += did.filter { $0.kind == .read }.flatMap(\.seen).map(\.key).filter { WebPageRecords.number($0) != nil }
            hasSaved = hasSaved || did.contains { $0.kind == .act && $0.what == Deeds.saveLink }
        }

        /// 他叫它把网页存下来、它没存的，说哪一句；只提一回。knows 是这段聊天里有没有网址、网页可存
        func unsaved(_ knows: Bool) -> String? {
            guard knows || !pages.isEmpty, !hasSaved, !isReminded, AssistantOrder.asksSaving(line.said) else { return nil }
            return AssistantOrder.unsavedTold(pages.last)
        }

        mutating func remind(_ reply: String, _ told: String) {
            isReminded = true
            next(reply, told)
        }

        var now: String { [said, given].compactMap(\.self).joined(separator: "\n\n") }

        mutating func next(_ reply: String, _ given: String, did: [AssistantHands.Did] = []) {
            let seen = self.did.flatMap(\.seen)
            let left = "〔这一回交过的材料太长，不再带" + (seen.isEmpty ? "" : "。列出来的有：\(AssistantHands.Seen.listed(seen))") + "。要看就再要一遍〕"
            rounds.append(.init(given: now, brief: [said, left].compactMap(\.self).joined(separator: "\n\n"), reply: reply))
            (said, self.given, self.did) = (nil, given, did)
            hasSearched = hasSearched || did.contains { $0.kind == .search }
            note(did)
        }
    }

    /// 问一回。模型说太长，当场压掉前面的一半再问；接着说的马上断了，多半是会话早没了，另开一段再问
    func ask(_ turn: Turn, _ asker: any AIAsker, _ draft: Draft) async -> Result<String, AIClient.Failure> {
        var again = (fresh: false, shorter: false), room = limits.material
        while true {
            let began = ContinuousClock.now, resumed: Bool, result: Result<String, AIClient.Failure>
            do { (result, resumed) = try await put(turn, room, asker, draft) } catch {
                AgentLog.write("助手：读不出前面说过的：\(error)")
                return .failure(.init(message: "无法读取之前的聊天，详细信息已记录在后台日志中"))
            }
            guard case .failure(let failure) = result, draft.isEmpty, !Task.isCancelled else { return result }
            if failure.reach == .shorter, !again.shorter {
                again.shorter = true
                room /= 4
                let cut = turn.rounds.reduce(0) { $0 + $1.given.count } > room
                guard await halve(turn.line, asker) || cut else { return result }
            } else if resumed, !again.fresh, failure.reach == .unsure, failure.temporary == nil, .now - began < limits.quick {
                again.fresh = true
            } else {
                return result
            }
        }
    }

    /// 这一句答完了：会话停在它后面，下一句接着说
    func answered(_ line: Int64) { session?.spot = .after(line) }

    /// 会话关掉；没开着的什么也不做
    func leave() async {
        let left = session
        session = nil
        await left?.talk.close()
    }

    /// 接得上就接着说，接不上另开；没有会话这回事的，把要带的一起发
    private func put(_ turn: Turn, _ room: Int, _ asker: any AIAsker, _ draft: Draft) async throws -> (Result<String, AIClient.Failure>, resumed: Bool) {
        let line = turn.line, now = turn.now
        guard let talk = try await library.assistantTalk() else { throw Rejection(status: 404, message: "这段聊天已经收起") }
        let past = try await library.assistantLines(of: talk.id).filter { $0.id < line.id }
        let spot = turn.rounds.isEmpty ? Session.Spot.after(past.last?.id ?? talk.through) : .within(line.id, turn.rounds.count)
        if let session, session.talk.isOpen, session.id == talk.id, session.chosen == turn.chosen, session.gist == talk.through, session.spot == spot,
           session.used + now.count < limits.session {
            return (await say(now, on: session, turn, asker, draft), true)
        }
        await leave()
        let script = AssistantScript(gist: talk.gist, past: past, seen: try await library.assistantSeen(for: past.map(\.id)),
                                     deeds: try await library.deeds(of: past.map(\.id)), forms: try await library.keepTold(past.map(\.id)),
                                     rounds: AssistantScript.Round.fitting(turn.rounds, in: room), now: now, timeZone: library.timeZone)
        switch await asker.talk(AssistantScript.rules) {
        case .success(let opened):
            let session = Session(talk: opened, id: talk.id, chosen: turn.chosen, gist: talk.through, spot: spot)
            return (await say(script.opening, on: session, turn, asker, draft), false)
        case .failure(let failure): return (.failure(failure), false)
        case nil:
            let messages = script.messages, began = ContinuousClock.now
            let result = await asker.ask(messages) { draft.add($0) }
            await note(line.talk, turn, asker, messages.reduce(0) { $0 + $1.content.count }, result.map { .init(text: $0) }, began)
            return (result, false)
        }
    }

    private func say(_ text: String, on opened: Session, _ turn: Turn, _ asker: any AIAsker, _ draft: Draft) async -> Result<String, AIClient.Failure> {
        session = opened
        let began = ContinuousClock.now, result = await opened.talk.say(text) { draft.add($0) }
        await note(turn.line.talk, turn, asker, text.count, result.map { .init(text: $0) }, began)
        guard case .success(let answer) = result else {
            await leave()
            return result
        }
        session?.spot = .within(turn.line.id, turn.rounds.count + 1)
        session?.used += text.count + answer.count
        return result
    }

    /// turn 是 nil：把更早的话压成要点的那一问
    func note(_ talk: Int64, _ turn: Turn?, _ asker: any AIAsker, _ sent: Int, _ result: Result<AIClient.Reply, AIClient.Failure>,
              _ began: ContinuousClock.Instant) async {
        let took = Int((ContinuousClock.now - began) / .milliseconds(1)), problem: String?, reply: AIClient.Reply?
        switch result {
        case .success(let got): (reply, problem) = (got, nil)
        case .failure(let failure): (reply, problem) = (nil, failure.message)
        }
        var round = AssistantRecords.Round(line: turn?.line.id, model: asker.name, sent: sent, got: reply?.text.count ?? 0, milliseconds: took,
                                           cost: reply?.cost, problem: problem, did: turn?.did ?? [])
        if turn != nil, let text = reply?.text, AssistantOrder(text) != .answer(text.trimmingCharacters(in: .whitespacesAndNewlines)) { round.said = text }
        do { try await library.noteAssistant(round, in: talk) } catch { AgentLog.write("助手：这一问没记上：\(error)") }
    }
}
