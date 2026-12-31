import Foundation

/// 读一份收藏（知识库第 15 张）：先找库里可能有关的旧页，连全文问一回，核对，不对的退一回；长的分段，一段一问，后一段看得到前一段写了什么。
/// 都读完，拿新写的几条再找一遍旧的，有没给它看过的，再问一回；旧的变了，靠着它的跟着改（Student+Follow）。写进知识树是 KnowledgeStore+Study 的事。
struct Student: Sendable {
    struct Read: Sendable {
        var draft = StudyDraft()
        var model = ""
        /// 没收下的几条，各是为什么
        var dropped: [String] = []
        /// 找旧页时没用上按意思那一路：没开语义搜索、模型没起来
        var wordsOnly = false
    }

    /// 两回都读不成
    struct Failure: Error, CustomStringConvertible {
        var answer: String
        var description: String { "读收藏的回答认不得：\(answer.prefix(200))" }
    }

    let library: Library
    let finder: KnowledgeFinder
    let ask: SettleAsk

    /// 用过的大类最多给几个；再看一眼最多带几页、一页几条、几条旧说法（外文的头一回等于没按字找过，多带些）
    private static let kinds = 80, glancePages = 6, glanceRows = 25, glanceClaims = 20, glanceForeign = 40

    func read(_ source: Library.StudySource) async throws -> Read {
        var read = Read()
        let quotes = QuoteFinder(source.quotable), parts = ExtractPrompt.chunks(head: "", body: source.body)
        for (index, part) in parts.enumerated() {
            let pages = try await old(source, part, alone: parts.count == 1, &read)
            let head = parts.count == 1 ? "" : "（全文分 \(parts.count) 段给，这是第 \(index + 1) 段）\n"
            try await self.read(source, head + part, pages, quotes, &read)
        }
        try await glance(source, quotes, &read)
        try await follow(source, quotes, &read)
        return read
    }

    // MARK: - 头一遍

    /// 这一段可能和哪几页有关：放进草稿，回是第几页。一页装不下的，先留和这一段最像的几条
    private func old(_ source: Library.StudySource, _ part: String, alone: Bool, _ read: inout Read) async throws -> [Int] {
        let found = try await finder.pages(for: source.title, part, item: alone ? source.item : nil)
        read.wordsOnly = found.wordsOnly
        var pages = try await library.knowledgePast(pages: found.ids, best: [])
        if pages.contains(where: { $0.left > 0 }) {
            let near = try await finder.claims(like: KnowledgeFinder.parts(source.title, part), each: 3)
            pages = try await library.knowledgePast(pages: found.ids, best: near.ids)
        }
        // 前几段写过、动过的几页在前
        let mine = read.draft.busy, shown = read.draft.show(pages)
        return mine + shown.filter { !mine.contains($0) }
    }

    private func read(_ source: Library.StudySource, _ part: String, _ pages: [Int], _ quotes: QuoteFinder, _ read: inout Read) async throws {
        let kinds = try await library.studyKinds(most: Self.kinds), names = try await library.studyNames()
        func material(_ pages: [Int]) -> String {
            """
            # 用过的大类
            \(kinds.isEmpty ? "（还没有）" : kinds.map { SettleText.line($0) }.joined(separator: "、"))

            # 库里可能有关的几页
            \(pages.isEmpty ? "（还没有）" : pages.map { read.draft.text(ofPage: $0) }.joined(separator: "\n\n"))

            # 新存的（\(source.saved) 存）
            \(SettleText.sealed(source.head))

            \(SettleText.sealed(part))
            """
        }
        let first = try await ask(SettleText.question(StudyGuide.read, material(pages)), false)
        read.model = first.model
        func checked(_ answer: StudyAnswer) -> StudyCheck {
            StudyCheck(answer, draft: read.draft, finder: quotes, names: names, round: .read, title: source.title)
        }
        guard let answer = StudyAnswer(first.text) else {
            // 一条都读不出来，只能整份重交
            let second = try await ask(SettleText.question(StudyGuide.read, material(pages), again: .wrong(first.text, [Self.unread])), false)
            guard let answer = StudyAnswer(second.text) else { throw Failure(answer: second.text) }
            return take(checked(answer), quotes, source, &read)
        }
        let check = checked(answer)
        // 重名的那一页，没给它看过就拿来看看，再认一回
        var wrong = check.troubles, wider = pages, seen: Set<String> = [], clashes: Set<String> = []
        for clash in check.clashes where seen.insert(clash.name).inserted {
            var at = clash.code.flatMap { read.draft.page($0) }
            if at == nil, let page = clash.page { at = read.draft.show(try await library.knowledgePast(pages: [page], best: [])).first }
            guard let at else { continue }
            wrong.append(Self.same(clash, at, read.draft))
            clashes.insert(clash.thing)
            if !wider.contains(at) { wider.append(at) }
        }
        guard !wrong.isEmpty else { return take(check, quotes, source, &read) }
        let patch = StudyPatch(answer: answer, rows: check.rows.union(clashes.map(StudyAnswer.Row.thing)), clashes: clashes)
        let second = try await ask(SettleText.question(StudyGuide.read, material(wider), again: patch.again(wrong)), false)
        take(StudyAnswer(second.text).map { checked(patch.merged($0)) } ?? check, quotes, source, &read)
    }

