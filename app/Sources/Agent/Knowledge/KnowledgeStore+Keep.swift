import Foundation

// 一起整理好的几页写进知识树（知识库第 42 张、docs/adr/0033）：点一回算一回，能整回撤。页上已经有的一句不动，只添新的、加出处；
// 碰到用户定过的（改过字的、拿掉了的、标记过的），那一样不动，别的照写。
extension KnowledgeStore {
    /// 要写的一页
    struct Keeping {
        var use: KeepPlan.Use
        var draft: KeepDraft
        /// 他自己写的想法，放在页里最前面
        var idea = ""
        /// 收藏里还缺的
        var gaps: [String] = []
        /// 照几条收藏整理的
        var items: Int
    }

    /// 一条收藏：资料库里的号、作者、哪天发的（没写的空着）
    struct Kept {
        var item: Int64
        var author: String
        var day: String?
    }

    static let topicNamed = """
        SELECT id FROM kb_nodes WHERE kind = 'topic' AND gone_at IS NULL AND COALESCE(json_extract(mine, '$.name'), name) = ? ORDER BY id LIMIT 1
        """
    /// 叫这个名字的一页
    func topic(named name: String) throws -> String? { try database.rows(Self.topicNamed, [.text(name)]).first?[0].text }

    /// 回知识库的哪一回、写成的几页（照给的先后；整页都没写成的是 nil）。done 和它一起存盘
    func keep(_ pages: [Keeping], from sources: [String: Kept], model: String, at: Date,
              done: (String, [String?]) throws -> Void) throws -> (turn: String, pages: [String?]) {
        var written: [String?] = []
        let turn = try turn(.ai, at: at, model: model) { turn in
            let work = KnowledgeKeeping(turn, try sources.mapValues { ($0, try enroll($0.item)) })
            written = try pages.map { try work.write($0) }
            try done(turn.id, written)
        }
        return (turn.id, written)
    }
}

private final class KnowledgeKeeping {
    private typealias Row = KnowledgeTable.Row
    private typealias Source = (kept: KnowledgeStore.Kept, id: Int64)

    private let turn: KnowledgeTurn
    private let sources: [String: Source]
    private var database: SQLite { turn.database }

    init(_ turn: KnowledgeTurn, _ sources: [String: (kept: KnowledgeStore.Kept, id: Int64)]) { (self.turn, self.sources) = (turn, sources) }

    /// 写一页，回它的编号
    func write(_ one: KnowledgeStore.Keeping) throws -> String? {
        let old = try page(one.use), id = try old ?? open(one.use), draft = one.draft
        var added = 0, changed: [String] = []
        // 他写的摆在头一节，所以先建头一节
        if !draft.line.isEmpty { try step { try self.turn.update(.nodes, id, ["line": .text(draft.line)]) } }
        for section in draft.sections {
            for row in section.rows { try step { added += try self.add(row, to: self.facet(section.name, on: id)) == nil ? 0 : 1 } }
        }
        for table in draft.tables { try step { added += try self.lay(table, on: id) } }
        for clash in draft.clashes { try step { added += try self.oppose(clash, on: id) } }
        for row in draft.olds { try step { if let told = try self.revise(row) { changed.append(told) } } }
        if let handy = draft.handy { try step { try self.hand(handy, on: id) } }
        if !one.idea.isEmpty { try step { try self.put(one.idea, on: id) } }
        try step { try self.need(one.gaps, on: id, refreshing: old != nil) }
        try step { try self.show(draft.shots, on: id) }
        if old == nil {
            try turn.did(id, .newTopic, "按 \(one.items) 条收藏整理出这一页")
        } else {
            guard added + changed.count > 0 || !one.idea.isEmpty else { return nil }
            try turn.bump(topic: id)
            try turn.did(id, .add, "补进 \(one.items) 条收藏" + (added > 0 ? "，新增 \(added) 句" : ""))
            for text in changed { try turn.did(id, .correct, text) }
        }
        return id
    }

    /// 一样一样来：碰到用户定过的，那一样整个不做
    private func step(_ body: () throws -> Void) throws {
        try database.execute("SAVEPOINT keep")
        do {
            try body()
            try database.execute("RELEASE keep")
        } catch {
            try database.execute("ROLLBACK TO keep")
            try database.execute("RELEASE keep")
            turn.forget()
            guard error is KnowledgeTurn.UserOwned || error is KnowledgeTurn.Declined else { throw error }
        }
    }

    // MARK: - 哪一页

