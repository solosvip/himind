import Foundation
import Shared

// 归一遍类（助手第 07 张，docs/adr/0028）：一趟二十来条另外问，看完一趟放一趟；中途停下、没问通，已经放好的照样算数，一处处撤得回去。
// 每趟只带分类和这二十来条，不带前面几趟：几百条走下来，一趟和一趟一样快、一样便宜。
extension Assistant {
    enum Sorted {
        /// 聊天里答的那一句
        case said(Result<String, AIClient.Failure>)
        /// 没有要整理的、条件写错了：说哪里不对，让它自己答用户
        case unfit(String)
    }

    /// 放不进现有分类的，照起的新名字攒着
    private typealias Wanted = [String: [(item: SortScript.Item, why: String?)]]

    func sort(_ one: AssistantOrder.Sorting, for line: AssistantRecords.Line, _ asker: any AIAsker, _ draft: Draft) async -> Sorted {
        let work: Library.SortWork, batch: Int64, by = Library.EditBy(line: line.id, model: asker.name)
        do {
            work = try await library.sortWork(one)
            guard work.total > 0 else { return .unfit("照这个条件，没有要整理的收藏") }
            batch = try await library.beginSort(work, one, by: by)
        } catch let rejection as Rejection { return .unfit(rejection.message) } catch {
            AgentLog.write("助手：没能开始归类：\(error)")
            return .said(.failure(.init(message: "无法开始整理，详细信息已记录在后台日志中")))
        }
        await leave()
        var seen = 0, failure: AIClient.Failure?
        do {
            for group in work.groups where failure == nil {
                failure = try await sort(group, one, work, for: line, batch, asker, draft, &seen)
            }
        } catch {
            AgentLog.write("助手：归类归到一半出错：\(error)")
            failure = .init(message: "整理中途出错，详细信息已记录在后台日志中")
        }
        if Task.isCancelled { failure = LocalTalk.cancelled }
        do {
            try await library.endSort(batch, Task.isCancelled ? .stopped : failure == nil ? .done : .failed, problem: Task.isCancelled ? nil : failure?.plain)
            let told = Self.told(try await library.editBatch(batch), work)
            guard let failure else { return .said(.success(told)) }
            draft.begin(.init(kind: .think))
            draft.add(told)
            return .said(.failure(failure))
        } catch {
            AgentLog.write("助手：这一批归类没记上：\(error)")
            return .said(.failure(.init(message: "无法保存整理结果，详细信息已记录在后台日志中")))
        }
    }

    /// 同一套分类的几趟；没问通的回为什么
    private func sort(_ group: Library.SortWork.Group, _ one: AssistantOrder.Sorting, _ work: Library.SortWork, for line: AssistantRecords.Line,
                      _ batch: Int64, _ asker: any AIAsker, _ draft: Draft, _ seen: inout Int) async throws -> AIClient.Failure? {
        var wanted: Wanted = [:], names: [String] = [], left = group.ids[...], missed: [Int64] = [], size = limits.sorting, last = false
        let did = AssistantHands.Did(kind: .sort, what: work.title, seen: [.init(key: "b\(batch)", title: work.title)])
        while true {
            if left.isEmpty {
                // 漏回的、认不出来的再问一回；还不行就算拿不准
                guard !missed.isEmpty, !last else { break }
                (left, missed, last) = (missed[...], [], true)
            }
            if Task.isCancelled { return LocalTalk.cancelled }
            draft.begin(.init(kind: .sort, what: work.title, edit: batch, seen: seen, total: work.total))
            let ids = Array(left.prefix(size)), items = try await library.sortItems(ids)
            let script = try await library.sortScript(group, said: line.said, ask: one.ask)
            let bare = items.filter { $0.text.isEmpty }, shown = items.filter { !$0.text.isEmpty }
            var answers = bare.map { ($0, SortScript.Answer(verdict: .unsure([]), why: "没有文字可以看")) }
            if !shown.isEmpty {
                let asked: [AIClient.Message] = [.init(role: "system", content: script.rules(names)), .init(role: "user", content: script.ask(shown))]
                switch await ask(asked, did, for: line, asker) {
                case .success(let reply):
                    let read = script.read(reply, shown, fresh: names, last: last)
                    for (index, item) in shown.enumerated() {
                        if let answer = read[index] { answers.append((item, answer)) } else if last {
                            answers.append((item, .init(verdict: item.homes.isEmpty ? .unsure([]) : .right)))
                        } else { missed.append(item.id) }
                    }
                case .failure(let failure) where failure.reach == .shorter && size > 1:
                    size = max(size / 2, 1)
                    continue
                case .failure(let failure): return failure
                }
            }
            for (item, answer) in answers {
                guard case .fresh(let name) = answer.verdict else { continue }
                if wanted[name] == nil { names.append(name) }
                wanted[name, default: []].append((item, answer.why))
            }
            left = left.dropFirst(ids.count)
            seen += ids.count - (last ? 0 : shown.count + bare.count - answers.count)
            try await library.sorted(answers, seen: seen, in: batch, by: asker.name)
        }
        guard !wanted.isEmpty else { return nil }
        return try await settle(wanted, names, try await library.sortScript(group, said: line.said, ask: one.ask), did, for: line, batch, asker)
    }

