import Foundation
import Shared

// 照助手的单子改知识库（助手第 08 张，docs/adr/0028）：只经知识库自己那一个口（KnowledgeStore.change），一处一回，算用户改的，所以一处处退得掉。
// 改字的先核对：写了凭哪句的，回那条收藏的原文里找，找不到不改；多出来的数要有来处。标了「不给其他 AI 看」的挡法和读的时候一样（ReaderGate）。
extension Library {
    /// 要改的一处
    struct SpotAsk {
        /// 说的是不是同一样东西：他指着的那一处是它，就接着那一处改
        let isAbout: (Edit) -> Bool
        /// 在知识库的哪一页
        var page: String?
        let ask: EditAsk
    }

    // MARK: - 一句句

    func edit(_ one: AssistantOrder.Claims, by: EditBy) throws -> String {
        let gate = try knowledge.readerGate(), backing = try one.quote.map(backed)
        let into = try one.to.map { try spot(named: $0, [.topic], gate) }
        let mark = try one.mark.map { name in
            guard let mark = KnowledgeEditing.marks.first(where: { $0.value == name })?.key else {
                throw Rejection.badRequest("没有「\(name)」这个标记，只能写：\(Self.markNames)")
            }
            return mark
        }
        let on = try one.on.map { try spot(named: $0, [.topic], gate).id }
        var asks: [SpotAsk] = [], pages: [String] = []
        for id in one.ids {
            let (topic, claim) = try claim(id, on: on, or: by.topic, gate)
            if !pages.contains(topic.name) { pages.append(topic.name) }
            func add(_ did: KnownEdit.Did, already: Bool, _ apply: @escaping (Knowledge.Topic, Knowledge.Claim) throws -> Edit?) {
                asks.append(claimAsk(id, did, on: topic.id, gate, already: already, apply))
            }
            if let text = one.text {
                try checkNumbers(in: text, was: claim.short ?? claim.text, backing?.full, by: by)
                add(.worded, already: (claim.short ?? claim.text) == text) { [self] topic, claim in
                    // 页上写的是短句的，照那个改，整句由知识库那边跟着改成一样的意思
                    let was = claim.short ?? claim.text
                    guard was != text else { return nil }
                    return try known(claim.worded(text, on: topic.id), .init(did: .worded, topic: topic.id, name: topic.name, spot: id, from: was, to: text,
                                                   quote: proof(backing, of: text, was),
                                                   mine: claim.editedFields.contains("text") && !database.edits.hasWritten(id, was)))
                }
            }
            if let mark {
                add(.marked, already: claim.mark == mark) { [self] topic, claim in
                    guard claim.mark != mark else { return nil }
                    let raw = claim.mark.rawValue
                    return try known(.init(op: .edit, id: id, field: "mark", text: mark.rawValue),
                                     .init(did: .marked, topic: topic.id, name: topic.name, spot: id, said: claim.short ?? claim.text,
                                           from: raw, to: mark.rawValue,
                                           mine: claim.editedFields.contains("mark") && !database.edits.hasWritten(id, raw)))
                }
            }
            if let into {
                add(.shifted, already: topic.id == into.id) { [self] topic, claim in
                    guard topic.id != into.id else { return nil }
                    return try known(.init(op: .move, ids: [id], to: into.id, page: topic.id),
                                     .init(did: .shifted, topic: topic.id, name: topic.name, spot: id, said: claim.short ?? claim.text,
                                           from: topic.name, to: into.name,
                                           into: into.id))
                }
            }
            if one.remove {
                add(.dropped, already: false) { [self] topic, claim in
                    try known(.init(op: .remove, id: id, page: topic.id),
                              .init(did: .dropped, topic: topic.id, name: topic.name, spot: id, said: claim.short ?? claim.text))
                }
            }
        }
        return try carry(asks, "修改「\(pages.first ?? "")」\(pages.count > 1 ? "等 \(pages.count) 页" : "")", why: one.why, by: by)
    }