    /// 已经有的那一页：说了接到哪一页的是它，同名的也是它
    private func page(_ use: KeepPlan.Use) throws -> String? {
        if let topic = use.topic, let home = try turn.home(of: topic), home.kind == .topic { return home.id }
        return try database.rows(KnowledgeStore.topicNamed, [.text(use.page)]).first?[0].text
    }

    private func open(_ use: KeepPlan.Use) throws -> String {
        let trunk = try turn.child(of: nil, .trunk, named: use.trunk) ?? turn.grow(.trunk, under: nil, name: use.trunk)
        let id = try turn.grow(.topic, under: trunk, name: use.page)
        try turn.update(.nodes, id, ["what": .text(use.text)])
        return id
    }

    private func facet(_ name: String, on page: String) throws -> String {
        let id = try turn.child(of: page, .facet, named: name) ?? turn.grow(.facet, under: page, name: name)
        try turn.update(.nodes, id, ["updated_at": .text(turn.stamp)])
        return id
    }

    // MARK: - 一句一句

    /// 添一句。没有一处出处认得出来的不添
    @discardableResult
    private func add(_ row: KeepDraft.Row, to facet: String, mark: Knowledge.Mark? = nil, why: String? = nil, label: Bool = true) throws -> String? {
        let cited = cited(row.cites)
        guard !cited.isEmpty else { return nil }
        let id = KnowledgeID.new(.claim), kind = row.derived ? .opinion : row.kind, judged = judged(cited.map(\.source.kept.author), kind, derived: row.derived)
        try turn.insert(.claims, [
            "id": .text(id), "text": .text(row.label.isEmpty || !label ? row.text : "\(row.label)：\(row.text)"), "kind": .text(kind.rawValue),
            "mark": .text((mark ?? judged.mark).rawValue), "why": .text(why ?? judged.why), "checked": .text("[]"), "state": .text("current"),
            "whole": .integer(0), "updated_at": .text(turn.stamp),
        ])
        // unused 写成空的：这一句自己就是一行，不归「写正文」那条老路管
        let short: SQLite.Value = row.label.isEmpty || !label ? .null : .text(row.text)
        try turn.put(id, in: facet, label: label ? row.label.orNil : nil, more: ["short": short, "unused": .text("")])
        for one in cited { try cite(id, one, row.text, row.derived ? .adds : .same) }
        return id
    }

    private typealias Cited = (source: Source, quotes: [KeptQuote])

    /// 一条收藏算一处，抄了几句的放在一起
    private func cited(_ cites: [KeepDraft.Cite]) -> [Cited] {
        cites.reduce(into: []) { found, cite in
            guard let source = sources[cite.key], var quote = cite.kept else { return }
            quote.zh = cite.sense.orNil
            if let at = found.firstIndex(where: { $0.source.id == source.id }) { found[at].quotes.append(quote) } else { found.append((source, [quote])) }
        }
    }

    private func cite(_ claim: String, _ one: Cited, _ text: String, _ relation: Knowledge.Relation) throws {
        try turn.insert(.sources, [
            "id": .text(KnowledgeID.new(.source)), "claim": .text(claim), "item": .integer(one.source.id), "position": try turn.next(.sources, "claim", claim),
            "text": .text(text), "quotes": try KnowledgeStore.json(one.quotes), "origin": .text(Knowledge.Origin.author.rawValue),
            "day": one.source.kept.day.map(SQLite.Value.text) ?? .null, "relation": .text(relation.rawValue), "at": .text(turn.stamp),
        ])
    }

    /// 看法是观点；两个不相干的人都直接这么说，已证实；别的单一来源
    private func judged(_ authors: [String], _ kind: Knowledge.Kind, derived: Bool) -> (mark: Knowledge.Mark, why: String) {
        if derived { return (.opinion, KnowledgeWording.derived("")) }
        var had: Set<String> = []
        let known = authors.map(Speaker.name).filter { !$0.isEmpty && !Speaker.isUnknown($0) && had.insert(Speaker.key($0)).inserted }
        if kind == .opinion { return (.opinion, KnowledgeWording.opinion(of: known.first ?? "", relayed: false, who: nil)) }
        return known.count > 1 ? (.confirmed, KnowledgeWording.agreed(known)) : (.single, KnowledgeWording.alone(known.first))
    }

