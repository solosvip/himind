import Foundation
import Shared
import Synchronization

// 点「存到知识库」（知识库第 42 张、docs/adr/0033）：读开头那条，替他想是什么、为什么收、以后做什么事用得上；照想到的几件事在全部收藏里找，
// 摆出一屏给他点。点好了交出来，一件事写一页，逐行回原文里核对，连同改的收藏原因、分类一起存盘。没写成的，那一屏摆回来。
// 和 AI 说的这几句另开一段（KeepTalk），聊天里只记他点的、说的和最后一句答话。
extension Assistant {
    func keep(_ asked: AssistantFormAPI.Keep) async throws -> AssistantAPI.Line {
        try await take { [library] in
            try await library.keepable(asked.items)
            return try await library.hearKeep(asked.items, topic: asked.topic)
        } work: { [self] line, asker, _, draft in
            await consider(asked.items, topic: asked.topic, for: line, asker, draft)
        }
    }

    func fill(_ filled: AssistantFormAPI.Fill) async throws -> AssistantAPI.Line {
        let sheet = try await library.keepSheet(filled.id)
        var picks = KeepPicks(picks: filled.picks, touched: filled.touched ?? [], text: filled.text ?? "")
        picks.chosen = KeepForm.chosen(sheet.form.blocks, picks)
        return try await take { [library, picks] in try await library.hearFill(sheet, picks) } work: { [self, picks] line, asker, _, draft in
            let result = await write(sheet, picks, for: line, asker, draft)
            if case .failure = result {
                do { try await library.reopenKeep(sheet, on: line.id) } catch { AgentLog.write("整理收藏：那一屏没摆回来：\(error)") }
            }
            return result
        }
    }

    /// 他叫助手存的：和点「存到知识库」一样，就在这一句里想、摆一屏
    func keep(_ one: AssistantOrder.Keeping, for line: AssistantRecords.Line, _ asker: any AIAsker, _ draft: Draft) async -> Revised {
        do {
            let items = try await library.keepItems(one.keys)
            try await library.keepable(items)
            return .said(await consider(items, topic: try await library.keepTopic(one.into), for: line, asker, draft))
        } catch let why as Rejection {
            return .unfit(why.message)
        } catch { return .said(.failure(Self.failure(error))) }
    }

    // MARK: - 想

    /// 想好了摆出一屏，回聊天里答的那一句
    func consider(_ items: [Int64], topic: String?, for line: AssistantRecords.Line, _ asker: any AIAsker,
                  _ draft: Draft) async -> Result<String, AIClient.Failure> {
        await leave()
        do {
            let desk = try await library.keepDesk(items, labels: topic == nil && items.count == 1)
            guard let first = desk.heads.first else { throw KeepWords.gone }
            draft.begin(.init(kind: .read, what: KeepWords.brief(first.source.title)))
            var talk = KeepTalk(library: library, line: line, asker: asker, room: limits.material)
            let plan: Result<KeepPlan, AIClient.Failure>
            do { plan = try await topic == nil ? thought(items, desk, &talk, draft) : added(to: topic ?? "", desk, &talk, draft) } catch {
                await talk.close()
                throw error
            }
            await talk.close()
            if Task.isCancelled { return .failure(LocalTalk.cancelled) }
            guard case .success(let made) = plan else { return plan.map(\.told) }
            try await library.openKeep(line.id, made)
            return .success(made.told)
        } catch { return .failure(Self.failure(error)) }
    }

    private func thought(_ items: [Int64], _ desk: KeepDesk, _ talk: inout KeepTalk, _ draft: Draft) async throws -> Result<KeepPlan, AIClient.Failure> {
        let thinking = KeepThinking(desk: desk), read = AssistantHands.Did(kind: .read, what: desk.heads.first?.source.title, seen: Self.seen(desk.heads))
        let first = await talk.want(read, { room, _ in thinking.ask(room) }, read: thinking.read)
        guard case .success(var plan) = first, !plan.uses.isEmpty else { return first }
        switch try await related(plan, plan.uses, items, desk, &talk, draft) {
        case .failure(let failure): return .failure(failure)
        case .success(let (uses, seen)): (plan.uses, plan.seen) = (uses, seen)
        }
        return .success(plan)
    }

