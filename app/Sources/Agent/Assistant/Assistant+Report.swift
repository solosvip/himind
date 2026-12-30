import Foundation
import Shared
import Synchronization

// 写一份报告（助手第 06 张）：挑出来的几条读全，另开一段让它写，写完拿每句回原文里核对，对不上的重写一回，还对不上的去掉。
// 聊天里只记一句「写好了」、开头那段答和报告的编号：原文和整份报告不留在聊天里，以后说到它，照编号再读。
extension Assistant {
    /// 正在写的那一份：写到哪了、是不是在核对
    final class Sheet: Sendable {
        let id: Int64
        private let state = Mutex<(text: String, checking: Bool)>(("", false))

        init(_ id: Int64) { self.id = id }

        var text: String { state.withLock(\.text) }
        var checking: Bool { state.withLock(\.checking) }
        func add(_ piece: String) { state.withLock { $0.text += piece } }
        /// 写完了，开始核对：整篇照它最后回的
        func check(_ whole: String) { state.withLock { $0 = (whole, true) } }

        /// 现在给用户看的；正写着的那一块还不算
        var shown: ReportText { state.withLock { ReportText.drafted($0.text, whole: $0.checking) } }
    }

    /// 写一份：回聊天里答的那一句。那几条一条都读不到回 nil；没写成的，聊天里先写一句再回原因
    func write(_ title: String, _ use: [String], for line: AssistantRecords.Line, _ asker: any AIAsker,
               _ draft: Draft) async -> Result<String, AIClient.Failure>? {
        var materials: [ReportMaterial] = []
        for key in use {
            if Task.isCancelled { return .failure(LocalTalk.cancelled) }
            draft.begin(.init(kind: .read, what: title))
            if let one = await hands.material(key) { materials.append(one) }
        }
        guard !materials.isEmpty else { return nil }
        // 写报告的另开一段：聊天那段先关掉，不同时开着两个程序
        await leave()
        let sheet: Sheet
        do { sheet = Sheet(try await library.beginReport(title, for: line, model: asker.name, materials.map(\.source))) } catch {
            AgentLog.write("助手：报告没记上：\(error)")
            return .failure(.init(message: "无法保存报告，详细信息已记录在后台日志中"))
        }
        writing = sheet
        defer { writing = nil }
        draft.begin(.init(kind: .write, what: title, report: sheet.id))
        var pen = ReportPen(library: library, line: line, asker: asker, room: limits.material)
        let written = await pen.write(title, materials, near: { [hands] in await hands.tools.search.closest(in: $0, to: $1) }, on: sheet)
        if case .success(let whole) = written {
            sheet.check(whole)
            draft.begin(.init(kind: .check, what: title, report: sheet.id))
        }
        let report = await pen.checked(sheet.shown, materials, again: sheet.checking)
        await pen.close()
        return await finish(sheet, report, written.map { _ in () }, draft)
    }

    /// 记下来，回聊天里答的那一句。一句对得上原文的都没有，不算写成
    private func finish(_ sheet: Sheet, _ report: ReportText, _ written: Result<Void, AIClient.Failure>,
                        _ draft: Draft) async -> Result<String, AIClient.Failure> {
        let mark = AssistantCites.Cite(key: "r\(sheet.id)").mark, count = report.keys.count
        let state: ReportAPI.State, problem: AIClient.Failure?
        switch written {
        case .failure where Task.isCancelled: (state, problem) = (.stopped, LocalTalk.cancelled)
        case .failure(let failure): (state, problem) = (.failed, failure)
        case .success where count == 0:
            (state, problem) = (.failed, .init(message: "模型写的内容都对不上原文，没有留下来。请换一个模型再试"))
        case .success: (state, problem) = (.done, nil)
        }
        let body = count == 0 ? "" : report.markdown
        do { try await library.endReport(sheet.id, state, body: body, problem: state == .stopped ? nil : problem?.plain) } catch {
            AgentLog.write("助手：第 \(sheet.id) 份报告没存上：\(error)")
            return .failure(.init(message: "无法保存报告，详细信息已记录在后台日志中"))
        }
        if let problem {
            draft.begin(.init(kind: .think))
            if !body.isEmpty { draft.add("报告没有写完，写好的部分已保存。\(mark)") }
            return .failure(problem)
        }
        return .success(["写好了，用了 \(count) 条。\(mark)", report.lead].compactMap(\.self).joined(separator: "\n\n"))
    }