    static var markNames: String { Knowledge.Mark.allCases.compactMap { KnowledgeEditing.marks[$0] }.joined(separator: "、") }

    private func claimAsk(_ id: String, _ did: KnownEdit.Did, on page: String, _ gate: ReaderGate, already: Bool,
                          _ apply: @escaping (Knowledge.Topic, Knowledge.Claim) throws -> Edit?) -> SpotAsk {
        .init(isAbout: { if case .known(let known) = $0 { known.spot == id } else { false } }, page: page,
              ask: .init(same: { if case .known(let known)? = $0 { known.spot == id && known.did == did } else { false } }, already: already) { [self] _ in
            // 前面一样可能刚把它挪走、拿掉：照现在的样子再认一遍
            let (topic, claim) = try claim(id, on: nil, or: page, gate)
            return try apply(topic, claim)
        })
    }

    /// 一句说法，和它在的那一页。on 是点名在哪一页上改的，or 是先看哪一页
    func claim(_ id: String, on: String?, or page: String?, _ gate: ReaderGate) throws -> (topic: Knowledge.Topic, claim: Knowledge.Claim) {
        let pages = try knowledge.pages(of: id).filter { !gate.hidden.contains($0) }, hidden = gate.claims.contains(id)
        guard !pages.isEmpty, !hidden || gate.open.contains(id) else {
            throw Rejection.badRequest("知识库里没有 \(id) 这一句。先 read 它在的那一页，照每句前面写着的编号写")
        }
        guard !hidden else { throw Rejection.badRequest("\(id) 这一句的来源里有设为不给其他 AI 看的收藏，你改不了，请用户自己改") }
        if let on, !pages.contains(on) { throw Rejection.badRequest("on 写的那一页上没有 \(id) 这一句") }
        let topic = try knowledge.topic(on ?? pages.first { $0 == page } ?? pages[0])
        guard let claim = topic.claims.first(where: { $0.id == id }) else { throw Rejection.badRequest("「\(topic.name)」这一页上没有 \(id) 这一句") }
        return (topic, claim)
    }

    // MARK: - 一页

    func edit(_ one: AssistantOrder.Page, by: EditBy) throws -> String {
        let gate = try knowledge.readerGate(), backing = try one.quote.map(backed)
        if case .make(let under)? = one.work.first { return try make(one.name, under: under, why: one.why, gate, by: by) }
        let page = try spot(named: one.name, [.topic], gate)
        let asks = try one.work.map { whole in
            let (work, isNoted) = try reworded(whole, on: page.id, by)
            let (did, already) = try isNoted ? ([.passage], false) : state(work, of: page, backing?.full, gate, by: by)
            func isHere(_ edit: Edit?) -> KnownEdit? { if case .known(let known)? = edit, known.topic == page.id { known } else { nil } }
            return SpotAsk(isAbout: { isHere($0).map { $0.spot == nil || $0.did == .passage } ?? false }, page: page.id,
                           ask: .init(same: { isHere($0).map { did.contains($0.did) } ?? false }, already: already) { [self] _ in
                try edit(page.id, work, backing, gate)
            })
        }
        return try carry(asks, title(of: one.work[0], page.name, gate), why: one.why, by: by)
    }

    /// 他指着换过几个字的那一处说不对：那一处要先退回原来的字再换，照现在的字写的「要换掉哪几个」换算成原来的那几个
    private func reworded(_ work: AssistantOrder.Page.Work, on page: String, _ by: EditBy) throws -> (AssistantOrder.Page.Work, isNoted: Bool) {
        guard case .word(let section, let was, let text) = work else { return (work, false) }
        for note in by.notes {
            guard case .known(let known)? = try database.edits.row(note.row)?.edit, known.did == .passage, known.topic == page,
                  let from = known.from, let to = known.to else { continue }
            if let new = PassageEdit.replacing(was, with: text, in: to) { return (.word(section: known.said ?? section, was: from, text: new), true) }
        }
        return (work, false)
    }

