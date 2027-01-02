import Foundation
import Shared
import Synchronization

/// 助手（docs/adr/0028、0029）：用户说一句，接着前面的问他给「助手」选的模型。它要找、要读的由 himind 替它做（AssistantHands），做完再问，直到它答话。
/// - 说的、答的先记进资料库再交出去；AI 那边的会话（AITalk）只为快，最多开一段（Assistant+Talk）。
/// - 原话攒多了，答完以后把更早的压成要点，不挡着下一句（Assistant+Fold）。
/// - 要分几段才答得清的，写成一份报告（Assistant+Report）；写好的能只改一段（Assistant+Revise）。
/// - 叫它改收藏、改分类的，照单子改（Library+EditOrders）；一大片的归一遍类（Assistant+Sort）。改过的每一处都撤得回去。
actor Assistant {
    /// 除了 first、rounds、sorting 和两样时间，都是多少个字。各家一次能收多长不知道，定一个都收得下的
    struct Limits: Sendable {
        /// 要点以后的原话攒到 most 就压，最近的留 keep
        var most = 30_000, keep = 8_000
        /// 一段会话里来回加起来到了就照记着的另开一段
        var session = 120_000
        /// 同一句里前几回找到、读到的，另开或没有会话时最多再带多少；再早的只留编号和标题
        var material = 60_000
        /// 要点最长留多少
        var gist = 3_000
        /// 先拿用户的话找一遍，收藏最多列几条
        var first = 6
        /// 写报告以前再找一遍，最多列几条
        var wide = 20
        /// 答一句最多问几回
        var rounds = 12
        /// 归一遍类时一趟看几条
        var sorting = 24
        /// 接着说的那一问多快就断了，算会话早就没了（不是这一句的事），另开一段再问一回
        var quick: Duration = .seconds(30)
        /// 每日检查一回看多少
        var daily = DailyCheck.Limits()
        /// 存到知识库以前等图里的字、等视频转成文字，最多各等多久；隔多久看一眼
        var pictures: Duration = .seconds(300), speech: Duration = .seconds(1_200), look: Duration = .seconds(1)
    }

    /// 正在答的那一句：写到哪了、在做哪一步。模型写一截加一截，窗口随时来看
    final class Draft: Sendable {
        private let state = Mutex<(text: String, doing: AssistantAPI.Doing?)>(("", .init(kind: .think)))
        /// 给用户看的：单子、没写完的记号不算
        var shown: String { AssistantCites.whole(AssistantOrder.shown(state.withLock(\.text))) }
        var isEmpty: Bool { state.withLock { $0.text.isEmpty } }
        /// 已经写出给用户看的字了就不说在做哪一步
        var doing: AssistantAPI.Doing? { shown.isEmpty ? state.withLock(\.doing) : nil }
        func add(_ piece: String) { state.withLock { $0.text += piece } }
        /// 到现在为止写成这样：整段换掉
        func write(_ text: String) { state.withLock { $0.text = text } }
        func begin(_ doing: AssistantAPI.Doing) { state.withLock { $0 = ("", doing) } }
    }

    private struct Answering {
        let line: Int64
        let draft: Draft
        let task: Task<Void, Never>
    }

    let library: Library
    let limits: Limits
    private let models: AIModelBook
    nonisolated let hands: AssistantHands
    /// 叫转文字那件活把这几条里还没转的视频排上
    let transcribe: @Sendable ([Int64]) async throws -> Void
    /// 每天把新存的看一遍，和说话各干各的
    let daily: DailyCheck
    /// 有一句正要记、正在答：这时候再说一句回 409
    private var taken = false
    private var answering: Answering?
    var session: Session?
    var folding: Task<Bool, Never>?
    /// 正在写的报告；摆进报告里的图各多大（Assistant+Report）
    var writing: Sheet?
    var sizes: [String: [Int]] = [:]
    /// 正在改写好的哪一份、哪几块（Assistant+Revise）
    var revising: Revising?
    /// 他点了「执行」正在做的（Assistant+Deeds）
    var acting: [Int64: Task<Void, Never>] = [:]
    var isSettled = false
    /// 没压成的那回原话有多长：再攒四分之一才又试，不每句都白问一回
    var unfolded = 0

    init(library: Library, models: AIModelBook, tools: ReaderTools, door: DeedDoor = DeedDoor(), web: AssistantWeb, limits: Limits = Limits(),
         transcribe: @escaping @Sendable ([Int64]) async throws -> Void = { _ in }) {
        (self.library, self.models, self.limits, self.transcribe) = (library, models, limits, transcribe)
        hands = AssistantHands(library: library, tools: tools, door: door, web: web)
        daily = DailyCheck(library: library, models: models, limits: limits.daily)
    }

    // MARK: - 给窗口的

    func talk() async throws -> AssistantAPI.Talk {
        try await settleDeeds()
        guard let talk = try await library.assistantTalk() else { return .init(lines: []) }
        var lines: [AssistantAPI.Line] = []
        for line in try await library.assistantLines(of: talk.id, all: true) { lines.append(try await shown(line)) }
        return .init(lines: lines)
    }

    func line(_ id: Int64) async throws -> AssistantAPI.Line? {
        try await settleDeeds()
        guard let line = try await library.assistantLine(id) else { return nil }
        return try await shown(line)
    }

    func say(_ saying: AssistantAPI.Saying) async throws -> AssistantAPI.Line {
        try await take { [library] in
            try await library.hearAssistant(saying.text, saying.place, notes: saying.notes ?? [])
        } work: { [self] line, asker, chosen, draft in await hear(line, asker, chosen, draft) }
    }

    typealias Work = @Sendable (AssistantRecords.Line, any AIAsker, [String?], Draft) async -> Result<String, AIClient.Failure>

    /// 记一句就回，答它的那一段在后台做（work 回答的话）。一回只答一句
    func take(_ hear: @Sendable () async throws -> AssistantRecords.Line, work: @escaping Work) async throws -> AssistantAPI.Line {
        guard !taken else { throw Rejection(status: 409, message: "上一句还没有答完") }
        taken = true
        do {
            try await settleDeeds()
            guard let asker = try await models.asker(for: .assistant) else {
                throw Rejection(status: AssistantAPI.noModelStatus, message: AssistantAPI.noModel)
            }
            let chosen = try await library.chosenModel(for: .assistant), draft = Draft(), line = try await hear()
            answering = Answering(line: line.id, draft: draft, task: Task { await self.answer(line, asker, draft) { await work(line, asker, chosen, draft) } })
            return try await shown(line)
        } catch {
            if answering == nil { taken = false }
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
        unfolded = 0
        return try await talk()
    }

    func past() async throws -> AssistantAPI.Past { .init(talks: try await library.closedAssistantTalks()) }

    func reopen(_ id: Int64) async throws -> AssistantAPI.Talk {
        await quiet()
        guard try await library.reopenAssistantTalk(id) else { throw Rejection(status: 404, message: "没有这一段聊天") }
        await leave()
        unfolded = 0
        return try await talk()
    }

    /// 后台要停了：答到一半的留着已经写出来的
    func stop() async {
        await daily.stop()
        await quiet()
        await stopActing()
        folding?.cancel()
        _ = await folding?.value
        await leave()
    }

    /// 答完了、压完了（检查用）
    func idle() async {
        while let answering { await answering.task.value }
        while let work = acting.values.first { await work.value }
        _ = await folding?.value
    }

    private func quiet() async {
        answering?.task.cancel()
        await answering?.task.value
    }

    /// 正在答的带上写到哪了；记着「正在答」、其实没人在答的，是上回答到一半关了
    func shown(_ line: AssistantRecords.Line) async throws -> AssistantAPI.Line {
        var shown = AssistantAPI.Line(id: line.id, said: line.said.orNil ?? KeepWords.chosen(in: line.place) ?? "", askedAt: line.askedAt, state: line.state,
                                      answer: line.answer, problem: line.problem,
                                      quote: PickedWords.read(in: line.place) ?? KeepWords.title(in: line.place),
                                      notes: line.notes.isEmpty ? nil : line.notes.map { .init(row: $0.row, title: $0.title, text: $0.text) })
        if line.state == .running {
            if let answering, answering.line == line.id {
                (shown.answer, shown.doing) = (answering.draft.shown, answering.draft.doing)
            } else if let ended = try await library.assistantLine(line.id), ended.state != .running {
                return try await self.shown(ended)  // 读出来以后刚好答完
            } else {
                shown.state = .stopped
            }
        }
        if line.state == .done, let edit = try await library.reportEdit(by: line.id), edit.undo == .done || revising?.report != edit.report {
            shown.undo = edit.undo
        }
        if let edit = try await library.edits(by: line.id, open: KnownSpot(line.place)?.topic) {
            shown.edit = edit
            // 答到一半停下、没答成的，改了的照样撤得回去
            if edit.state != .running, line.state != .running { shown.undo = edit.done > 0 ? .can : .done }
        }
        shown.deeds = try await deeds(of: line.id)
        let kept = try await library.keepShown(line)
        (shown.replies, shown.keep) = (kept.replies.isEmpty ? nil : kept.replies, kept.again)
        if line.state != .running, let undo = kept.undo { shown.undo = undo }
        let cited = AssistantCites.all(in: shown.answer).map(\.key)
        if !cited.isEmpty { shown.refs = try await library.assistantRefs(cited) }
        return shown
    }

    // MARK: - 答一句

    private func answer(_ line: AssistantRecords.Line, _ asker: any AIAsker, _ draft: Draft,
                        _ work: @Sendable () async -> Result<String, AIClient.Failure>) async {
        let result = await work()
        do {
            switch result {
            case .success(let text):
                let seen = try await library.assistantSeen(for: [line.id])[line.id] ?? []
                let web = await hands.web.words(of: AssistantCites.all(in: text).map(\.key) + AssistantCites.pages(in: text))
                try await library.endAssistantLine(line.id, .done, answer: try await library.checkedCites(in: text, seen: seen, web: web))
            case .failure where Task.isCancelled: try await library.endAssistantLine(line.id, .stopped, answer: draft.shown)
            case .failure(let failure): try await library.endAssistantLine(line.id, .failed, answer: draft.shown, problem: failure.plain)
            }
        } catch {
            AgentLog.write("助手：答完了没记上：\(error)")
        }
        (answering, taken) = (nil, false)
        if case .success = result { foldLater(line.talk, asker) }
    }

    /// 问一回；它回的是单子就照着做，把结果交回去再问，直到它答话
    func reply(to line: AssistantRecords.Line, _ asker: any AIAsker, _ chosen: [String?], _ draft: Draft) async -> Result<String, AIClient.Failure> {
        draft.begin(line.notes.isEmpty ? .init(kind: .search, what: String(line.said.prefix(80))) : .init(kind: .change))
        // 网址要在这段聊天里出现过才打得开
        await hands.web.begin(line.talk, ((try? await library.assistantLines(of: line.talk, all: true)) ?? []).flatMap { [$0.said, $0.answer] })
        let by = Library.EditBy(line, asker.name), found = await looked(for: line, by, draft)
        var turn = Turn(line: line, chosen: chosen, said: AssistantScript.said(line, library.timeZone), found), broken = 0, isMade = false
        // left：这一回以后还能再问几回
        for left in (0..<limits.rounds).reversed() {
            if Task.isCancelled { return .failure(LocalTalk.cancelled) }
            draft.begin(.init(kind: .think))
            await hands.web.hear(turn.now)
            let said: String
            switch await ask(turn, asker, draft) {
            case .success(let text): said = text
            case .failure(let failure): return .failure(failure)
            }
            switch AssistantOrder(said) {
            case .answer(let text) where !isMade && left > 0 && AssistantOrder.soundsMade(text):
                isMade = true  // 只提一回
                turn.next(said, AssistantOrder.unmadeTold)
            case .answer(let text):
                if left > 0, !isMade, let told = turn.unsaved(await hands.web.knowsAny) {
                    turn.remind(said, told)
                    continue
                }
                answered(line.id)
                return .success(text)
            case .report(let title, var use):
                // 只看了头一遍的几条就要写：多半不全，说法相反的那条常常漏在外面
                draft.begin(.init(kind: .search, what: title))
                if !turn.hasSearched, let more = await hands.missed(title, use, most: limits.wide) {
                    turn.next(said, more.text, did: more.did)
                    if case .success(let named) = await ask(turn, asker, Draft()) { use += AssistantHands.named(more.left, in: named) }
                }
                if let written = await write(title, Array(use.prefix(AssistantOrder.mostUsed)), for: line, asker, draft) { return written }
                turn.next(said, "这几条都读不到了：\(use.joined(separator: "、"))。再找一遍，或者直接答用户。" + Self.left(left))
            case .revise(let one):
                switch await revise(one, for: line, asker, draft) {
                case .said(let result): return result
                case .unfit(let why): turn.next(said, why + "。" + Self.left(left))
                }
            case .keep(let one):
                switch await keep(one, for: line, asker, draft) {
                case .said(let result): return result
                case .unfit(let why): turn.next(said, why + "。" + Self.left(left))
                }
            case .sort where by.only: turn.next(said, "他标注了几处，只改那几处，别整理一遍。" + Self.left(left))
            case .sort(let one):
                switch await sort(one, for: line, asker, draft) {
                case .said(let result): return result
                case .unfit(let why): turn.next(said, why + "。" + Self.left(left))
                }
            case .order where left == 0: break
            case .order(let steps):
                isMade = isMade || steps.contains(where: \.isEdit)
                let done = await hands.run(steps, by: by) { draft.begin($0) }, noted = await noted(line)
                if by.only, let told = noted.done {
                    await leave()  // 这一句是 himind 说的，会话里没有
                    return .success(told)
                }
                turn.next(said, [done.text, noted.left, Self.left(left)].compactMap(\.self).joined(separator: "\n\n"), did: done.did)
            case .broken(let why):
                broken += 1
                guard broken < 2 else { return .failure(.init(message: "模型的回复格式有误，已停止。请换一种说法，或换一个模型再试")) }
                turn.next(said, "这个 JSON 读不出来：\(why)。重新写一个，前后不写别的；不用再找了，就直接答用户。")
            }
        }
        return .failure(.init(message: "连续查找 \(limits.rounds) 次仍没有得出答案，已停止。请把问题说得更具体一些，再试一次"))
    }

    /// 头一遍先找好的。他写了网址的，那一页也先打开：弱的模型常常不去开，转去搜别的
    private func looked(for line: AssistantRecords.Line, _ by: Library.EditBy, _ draft: Draft) async -> (text: String, did: [AssistantHands.Did]) {
        let found = await hands.look(for: line, most: limits.first), pages = AssistantWeb.addresses(in: line.said)
        let keeping = AssistantOrder.asksKeeping(line.said) ? #"他叫你存到知识库的，写 {"do":[{"keep":["收藏的编号"]}]}，不用先读。"# : nil
        let near = by.only ? nil : keeping ?? Deeds.hint(line.said)
        guard !pages.isEmpty, !Task.isCancelled else { return ([found.text, near].compactMap(\.self).joined(separator: "\n\n"), found.did) }
        await hands.web.hear(line.said)
        let opened = await hands.run(pages.map { .read($0, from: 0) }, by: by) { draft.begin($0) }
        // 只在规矩里写了怎么存，弱的模型想不起来，读完就去总结
        let saving = AssistantOrder.asksSaving(line.said) ? #"他叫你把网址存下来的，写 {"do":[{"act":"\#(Deeds.saveLink)","url":"\#(pages[0])"}]}。"# : nil
        return ([found.text, opened.text, near, saving].compactMap(\.self).joined(separator: "\n\n"), found.did + opened.did)
    }

    /// 照标注改到哪了：都改好了的回聊天里答的那句，还有没改的说是哪几处
    private func noted(_ line: AssistantRecords.Line) async -> (done: String?, left: String?) {
        guard !line.notes.isEmpty, let unmet = try? await library.unmet(line.notes, by: line.id) else { return (nil, nil) }
        guard unmet.isEmpty else { return (nil, "他标注的还有 \(unmet.count) 处没有改：\n" + unmet.map { "- \($0.spot)。他写：「\($0.text)」" }.joined(separator: "\n")) }
        return (try? await library.redone(line.notes, by: line.id), nil)
    }

    private static func left(_ count: Int) -> String {
        count > 1 ? "够答就直接答用户；还差什么，最多还能要 \(count - 1) 回。" : "不能再要了，就照已经看到的直接答用户；没找到的直说没找到。"
    }
}