    /// 页上原来的一句：又有人这么说、说法相反、不算数了。回更新记录里怎么写
    private func revise(_ row: KeepDraft.Row) throws -> String? {
        guard let was = row.was else { return nil }
        let cited = cited(row.cites), old = try turn.claim(was.claim), brief = KnowledgeTurn.brief(KnowledgeTurn.shown(old.row))
        guard let first = cited.first else { return nil }
        let had = Set(try database.rows("SELECT item FROM kb_sources WHERE claim = ?", [.text(old.id)]).compactMap { $0[0].integer })
        let fresh = cited.filter { !had.contains($0.source.id) }
        switch was.relation {
        case .same:
            guard !fresh.isEmpty else { return nil }
            for one in fresh { try cite(old.id, one, row.text.orNil ?? KnowledgeTurn.shown(old.row), .same) }
            if old.row["mark"]?.text == Knowledge.Mark.single.rawValue, KnowledgeTable.mine(old.row["mine"]?.text)["mark"] == nil {
                let authors = try database.rows(KnowledgeStore.voicesOfClaim, [.text(old.id)]).map { $0[1].text ?? "" }
                let judged = judged(authors, .fact, derived: false)
                try turn.update(.claims, old.id, ["mark": .text(judged.mark.rawValue), "why": .text(judged.why)])
            }
            return brief + "又有一处这么说"
        case .against:
            for one in fresh { try cite(old.id, one, row.text, .against) }
            try turn.update(.claims, old.id, ["mark": .text(Knowledge.Mark.disputed.rawValue), "why": .text("有一条收藏说法相反：\(row.text)"),
                                              "updated_at": .text(turn.stamp)])
            return brief + "有人说法相反"
        case .ended:
            try turn.update(.claims, old.id, ["state": .text("ended"), "because": .text(row.text), "turned_by": .integer(first.source.id),
                                              "updated_at": .text(turn.stamp)])
            return "划掉\(brief)：\(row.text)"
        }
    }

    // MARK: - 表、相反、拿去用

    /// 一行一句说法，页上画成一张表，行尾引着那一句
    private func lay(_ table: KeepDraft.Table, on page: String) throws -> Int {
        let facet = try facet(table.section, on: page)
        func line(_ cells: [String]) -> String { "| " + cells.map { $0.replacing("|", with: "／") }.joined(separator: " | ") + " |" }
        var lines = [line(table.head), line(table.head.map { _ in "---" })]
        for row in table.rows {
            guard let id = try add(row, to: facet, label: false) else { continue }
            var cells = row.cells
            if let last = cells.lastIndex(where: { !$0.isEmpty }) { cells[last] += "[^\(id)]" }
            lines.append(line(cells))
        }
        guard lines.count > 2 else { return 0 }
        try write(lines.joined(separator: "\n"), in: facet, on: page)
        return lines.count - 2
    }

    /// 两边各说各的，合成一句有争议的说法；正文里一边一行，最后是怎么选
    private func oppose(_ clash: KeepDraft.Clash, on page: String) throws -> Int {
        if let there = clash.joins { return try join(clash, into: there, on: page) }
        let facet = try facet(KnowledgePage.clashes, on: page), cites = clash.sides.flatMap(\.cites)
        let count = Set(cites.map(\.key)).count, why = count > 1 ? "\(count) 条收藏说法相反" : "同一条收藏里写着两种说法"
        let whole = KeepDraft.Row(text: "\(clash.about)，几边说法相反", cites: clash.sides.first?.cites ?? [])
        guard let id = try add(whole, to: facet, mark: .disputed, why: why) else { return 0 }
        for one in cited(clash.sides.dropFirst().flatMap(\.cites)) { try cite(id, one, whole.text, .against) }
        let mark = "[^\(id)]"
        let sides = clash.sides.map { KeepClash.line($0, mark) }
        var parts = ["**\(clash.about)**（说法相反）\(mark)", sides.joined(separator: "\n")]
        if !clash.choose.isEmpty {
            parts.append((clash.choose.last.map { "。！？".contains($0) } == true ? clash.choose : clash.choose + "。") + "这是对照两边推出来的，没有人这样说过。\(mark)")
        }
        try write(parts.joined(separator: "\n\n"), in: facet, on: page)
        return 1
    }