    /// 改的是哪一样；现在是不是本来就这样
    private func state(_ work: AssistantOrder.Page.Work, of page: KnowledgeShape.Spot, _ full: String?, _ gate: ReaderGate,
                       by: EditBy) throws -> (did: Set<KnownEdit.Did>, already: Bool) {
        switch work {
        case .make: return ([.made], false)
        case .rename(let new): return ([.renamed], page.name == new)
        case .line(let new):
            let was = try knowledge.topic(page.id).line ?? ""
            try checkNumbers(in: new, was: was, full, by: by)
            return ([.lined], was == new)
        case .move(let under): return ([.moved], try spot(named: under, Self.shelves, gate).id == page.parent)
        case .merge(let other):
            guard try spot(named: other, [.topic], gate).id != page.id else { throw Rejection.badRequest("不能并进它自己") }
            return ([.merged], false)
        case .star(let on): return ([.starred, .unstarred], try knowledge.topic(page.id).starred == on)
        case .remove: return ([.removed], false)
        case .word(let section, let was, let text):
            _ = try passage(was, text, in: section, of: page.id, gate)
            try checkNumbers(in: text, was: was, full, by: by)
            return ([.passage], was == text)
        }
    }

    private static let shelves: Set<Knowledge.Level> = [.trunk, .branch, .twig, .topic]

    private func edit(_ id: String, _ work: AssistantOrder.Page.Work, _ backing: Backing?, _ gate: ReaderGate) throws -> Edit? {
        guard let page = try knowledge.shape[id] else { throw Rejection.badRequest("这一页已经没有了") }
        func edit(_ did: KnownEdit.Did, from: String? = nil, to: String? = nil, into: String? = nil, mine: Bool = false) -> KnownEdit {
            .init(did: did, topic: id, name: page.name, from: from, to: to, into: into, mine: mine)
        }
        switch work {
        case .make: return nil
        case .rename(let new):
            guard page.name != new else { return nil }
            let isHis = try knowledge.topic(id).editedFields.contains("name") && !database.edits.hasWritten(id, page.name)
            return try known(.init(op: .edit, id: id, field: "name", text: new), edit(.renamed, from: page.name, to: new, mine: isHis))
        case .line(let new):
            let topic = try knowledge.topic(id), was = topic.line ?? ""
            guard was != new else { return nil }
            let isHis = try topic.editedFields.contains("line") && !database.edits.hasWritten(id, was)
            return try known(.init(op: .edit, id: id, field: "line", text: new), edit(.lined, from: was, to: new, mine: isHis))
        case .move(let under):
            let above = try spot(named: under, Self.shelves, gate)
            guard above.id != page.parent else { return nil }
            return try known(.init(op: .move, ids: [id], to: above.id), edit(.moved, from: try path(id), to: try path(above.id, itself: true), into: above.id))
        case .merge(let other):
            let into = try spot(named: other, [.topic], gate)
            return try known(.init(op: .merge, ids: [id], into: into.id), edit(.merged, to: into.name, into: into.id))
        case .star(let on):
            guard try knowledge.topic(id).starred != on else { return nil }
            return try known(.init(op: .star, id: id, on: on), edit(on ? .starred : .unstarred))
        case .remove: return try known(.init(op: .remove, id: id), edit(.removed))
        case .word(let section, let was, let text):
            guard was != text else { return nil }
            let (paragraph, name, new) = try passage(was, text, in: section, of: id, gate)
            var one = edit(.passage, from: was, to: text, mine: paragraph.by == .user || paragraph.ai != nil)
            if try database.edits.hasWritten(paragraph.id, nil) { one.mine = false }
            (one.spot, one.said, one.quote) = (paragraph.id, name, proof(backing, of: text, was))
            return try known(.init(op: .edit, id: paragraph.id, field: "text", text: new), one)
        }
    }