    /// 照这几件事在全部收藏里找，再问它哪几条用得上、写成哪一页。isNew：前面没和它说过开头那条
    private func related(_ plan: KeepPlan, _ uses: [KeepPlan.Use], _ items: [Int64], _ desk: KeepDesk, _ talk: inout KeepTalk, _ draft: Draft,
                         isNew: Bool = false) async throws -> Result<(uses: [KeepPlan.Use], seen: [String]), AIClient.Failure> {
        draft.begin(.init(kind: .alike))
        let found = await hands.alike(uses.flatMap(\.asks), besides: items), pages = await hands.pages(near: uses.map(\.text))
        if Task.isCancelled { return .failure(LocalTalk.cancelled) }
        let (trunks, home) = try await library.keepTrunks(for: items[0]), count = "\(found.count) 条"
        let relating = KeepRelating(desk: desk, found: found, pages: pages, trunks: trunks, home: home)
        draft.begin(found.isEmpty ? .init(kind: .think) : .init(kind: .weigh, what: count))
        let did = AssistantHands.Did(kind: .weigh, what: count, seen: found.map { .init(key: $0.key, title: $0.title) })
        return await talk.want(did, { room, fresh in relating.ask(plan, uses, room, fresh: fresh || isNew) }, read: { try relating.read($0, uses) })
            .map { ($0, found.map(\.key)) }
    }

    /// 补进已经有的一页：不搜，只看新来的几条各带来什么
    private func added(to topic: String, _ desk: KeepDesk, _ talk: inout KeepTalk, _ draft: Draft) async throws -> Result<KeepPlan, AIClient.Failure> {
        guard let old = try await library.keepOld(topic) else { throw KeepWords.noPage }
        let relating = KeepRelating(desk: desk, found: [], pages: [], trunks: [], home: ""), page = KeepRelating.Page(id: old.id, name: old.name, line: "")
        let count = "\(desk.heads.count) 条"
        draft.begin(.init(kind: .weigh, what: count))
        return await talk.want(.init(kind: .weigh, what: count, seen: Self.seen(desk.heads)), { room, _ in relating.ask(adding: page, old.body, room) },
                               read: { try relating.read($0, adding: page) })
    }

    // MARK: - 写

    private func write(_ sheet: KeepSheet, _ picks: KeepPicks, for line: AssistantRecords.Line, _ asker: any AIAsker,
                       _ draft: Draft) async -> Result<String, AIClient.Failure> {
        await leave()
        do {
            let plan = sheet.plan, items = try await library.keepItems(plan.heads)
            try await library.keepable(items)
            let desk = try await library.keepDesk(items, labels: plan.topic == nil && items.count == 1)
            var job = KeepJob(plan: plan, picks: picks)
            if !picks.text.isEmpty {
                let note = KeepNote(desk: desk, plan: plan, picked: picks.picks[KeepForm.use] ?? [], text: picks.text)
                var talk = KeepTalk(library: library, line: line, asker: asker, room: limits.material)
                let read = await talk.want(.init(kind: .think), { _, _ in note.ask() }, read: note.read)
                guard case .success(var told) = read else {
                    await talk.close()
                    return read.map { _ in "" }
                }
                if let other = told.other {
                    let more = try await related(plan, [other], items, desk, &talk, draft, isNew: true)
                    guard case .success(let (uses, seen)) = more else {
                        await talk.close()
                        return more.map { _ in "" }
                    }
                    (told.other, job.seen) = (uses.first, seen)
                }
                await talk.close()
                job.hear(told, sheet.form.blocks)
                try await library.settleKeep(line.id, job.picks)
            }
            return try await write(job, sheet, desk, for: line, asker, draft)
        } catch { return .failure(Self.failure(error)) }
    }