    private static let unread = "没有交成上面写的那个 JSON"

    private func take(_ check: StudyCheck, _ quotes: QuoteFinder, _ source: Library.StudySource, _ read: inout Read) {
        read.draft.take(check.kept, quotes, saved: source.saved)
        read.dropped += check.dropped
    }

    private static func same(_ clash: StudyCheck.Clash, _ at: Int, _ draft: StudyDraft) -> String {
        let page = draft.pages[at], code = StudyDraft.pageCode(at), what = page.what.isEmpty ? "" : "（\(SettleText.line(page.what))）"
        return "\(clash.thing) 用的「\(SettleText.line(clash.name))」已经是 \(code)「\(SettleText.line(page.name))」\(what)的名字或者别名：和它是不是同一样？"
    }

    // MARK: - 再看一眼

    /// 新写的几条、新开的几样，各找一遍像的；都给它看过了就不问
    private func glance(_ source: Library.StudySource, _ quotes: QuoteFinder, _ read: inout Read) async throws {
        let mine = read.draft.claims.indices.filter { read.draft.claims[$0].isNew && read.draft.claims[$0].isLive }
        let fresh = read.draft.pages.indices.filter { read.draft.pages[$0].id == nil && read.draft.pages[$0].into == nil }
        guard !mine.isEmpty || !fresh.isEmpty else { return }
        let past = try await finder.claims(like: mine.map { read.draft.claims[$0].said.text }, each: 3, except: read.draft.shown)
        let names = fresh.flatMap { [read.draft.pages[$0].name] + read.draft.pages[$0].aliases }.joined(separator: "\n"), opened = read.draft.opened
        let near = names.isEmpty ? [] : try await library.knowledgeNamed(title: "", names).filter { !opened.contains($0) }
        let found = try await library.studyClaims(Array(past.ids.prefix(source.isForeign ? Self.glanceForeign : Self.glanceClaims)))
        let rows = read.draft.show(found.claims, names: found.pages)
        let pages = read.draft.show(try await library.knowledgePast(pages: Array(near.prefix(Self.glancePages)), best: []))
        guard !rows.isEmpty || !pages.isEmpty else { return }
        let draft = read.draft
        let material = """
            # 这次新开的
            \(Self.lines(fresh.map { "\(StudyDraft.pageCode($0)) " + draft.title(ofPage: $0) }))

            # 这次新写的
            \(Self.lines(mine.map(draft.line)))

            # 库里的几页
            \(pages.isEmpty ? "（没有）" : pages.map { draft.text(ofPage: $0, most: Self.glanceRows) }.joined(separator: "\n\n"))

            # 库里的几条
            \(Self.lines(rows.map(draft.placedLine)))
            """
        if let check = try await look(.glance, material, source, draft, quotes) { take(check, quotes, source, &read) }
    }

    /// 头一遍以后的那几问：核对，不对的退一回。没问成、回答认不得的记一笔，回 nil，照已经读出来的写
    func look(_ round: StudyCheck.Round, _ material: String, _ source: Library.StudySource, _ draft: StudyDraft,
              _ quotes: QuoteFinder) async throws -> StudyCheck? {
        let (guide, what) = round == .glance ? (StudyGuide.glance, "再看一眼") : (StudyGuide.follow, "跟着改")
        func checked(_ answer: StudyAnswer) -> StudyCheck { StudyCheck(answer, draft: draft, finder: quotes, names: [:], round: round) }
        do {
            let first = try await ask(SettleText.question(guide, material), false)
            guard let answer = StudyAnswer(first.text) else {
                let second = try await ask(SettleText.question(guide, material, again: .wrong(first.text, [Self.unread])), false)
                if let answer = StudyAnswer(second.text) { return checked(answer) }
                AgentLog.write("读收藏：「\(source.key)」\(what)的回答认不得，照已经读出来的写")
                return nil
            }
            let check = checked(answer)
            guard !check.troubles.isEmpty else { return check }
            let patch = StudyPatch(answer: answer, rows: check.rows)
            let second = try await ask(SettleText.question(guide, material, again: patch.again(check.troubles)), false)
            return StudyAnswer(second.text).map { checked(patch.merged($0)) } ?? check
        } catch let failure as AIClient.Failure where failure.spares {
            AgentLog.write("读收藏：「\(source.key)」\(what)没问成，照已经读出来的写：\(failure.message)")
        }
        return nil
    }

    static func lines(_ lines: [String]) -> String { lines.isEmpty ? "（没有）" : lines.joined(separator: "\n") }
}

extension AIClient.Failure {
    /// 只是这一问不行，别的照问
    var spares: Bool { temporary == nil && reach != .everything }
}