    private func make(_ name: String, under: String, why: String?, _ gate: ReaderGate, by: EditBy) throws -> String {
        let above = try spot(named: under, Self.shelves, gate)
        let ask = SpotAsk(isAbout: { _ in false }, ask: .init(same: { _ in false }) { [self] _ in
            let path = try path(above.id, itself: true), at = now()
            let done = try knowledge.change(.init(op: .create, to: above.id, kind: .topic, name: name), at: at).reply
            guard let id = done.id else { return nil }
            return .known(.init(did: .made, topic: id, name: name, to: path, into: above.id, turn: done.turn))
        })
        return try carry([ask], "新建「\(name)」", why: why, by: by)
    }

    private func title(of work: AssistantOrder.Page.Work, _ name: String, _ gate: ReaderGate) throws -> String {
        switch work {
        case .make: "新建「\(name)」"
        case .rename(let new): "「\(name)」改名为「\(new)」"
        case .line: "「\(name)」的简介"
        case .move: "移动「\(name)」"
        case .merge(let other): "「\(name)」并入「\(try spot(named: other, [.topic], gate).name)」"
        case .star(let on): on ? "标星「\(name)」" : "取消标星「\(name)」"
        case .remove: "删除「\(name)」"
        case .word: "修改「\(name)」"
        }
    }

