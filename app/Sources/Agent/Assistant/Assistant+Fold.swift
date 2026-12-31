import Foundation

// 把更早的话压成要点（docs/adr/0029）：答完以后在后面压，不挡着下一句；模型说太长了就当场压。
extension Assistant {
    /// 答完了看一眼：原话攒够了就在后面压
    func foldLater(_ talk: Int64, _ asker: any AIAsker) {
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
    func halve(_ line: AssistantRecords.Line, _ asker: any AIAsker) async -> Bool {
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
            let script = AssistantScript(past: [], seen: try await library.assistantSeen(for: rest.map(\.id)),
                                         deeds: try await library.deeds(of: rest.map(\.id)), now: "", timeZone: library.timeZone)
            var most = limits.most
            while !rest.isEmpty {
                var size = 0
                let bite = rest.prefix { size += AssistantScript.size($0); return size <= most }, taken = bite.isEmpty ? rest.prefix(1) : bite
                let said = AssistantScript.clipped(script.transcript(Array(taken)), to: most + most / 2)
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