    private func write(_ job: KeepJob, _ sheet: KeepSheet, _ desk: KeepDesk, for line: AssistantRecords.Line, _ asker: any AIAsker,
                       _ draft: Draft) async throws -> Result<String, AIClient.Failure> {
        var writings: [KeepWriting] = []
        for (index, use) in job.uses.enumerated() {
            var materials: [ReportMaterial] = []
            for key in job.keys(of: use) { if let one = await hands.material(key) { materials.append(one) } }
            guard !materials.isEmpty else { throw KeepWords.gone }
            writings.append(.init(use: use, told: job.plan.told, order: job.order, idea: index == 0 ? job.idea : "",
                                  guide: desk.guides.first { $0.id == use.guide }, materials: materials, old: try await library.keepOld(use)))
        }
        let written = await write(writings, for: line, asker, draft)
        if Task.isCancelled { return .failure(LocalTalk.cancelled) }
        var made: [Library.KeepMade] = [], old: [Bool] = [], said = KeepSaid(), failure: AIClient.Failure?
        for (writing, result) in zip(writings, written) {
            switch result {
            case .success(let page):
                said.dropped += page.dropped
                old.append(writing.old != nil)
                made.append(.init(use: writing.use, draft: page.draft, keys: writing.materials.map(\.source.key), left: try await left(writing, page.draft)))
            case .failure(let why):
                failure = failure ?? why
                said.failed.append((writing.use.page, why.plain))
            }
        }
        // 一页都没写成：什么都不改，那一屏摆回来
        if made.isEmpty, let failure { return .failure(failure) }
        let turn = KeepTurn(form: sheet.id, line: line.id, told: job.plan.told, offered: job.plan.uses.map(\.text), passed: job.passed, picks: job.picks,
                            guides: writings.compactMap(\.guide?.name), model: asker.name, seen: job.plan.seen + job.seen)
        let done = try await library.finishKeep(sheet, made, idea: job.idea, turn)
        said.relabeled = done.relabeled
        said.pages = zip(made, old).enumerated().map { at, one in
            .init(name: one.0.use.page, draft: one.0.draft, isOld: one.1, topic: done.pages.indices.contains(at) ? done.pages[at] : nil)
        }
        return .success(said.text)
    }

    /// 几页各写各的，同时最多写两页
    private func write(_ writings: [KeepWriting], for line: AssistantRecords.Line, _ asker: any AIAsker,
                       _ draft: Draft) async -> [Result<KeepPen.Written, AIClient.Failure>] {
        guard !writings.isEmpty else { return [] }
        let pen = KeepPen(library: library, line: line, asker: asker, room: limits.material) { [hands] in await hands.tools.search.closest(in: $0, to: $1) }
        let left = Countdown(writings.count)
        draft.begin(.init(kind: .page, what: writings.map(\.use.page).joined(separator: "、")))
        return await withTaskGroup(of: (Int, Result<KeepPen.Written, AIClient.Failure>).self) { group in
            var written: [Int: Result<KeepPen.Written, AIClient.Failure>] = [:]
            for (at, writing) in writings.enumerated() {
                if at >= 2, let (done, result) = await group.next() { written[done] = result }
                group.addTask {
                    // 都写到核对这一步了才说在核对
                    (at, await pen.write(writing) { if left.isLast() { draft.begin(.init(kind: .proof)) } })
                }
            }
            for await (done, result) in group { written[done] = result }
            return writings.indices.map { written[$0] ?? .failure(LocalTalk.cancelled) }
        }
    }

    /// 几件同时做的事，做到最后一件时知道
    private final class Countdown: Sendable {
        private let left: Mutex<Int>

        init(_ count: Int) { left = Mutex(count) }

        func isLast() -> Bool { left.withLock { $0 -= 1; return $0 == 0 } }
    }

    /// 没写进这一页的：它说没收的几样，和他没勾的几条
    private func left(_ writing: KeepWriting, _ draft: KeepDraft) async throws -> [KeepTurn.Page.Left] {
        let used = Set(writing.materials.map(\.source.key)), ties = writing.use.ties.filter { !used.contains($0.key) }
        let titles = Dictionary(uniqueKeysWithValues: try await library.assistantRefs(ties.map(\.key)).map { ($0.key, $0.title) })
        return draft.left.map { .init(title: $0.title, why: $0.why) } + ties.compactMap { tie in titles[tie.key]
            .map { .init(title: KeepWords.brief($0), why: tie.note) } }
    }

    private static func seen(_ materials: [ReportMaterial]) -> [AssistantHands.Seen] { materials.map { .init(key: $0.source.key, title: $0.source.title) } }

    private static func failure(_ error: any Error) -> AIClient.Failure {
        if let why = error as? Rejection { return .init(message: why.message) }
        AgentLog.write("整理收藏：出错：\(error)")
        return .init(message: "himind 出错了，没有写成。详细信息已记录在后台日志中")
    }
}