    /// 要换几个字的那一段：哪一段、在哪一节、换好以后的整段。没写哪一节的，每一段里找
    private func passage(_ was: String, _ text: String, in section: String?, of page: String,
                         _ gate: ReaderGate) throws -> (paragraph: Knowledge.Paragraph, section: String, text: String) {
        let topic = try knowledge.topic(page), shown = Set(try gate.topic(topic).paragraphs.map(\.id))
        let names = Dictionary(topic.facets.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        for one in topic.paragraphs where shown.contains(one.id) {
            let name = one.facet.flatMap { names[$0] } ?? "正文"
            guard section == nil || section == name || one.facet == nil, let new = PassageEdit.replacing(was, with: text, in: one.text) else { continue }
            return (one, name, new)
        }
        throw Rejection.badRequest("「\(topic.name)」\(section.map { "的「\($0)」" } ?? "")里找不到「\(KnownEdit.clip(was, 40))」这几个字，没有改。"
                                   + "一字不差地照抄要换掉的那一截再写一遍；是一行一句的，写那一句的编号，用 claim 改")
    }

    // MARK: - 是哪一处

    /// 编号、名字、「做饭 › 煮面」这样写的都认；几处同名的让它写全
    private func spot(named name: String, _ kinds: Set<Knowledge.Level>, _ gate: ReaderGate) throws -> KnowledgeShape.Spot {
        let shape = knowledge.shape
        if KnowledgeID.isValid(name, .node), let id = try knowledge.home(name), let spot = try shape[id], kinds.contains(spot.kind), !gate.hidden.contains(id) {
            return spot
        }
        let parts = name.split(separator: /\s*[›>]\s*/).map { PageNames.key(String($0)) }, last = parts.last ?? ""
        var found = try kinds.flatMap(shape.all).filter { spot in
            guard PageNames.key(spot.name) == last, !gate.hidden.contains(spot.id) else { return false }
            let above = try shape.path(to: spot.id).map { PageNames.key($0.name) }
            return above.suffix(parts.count - 1).elementsEqual(parts.dropLast())
        }
        if found.isEmpty, kinds.contains(.topic) { found = try readerPages(named: name).compactMap { try shape[$0.id] } }
        guard let only = found.first else {
            throw Rejection.badRequest("知识库里没有叫「\(name)」的\(kinds == [.topic] ? "一页" : "地方")。先 {\"tree\":true} 看有哪些，照上面的编号写")
        }
        guard found.count == 1 else {
            let lines = try found.sorted { $0.id < $1.id }.map { "- \(try path($0.id, itself: true))　编号 \($0.id)" }
            throw Rejection.badRequest("叫「\(name)」的有 \(found.count) 处，写编号：\n" + lines.joined(separator: "\n"))
        }
        return only
    }

    /// 在树上的哪儿：「做饭 › 煮面」；没上树的是空的
    private func path(_ id: String, itself: Bool = false) throws -> String {
        (try knowledge.shape.path(to: id).map(\.name) + (itself ? [try knowledge.shape[id]?.name ?? ""] : [])).joined(separator: " › ")
    }

    // MARK: - 核对

    /// 凭的那句原话，和那条收藏的全文：多出来的数也在里面找
    typealias Backing = (quote: KnownEdit.Quote, full: String)

    /// 凭的那句原话回原文里找
    func backed(_ quoted: AssistantOrder.Quoted) throws -> Backing {
        guard quoted.from.contains("/") else { throw Rejection.badRequest("quote 的 from 要写收藏的编号，像 x/123") }
        try checkReadable(quoted.from)
        let full = try knowledgeText(of: quoted.from).text
        guard quoted.said.count >= 4 else { throw Rejection.badRequest("quote 里抄的原话太短，抄一整句") }
        guard let kept = QuoteFinder(full).kept(quoted.said) else {
            throw Rejection.badRequest("「\(KnownEdit.clip(quoted.said, 60))」在 \(quoted.from) 的原文里找不到，没有改。先 read 它，一字不差地照抄一句再写一遍")
        }
        return (.init(from: quoted.from, text: kept.text), full)
    }

    /// 多写出来的数，在凭的那条收藏、原来那句、他说过的话里都没有的不改：编的数写进知识库，以后谁都信它
    func checkNumbers(in text: String, was: String, _ full: String?, by: EditBy?) throws {
        let said = try by.flatMap { try database.assistant.line($0.line) }.map { line in
            try database.assistant.lines(of: line.talk).flatMap { [$0.said] + $0.notes.map(\.text) }
        } ?? []
        let unknown = ReportCheck.Source(full: nil, given: ([was, full ?? ""] + said).joined(separator: "\n"), asked: "").unknown(in: text)
        guard unknown.isEmpty else {
            throw Rejection.badRequest("「\(unknown.joined(separator: "」「"))」\(full == nil ? "" : "在凭的那条收藏里没有，")原来那句、用户的话里也没有，没有改。"
                                       + "凭哪条收藏写的，quote 就写哪一条；哪儿都没有的别写")
        }
    }

    /// 记哪句原话当依据。改成的数原文里没有、是他自己说的（「改成十天，我试过」），原文就不是依据：写上反而说反了
    func proof(_ backing: Backing?, of text: String, _ was: String) -> KnownEdit.Quote? {
        backing.flatMap { ReportCheck.Source(full: nil, given: was + "\n" + $0.full, asked: "").unknown(in: text).isEmpty ? $0.quote : nil }
    }

    // MARK: - 改、记

    func known(_ change: Knowledge.Change, _ edit: KnownEdit) throws -> Edit {
        var edit = edit
        edit.turn = try knowledge.change(change, at: now()).reply.turn
        return .known(edit)
    }

    /// 知识库、提示词的几处照着改：他指着的说的就是它，接着那一处改；别的记进这一句的那一批。只写了标注的，别的页、别的提示词不动
    func carry(_ asks: [SpotAsk], _ title: String, why: String?, by: EditBy) throws -> String {
        var touched = Touched(), done: [EditRow] = [], redone: [EditRow] = [], left = 0
        let noted = try by.notes.compactMap { note in try database.edits.row(note.row)?.edit.map { (note: note, edit: $0) } }
        let batch: Int64
        do {
            batch = try database.together {
                var batch: Int64?
                for one in asks {
                    let note = noted.first { one.isAbout($0.edit) } ?? (by.only ? noted.first { $0.edit.page != nil && $0.edit.page == one.page } : nil)
                    if let note = note?.note {
                        if case .done(let row) = try rework(note, one.ask, nil, why: why, by: by, &touched) { redone.append(row) }
                    } else if by.only { left += 1 } else if !one.ask.already {
                        let open = try batch ?? editing(by, title)
                        batch = open
                        if let edit = try one.ask.apply(&touched) { done.append(try self.noted(edit, nil, why, open)) }
                    }
                }
                if let batch { try database.edits.clear(batch) }
                return batch ?? 0
            }
        } catch {
            // 前面几处改好了、后面一处没成的，一起退回去：记在内存里的树照库里的重数
            knowledge.shape.reset()
            throw error
        }
        tell(touched)
        var said: [String] = []
        if let note = by.notes.first, !redone.isEmpty { said.append(try told(redone, note.batch)) }
        if !done.isEmpty { said.append(try told(done, batch)) }
        if left > 0 { said.append("有 \(left) 处他没有标注，没有动。") }
        return said.isEmpty ? "一处都没改：本来就是这样的" : said.joined(separator: "\n")
    }

    // MARK: - 退、再改一次

    /// 退回知识库的那一回；back 是假的，把退回的那一回再退掉。后来又动过这一处的回 nil，什么都不动
    func turning(_ known: KnownEdit, back: Bool) throws -> Bool {
        guard let turn = back ? known.turn : try knowledge.undoer(of: known.turn) else { return false }
        do {
            try database.together {
                let done = try knowledge.change(.init(op: .undo, turn: turn), at: now()).reply
                if done.kept?.contains(known.subject) == true { throw Unmoved() }
            }
            return true
        } catch is Unmoved {
            knowledge.shape.reset()
            return false
        } catch let rejection as Rejection where [404, 409].contains(rejection.status) { return false }
    }
}

extension Edit {
    /// 在知识库的哪一页
    var page: String? { if case .known(let known) = self { known.topic } else { nil } }
}

extension Knowledge.Claim {
    /// 改这一句的字
    func worded(_ text: String, on topic: String) -> Knowledge.Change {
        short == nil ? .init(op: .edit, id: id, field: "text", text: text) : .init(op: .edit, id: id, to: topic, field: "short", text: text)
    }
}

extension KnowledgeStore {
    /// 一句说法放在哪几页上，先放的在前
    func pages(of claim: String) throws -> [String] {
        var had: Set<String> = []
        return try database.rows("""
            SELECT f.parent FROM kb_places p JOIN kb_claims c ON c.id = p.claim AND c.gone_at IS NULL JOIN kb_nodes f ON f.id = p.facet AND f.gone_at IS NULL
            WHERE p.claim = ? AND p.gone_at IS NULL ORDER BY p.rowid
            """, [.text(claim)]).compactMap { $0[0].text }.filter { had.insert($0).inserted }
    }