    /// 页上已经写着这处争议：多出来的几边接在原来几边后面，怎么选那一句不动。那一段是用户改过的，只添出处
    private func join(_ clash: KeepDraft.Clash, into id: String, on page: String) throws -> Int {
        let old = try turn.claim(id), cited = cited(clash.sides.flatMap(\.cites))
        guard !cited.isEmpty else { return 0 }
        for one in cited { try cite(old.id, one, clash.sides[0].text, .against) }
        let count = try database.rows("SELECT COUNT(DISTINCT item) FROM kb_sources WHERE claim = ?", [.text(old.id)])[0][0].integer ?? 0
        try turn.update(.claims, old.id, ["why": .text("\(count) 条收藏说法相反"), "updated_at": .text(turn.stamp)])
        for row in try database.rows("SELECT id, text, mine FROM kb_paragraphs WHERE topic = ? AND gone_at IS NULL", [.text(page)]) {
            guard let paragraph = row[0].text, let body = row[1].text, body.contains("[^\(old.id)]"), KnowledgeTable.mine(row[2].text)["text"] == nil,
                  let whole = KeepClash.joined(body, clash.sides.map { KeepClash.line($0, "[^\(old.id)]") }) else { continue }
            try turn.update(.paragraphs, paragraph, ["text": .text(whole), "updated_at": .text(turn.stamp)])
        }
        return 1
    }

    private func write(_ text: String, in facet: String, on page: String) throws {
        try turn.insert(.paragraphs, ["id": .text(KnowledgeID.new(.paragraph)), "topic": .text(page), "facet": .text(facet),
                                      "position": try turn.next(.paragraphs, "topic", page), "text": .text(text), "updated_at": .text(turn.stamp)])
    }

    private func hand(_ handy: KeepDraft.Handy, on page: String) throws {
        let facet = try facet(KnowledgePage.handy, on: page), text = KnowledgePage.handed(handy.title, handy.note, handy.text)
        // 同名的换成新的，别的留着
        for row in try database.rows("SELECT id, text FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL", [.text(facet)])
        where row[1].text.flatMap(KnowledgePage.handed)?.title == handy.title {
            if let id = row[0].text { try turn.update(.paragraphs, id, ["gone_at": .text(turn.stamp)]) }
        }
        try write(text, in: facet, on: page)
    }

    /// 他自己写的一段，在头一节的最前面
    private func put(_ idea: String, on page: String) throws {
        guard let first = try turn.children(of: page, .facet).first?.id else { return }
        let top = try database.rows("SELECT COALESCE(MIN(position), 1) - 1 FROM kb_paragraphs WHERE topic = ?", [.text(page)])[0][0]
        try turn.insert(.paragraphs, ["id": .text(KnowledgeID.new(.paragraph)), "topic": .text(page), "facet": .text(first), "position": top, "text": .text(""),
                                      "mine": KnowledgeTable.json(["text": idea]).map(SQLite.Value.text) ?? .null,
                                      "updated_at": .text(turn.stamp)], handed: true)
    }

    // MARK: - 还缺的、原图

    /// 补旧页时，它看着页上还缺的几样重新说了一遍：不再缺的收掉
    private func need(_ gaps: [String], on page: String, refreshing: Bool) throws {
        let there = try database.rows("SELECT id, text FROM kb_gaps WHERE topic = ? AND filled_at IS NULL", [.text(page)])
        for row in there where refreshing && !gaps.contains(row[1].text ?? "") {
            if let id = row[0].text { try turn.update(.gaps, id, ["filled_at": .text(turn.stamp)]) }
        }
        for text in gaps where !there.contains(where: { $0[1].text == text }) {
            try turn.insert(.gaps, ["id": .text(KnowledgeID.new(.gap)), "topic": .text(page), "position": try turn.next(.gaps, "topic", page),
                                    "text": .text(text), "why": .text("")])
        }
    }

    private func show(_ keys: [String], on page: String) throws {
        let ids = keys.compactMap { sources[$0]?.id }
        guard !ids.isEmpty, let row = try turn.row(.nodes, page) else { return }
        let had = KnowledgeStore.read([Int64].self, row["shots"]) ?? []
        try turn.update(.nodes, page, ["shots": try KnowledgeStore.json(had + ids.filter { !had.contains($0) })])
    }
}

extension KnowledgePage {
    /// 「拿去用」的一份在库里的写法：题目、说明、一个代码块
    static func handed(_ title: String, _ note: String, _ text: String) -> String {
        let fence = text.contains("```") ? "````" : "```"
        return ["**\(title)**", note, "\(fence)\n\(text)\n\(fence)"].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// 照那个写法认回来；改得认不出的是 nil
    static func handed(_ whole: String) -> (title: String, note: String, text: String)? {
        guard let match = whole.wholeMatch(of: /(?s)\*\*([^\n]+?)\*\*\n+(?:([^\n`][^\n]*)\n+)?(`{3,4})[^\n]*\n(.*?)\n\3\s*/)?.output else { return nil }
        return (String(match.1), match.2.map(String.init) ?? "", String(match.4))
    }
}
