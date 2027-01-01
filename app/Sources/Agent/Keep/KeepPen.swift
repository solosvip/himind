import Foundation

/// 写一页：问一回、逐行核对、没对上的退回去重写一回。一页一段会话，几页各写各的
struct KeepPen: Sendable {
    /// 写好的一页，和核对下来没写进去的几行
    struct Written: Sendable {
        var draft: KeepDraft
        var dropped: Int
    }

    let library: Library
    let line: AssistantRecords.Line
    let asker: any AIAsker
    /// 材料一共带多少字
    let room: Int
    let near: ReportPen.Near

    /// checking：开始核对了，说一声
    func write(_ writing: KeepWriting, checking: @Sendable () -> Void) async -> Result<Written, AIClient.Failure> {
        var talk = KeepTalk(library: library, line: line, asker: asker, room: room)
        let result = await write(writing, &talk, checking)
        await talk.close()
        return Task.isCancelled ? .failure(LocalTalk.cancelled) : result
    }

    private func write(_ writing: KeepWriting, _ talk: inout KeepTalk, _ checking: @Sendable () -> Void) async -> Result<Written, AIClient.Failure> {
        let seen = writing.materials.map { AssistantHands.Seen(key: $0.source.key, title: $0.source.title) }
        let asking: @Sendable (Int) async -> String = { [near] room in
            writing.ask(await ReportPen.fitted(writing.materials, in: room, writing.topic, near))
        }
        let first = await talk.want(.init(kind: .page, what: writing.use.page, seen: seen), { room, _ in await asking(room) }, read: writing.read)
        guard case .success(let whole) = first else { return first.map { .init(draft: $0, dropped: 0) } }
        checking()
        let check = KeepCheck(writing)
        var (draft, faults) = check.run(whole), numbers = draft.handy.map(check.unknown) ?? []
        let there = writing.old?.clashes ?? []
        guard !faults.isEmpty || !numbers.isEmpty else { return .success(.init(draft: draft.merged(into: there), dropped: 0)) }
        let (sent, wrong, words) = (draft, faults, numbers)
        let second = await talk.want(.init(kind: .proof, what: writing.use.page), { room, fresh in
            let redo = KeepCheck.redo(sent, wrong, words)
            return fresh ? await asking(room) + "\n\n你已经写过一遍，不用再写整页。\n\n" + redo : redo
        }, read: { KeepCheck.redone(sent, wrong, $0) })
        // 重写没成的，没对上的几行就不要了，别的照用
        if case .success(let again) = second { draft = again } else { draft = draft.without(Set(faults.map(\.spot))) }
        let before = whole.spots.count
        (draft, faults) = check.run(draft)
        draft = draft.without(Set(faults.map(\.spot)))
        numbers = draft.handy.map(check.unknown) ?? []
        if !numbers.isEmpty { draft.handy = nil }
        return .success(.init(draft: draft.merged(into: there), dropped: before - draft.spots.count))
    }
}