    /// 哪一回退掉了它
    func undoer(of turn: String) throws -> String? { try database.rows("SELECT undone_by FROM kb_turns WHERE id = ?", [.text(turn)]).first?[0].text }
}

/// 整段的正文里换几个字：给 AI 看的那份里，几处出处写成「〔已证实，说法 3〕」，正文里是 [^s…]；换掉的那一截里的出处跟着新的字留下
enum PassageEdit {
    static func replacing(_ was: String, with text: String, in whole: String) -> String? {
        let raw = Array(whole.unicodeScalars)
        var plain = String.UnicodeScalarView(), at: [Int] = [], cites: [Range<Int>] = []
        var index = 0
        while index < raw.count {
            if raw[index] == "[", index + 1 < raw.count, raw[index + 1] == "^", let close = raw[index...].firstIndex(of: "]") {
                cites.append(index..<(close + 1))
                index = close + 1
                continue
            }
            plain.append(raw[index])
            at.append(index)
            index += 1
        }
        guard let span = QuoteFinder(String(plain)).span(was), !span.isEmpty else { return nil }
        let start = at[span.lowerBound], end = at[span.upperBound - 1] + 1
        func string(_ scalars: ArraySlice<Unicode.Scalar>) -> String {
            var view = String.UnicodeScalarView()
            view.append(contentsOf: scalars)
            return String(view)
        }
        let kept = text.isEmpty ? "" : cites.filter { $0.lowerBound >= start && $0.upperBound <= end }.map { string(raw[$0]) }.joined()
        return string(raw[..<start]) + text + kept + string(raw[end...])
    }
}
