import Foundation
import Shared

// 改一份写好的报告里的一段（助手第 06 张）：用户指着一段说「再细一点」「这句不对」，拿写它时的那几条原文只重写那一段，回原文里核对过再换上。
// 改以前的整份留着，撤得回去；没改成、停下了，报告一个字都不动。
extension Assistant {
    struct Revising {
        let report: Int64, part: ReportText.Part
    }

    enum Revised {
        /// 改好了、没改成：聊天里答的那一句
        case said(Result<String, AIClient.Failure>)
        /// 单子上写的对不上：说哪里不对，让它再写一张
        case unfit(String)
    }

    func revise(_ one: AssistantOrder.Revision, for line: AssistantRecords.Line, _ asker: any AIAsker, _ draft: Draft) async -> Revised {
        let key = "r\(one.report)"
        guard let row = try? await library.report(one.report), !row.trashed, !row.body.isEmpty else { return .unfit("没有 \(key) 这份报告") }
        let report = ReportText(row.body), picked = PickedWords.read(in: line.place)
        // 他选中的字照选中的；选中的不在这份报告里、没选的，照它抄的
        let part = picked.flatMap { report.part(saying: $0, within: PickedWords.passage(in: line.place)) } ?? one.part.flatMap { report.part(saying: $0) }
        guard let part else { return .unfit("在 \(key) 里找不到要改的那一段：先 read \(key)，再把那一段开头的十来个字照抄在 part 里") }

        revising = .init(report: row.id, part: part)
        draft.begin(.init(kind: .revise, what: row.title, report: row.id))
        await library.touchedReport()
        let result = await rewrite(row, report, part, one, for: line, asker)
        revising = nil
        await library.touchedReport()
        return .said(result.map { $0 + AssistantCites.Cite(key: key).mark })
    }

    /// 回聊天里答的那一句
    private func rewrite(_ row: ReportRecords.Row, _ report: ReportText, _ part: ReportText.Part, _ one: AssistantOrder.Revision,
                         for line: AssistantRecords.Line, _ asker: any AIAsker) async -> Result<String, AIClient.Failure> {
        var new = report, said = "改好了这一段。", more: [ReportRecords.Source] = []
        switch await one.drop ? .success((.dropped, [])) : asked(row, report, part, one, for: line, asker) {
        case .failure(let failure): return .failure(failure)
        case .success((.kept(let why), _)): return .success(why.isEmpty ? "没有改动：原文里就是这样写的。" : why)
        case .success((.dropped, _)):
            new = report.replacing(part, with: .init(blocks: []))
            said = "已拿掉这一段。"
        case .success((.text(let text), let used)):
            guard !text.blocks.isEmpty else {
                return .failure(.init(message: "改出来的内容对不上原文，或者不是这一段的，没有采用。请把要求说得更具体一些，再试一次"))
            }
            new = report.replacing(part, with: text)
            more = used
        }
        guard !new.blocks.isEmpty else { return .failure(.init(message: "拿掉这一段，报告就没有内容了。不需要这份报告时，可以在「更多」中删除它")) }
        guard new != report else { return .success("没有改动：按原文核对以后，这一段和原来一样。") }
        let used = Set(new.keys), fresh = more.filter { one in used.contains(one.key) && !row.sources.contains { $0.key == one.key } }
        do { try await library.reviseReport(row.id, body: new.markdown, sources: row.sources + fresh, line: line.id) } catch {
            AgentLog.write("助手：第 \(row.id) 份报告改好了没存上：\(error)")
            return .failure(.init(message: "无法保存报告，详细信息已记录在后台日志中"))
        }
        return .success(said)
    }

    private typealias Asked = (ReportScript.Revised, [ReportRecords.Source])
    /// 拿写它时的那几条原文，叫模型只重写这一段；连着回照的是哪几条
    private func asked(_ row: ReportRecords.Row, _ report: ReportText, _ part: ReportText.Part, _ one: AssistantOrder.Revision,
                       for line: AssistantRecords.Line, _ asker: any AIAsker) async -> Result<Asked, AIClient.Failure> {
        var materials: [ReportMaterial] = [], had: Set<String> = []
        for key in one.use + row.sources.map(\.key) where had.insert(key).inserted {
            if Task.isCancelled { return .failure(LocalTalk.cancelled) }
            if let material = await hands.material(key) { materials.append(material) }
        }
        guard !materials.isEmpty else { return .failure(.init(message: "写这份报告用过的内容都已删除或不可读取，无法修改")) }
        // 和写报告一样另开一段：聊天那段先关掉
        await leave()
        var pen = ReportPen(library: library, line: line, asker: asker, room: limits.material)
        let result = await pen.revise(row, report, part, how: one.ask, materials) { [hands] in await hands.tools.search.closest(in: $0, to: $1) }
        await pen.close()
        if Task.isCancelled { return .failure(LocalTalk.cancelled) }
        return result.map { ($0, materials.map(\.source)) }
    }

    /// 撤掉这一句改的。撤过了的照样回，不当出错
    func undo(_ line: Int64) async throws -> AssistantAPI.Talk {
        if try await library.undoKeep(by: line) { return try await talk() }
        if try await library.undoEdits(by: line) { return try await talk() }
        switch try await library.reportEdit(by: line) {
        case nil: throw Rejection(status: 409, message: "这一处后来又改过，或者报告已被删除，无法撤销")
        case (let report, .can)?: try await undoReport(report)
        case (_, .done)?: break
        }
        return try await talk()
    }

    /// 撤掉最近改的一处
    func undoReport(_ id: Int64) async throws {
        guard revising?.report != id else { throw Rejection(status: 409, message: "这份报告正在修改，请先停止") }
        guard try await library.undoReport(id) else { throw Rejection(status: 404, message: "没有可以撤销的修改") }
    }
}