    // MARK: - 给窗口的

    func reports() async throws -> ReportAPI.List { .init(reports: try await library.reports()) }

    func report(_ id: Int64) async throws -> ReportAPI.Report? {
        guard var row = try await library.report(id), !row.trashed else { return nil }
        var text = ReportText(row.body), checking = false
        if row.state == .writing {
            if let writing, writing.id == id { (text, checking) = (writing.shown, writing.checking) } else if
                let ended = try await library.report(id), ended.state != .writing { return try await report(id) } else { row.state = .stopped }
        }
        let used = Set(text.keys), listed = row.state == .writing ? row.sources : row.sources.filter { used.contains($0.key) }
        let sources = try await library.reportSources(listed), pictures = try await measured(try await library.reportPictures(text.figures, row.sources))
        return .init(id: row.id, title: row.title, asked: row.asked, state: row.state, checking: checking ? true : nil, problem: row.problem,
                     beganAt: row.beganAt, edits: try await library.reportEdits(id),
                     blocks: text.shown(pictures, changing: revising.flatMap { $0.report == id ? $0.part : nil }), sources: sources)
    }

    func removeReport(_ id: Int64) async throws {
        guard writing?.id != id else { throw Rejection(status: 409, message: "这份报告正在写，请先停止") }
        guard revising?.report != id else { throw Rejection(status: 409, message: "这份报告正在修改，请先停止") }
        guard try await library.removeReport(id) else { throw Rejection(status: 404, message: "找不到这份报告，可能已被删除") }
    }

    func restoreReport(_ id: Int64) async throws {
        guard try await library.restoreReport(id) else { throw Rejection(status: 404, message: "找不到这份报告，可能已超过 \(ReportAPI.keptDays) 天") }
    }

    /// 量过多大的记着：正在写的时候，窗口隔一会儿就来看一回
    private func measured(_ pictures: [String: Library.ReportPicture]) async throws -> [String: Library.ReportPicture] {
        var pictures = pictures
        for (spot, one) in pictures {
            guard one.width == nil, let file = one.file else { continue }
            let key = file.path + (one.poster ?? one.src ?? "")
            if sizes[key] == nil { sizes[key] = await Self.size(of: file) }
            pictures[spot]?.width = sizes[key]?.first
            pictures[spot]?.height = sizes[key]?.last
        }
        return pictures
    }

    /// 量不出来的是空的
    private static func size(of file: URL) async -> [Int] {
        guard let size = try? ImageCoder.uprightSize(ImageCoder.source(file)) else { return [] }
        return [size.width, size.height]
    }
}

extension ReportText {
    /// 给窗口的一块块。读不出来的图不给：字里说的还在。changing 是正在改的那一段
    func shown(_ pictures: [String: Library.ReportPicture], changing: Part? = nil) -> [ReportAPI.Block] {
        func shown(_ figures: [Figure]) -> [ReportAPI.Figure]? {
            let some = figures.compactMap { one in
                pictures[one.spot].map { picture in
                    ReportAPI.Figure(key: one.key, n: one.kind == .made ? nil : one.n, text: one.text, film: picture.poster != nil || one.kind == .video,
                                     src: picture.src, poster: picture.poster, width: picture.width, height: picture.height)
                }
            }
            return some.isEmpty ? nil : some
        }
        func shown(_ block: Block) -> ReportAPI.Block? {
            switch block {
            case .heading(let text): .init(kind: .heading, text: text)
            case .text(let text): .init(kind: .text, text: text)
            case .list(let items, let ordered): .init(kind: .list, ordered: ordered, items: items.map { .init(text: $0.text, figures: shown($0.figures)) })
            case .table(let head, let rows): .init(kind: .table, head: head, rows: rows)
            case .figures(let figures): shown(figures).map { .init(kind: .figures, figures: $0) }
            }
        }
        return blocks.enumerated().compactMap { index, block in
            var one = shown(block)
            guard let changing, changing.blocks.contains(index) else { return one }
            if let items = changing.items { items.forEach { one?.items?[$0].changing = true } } else { one?.changing = true }
            return one
        }
    }
}