    /// 起的新名字并一并、定下来，建好放进去。凑不够几条的不用问
    private func settle(_ wanted: Wanted, _ names: [String], _ script: SortScript, _ did: AssistantHands.Did, for line: AssistantRecords.Line,
                        _ batch: Int64, _ asker: any AIAsker) async throws -> AIClient.Failure? {
        var fresh: [SortScript.Fresh] = [], failure: AIClient.Failure?
        if wanted.values.reduce(0, { $0 + $1.count }) >= SortScript.fewest {
            let list = names.map { name in (name, (wanted[name] ?? []).map { KnowledgeStore.title($0.item.text) }) }
            switch await ask(script.settling(list), did, for: line, asker) {
            case .success(let reply): fresh = script.settled(reply, names)
            case .failure(let one): failure = one
            }
        }
        try await library.sorted(fresh, wanted, in: script.source, batch, by: asker.name)
        return failure
    }

    /// 问一趟，记一笔。暂时不通的等一会儿再来，最多三回
    private func ask(_ messages: [AIClient.Message], _ did: AssistantHands.Did, for line: AssistantRecords.Line,
                     _ asker: any AIAsker) async -> Result<String, AIClient.Failure> {
        for turn in 1... {
            let began = ContinuousClock.now, result = await asker.askLong(messages)
            var round = AssistantRecords.Round(line: line.id, model: asker.name, sent: messages.reduce(0) { $0 + $1.content.count }, got: 0,
                                               milliseconds: Int((ContinuousClock.now - began) / .milliseconds(1)), did: [did])
            switch result {
            case .success(let reply): (round.got, round.cost) = (reply.text.count, reply.cost)
            case .failure(let failure): round.problem = failure.message
            }
            do { try await library.noteAssistant(round, in: line.talk) } catch { AgentLog.write("助手：归类这一问没记上：\(error)") }
            guard case .failure(let failure) = result, failure.temporary != nil, turn < 3, !Task.isCancelled else { return result.map(\.text) }
            try? await Task.sleep(for: limits.pause * turn)
        }
        return .failure(LocalTalk.cancelled)
    }

    /// 聊天里答的那句：数都是 himind 数的
    static func told(_ batch: EditAPI.Batch, _ work: Library.SortWork) -> String {
        let done = batch.rows.filter { $0.state == .done }, made = done.filter { $0.kind == .made }.compactMap(\.place)
        let filed = done.filter { $0.kind == .filed }, moved = filed.filter { !$0.from.isEmpty }, fresh = Set(made.compactMap(\.id))
        let new = filed.filter { $0.from.isEmpty && $0.to.contains { $0.id.map(fresh.contains) ?? false } }.count, placed = filed.count - moved.count - new
        let unsure = batch.rows.filter { $0.state == .unsure }.count, mine = moved.filter { $0.mine == true }.count
        var said: [String] = []
        if batch.seen < batch.total { said.append("看了 \(batch.seen) 条，还有 \(batch.total - batch.seen) 条没有看。") }
        if work.unsorted > 0 {
            var parts = ["放好了 \(placed) 条"]
            if !made.isEmpty {
                let names = made.prefix(3).map(\.name).joined(separator: "」「")
                parts.append("新建了「\(names)」\(made.count > 3 ? "等 \(made.count) 类" : "")，放了 \(new) 条")
            }
            if unsure > 0 { parts.append("\(unsure) 条拿不准，没有动") }
            said.append("没分类的 \(work.unsorted) 条，" + parts.joined(separator: "；") + "。")
        }
        if work.total > work.unsorted {
            let whose = mine == 0 ? "" : mine == moved.count ? "，原来是你自己放的" : "，其中 \(mine) 条原来是你自己放的"
            said.append(moved.isEmpty ? "分好的 \(work.total - work.unsorted) 条里，没有看到放错的。"
                : "分好的 \(work.total - work.unsorted) 条里，\(moved.count) 条放错了，已经改过来\(whose)。")
        }
        return said.joined(separator: "\n")
    }
}
