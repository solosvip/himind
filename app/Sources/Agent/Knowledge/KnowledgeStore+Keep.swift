import Foundation

// 聊定了的一页写进知识树（知识库第 42 张、docs/adr/0034）：点一回算一回，能整回撤。从头写的是新的一页；改旧的一页，只动写到的几行：
// 换掉的添一句新的，旧的留着、写明换成了哪一句；用户自己改过字、标过的不动。
extension KnowledgeStore {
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

    /// head 是开头的那条（来源/平台编号），title 是更新记录里怎么叫它。一样都没动的回 nil，不记一回。done 和它一起存盘
    func keep(_ draft: KeepDraft, head: String, title: String, from sources: [String: Kept], model: String, at: Date,
              done: (String, KeepDone) throws -> Void) throws -> KeepDone? {
        struct Nothing: Error {}
        var made: KeepDone?
        do {
            _ = try turn(.ai, at: at, model: model) { turn in
                let work = KnowledgeKeeping(turn, try sources.mapValues { ($0, try enroll($0.item)) }, head: head)
                guard let one = try work.write(draft, title) else { throw Nothing() }
                made = one
                try done(turn.id, one)
            }
        } catch is Nothing { return nil }
        return made
    }
}

private final class KnowledgeKeeping {
    private typealias Row = KnowledgeTable.Row
    private typealias Source = (kept: KnowledgeStore.Kept, id: Int64)
    /// 页上的一句：在哪一节、哪个位置
    private typealias Spot = (id: String, row: Row, place: KnowledgeTurn.Place)

    private let turn: KnowledgeTurn
    private let sources: [String: Source]
    private let head: String
    private var told = KeepDone(topic: "")
    private var database: SQLite { turn.database }

    init(_ turn: KnowledgeTurn, _ sources: [String: (kept: KnowledgeStore.Kept, id: Int64)], head: String) {
        (self.turn, self.sources, self.head) = (turn, sources, head)
    }

    func write(_ draft: KeepDraft, _ title: String) throws -> KeepDone? {
        let old = try draft.topic.flatMap { try turn.home(of: $0) }.flatMap { $0.kind == .topic ? $0.id : nil }, page = try old ?? open(draft)
        (told.topic, told.isNew, told.dropped) = (page, old == nil, draft.dropped)
        for section in draft.sections {
            let cells = section.rows.filter { !$0.cells.isEmpty }
            if !cells.isEmpty { try step { try self.lay(cells, head: section.head, in: section.name, on: page) } }
            for row in section.rows where row.cells.isEmpty { try step { try self.write(row, in: section.name, on: page) } }
        }
        var isMore = false
        for one in draft.handy { try step { isMore = try self.hand(one, on: page) || isMore } }
        if !draft.line.isEmpty {
            try step { isMore = try self.turn.update(.nodes, page, ["line": .text(draft.line), "what": .text(draft.line)]) || isMore }
        }
        try step { try self.show(draft.shots, on: page) }
        guard told.isNew || told.added + told.changed + told.gone + told.same > 0 || isMore else { return nil }
        try turn.bump(topic: page)
        told.name = try turn.name(of: page)
        try turn.did(page, told.isNew ? .newTopic : told.changed + told.gone > 0 ? .correct : .add, "存入《\(title)》，" + told.did)
        return told
    }

    /// 一样一样来：碰到用户定过的，那一样整个不做
    private func step(_ body: () throws -> Void) throws {
        try database.execute("SAVEPOINT keep")
        let before = told
        do {
            try body()
            try database.execute("RELEASE keep")
        } catch {
            try database.execute("ROLLBACK TO keep")
            try database.execute("RELEASE keep")
            turn.forget()
            told = before
            guard error is KnowledgeTurn.UserOwned || error is KnowledgeTurn.Declined else { throw error }
            told.held += 1
        }
    }

    // MARK: - 页、节

    private func open(_ draft: KeepDraft) throws -> String {
        let trunk = try turn.child(of: nil, .trunk, named: draft.trunk) ?? turn.grow(.trunk, under: nil, name: draft.trunk)
        told.trunk = draft.trunk
        return try turn.grow(.topic, under: trunk, name: draft.name)
    }

    /// 只差标点的算同一节
    private func facet(_ name: String, on page: String) throws -> String {
        let there = try turn.children(of: page, .facet).first { KeepOld.bare(KnowledgeTurn.name($0.row)) == KeepOld.bare(name) }?.id
        let id = try there ?? turn.grow(.facet, under: page, name: name)
        try turn.update(.nodes, id, ["updated_at": .text(turn.stamp)])
        return id
    }

    // MARK: - 一句

    private func write(_ row: KeepDraft.Row, in section: String, on page: String) throws {
        switch row.was {
        case nil:
            _ = try add(row, to: facet(section, on: page))
            told.added += 1
        case .same(let id): try back(id, row)
        case .gone(let id):
            let old = try spot(id, on: page)
            try strike(old, row.why, became: nil)
            told.gone += 1
        case .changed(let id):
            let old = try spot(id, on: page), new = try add(row, to: old.place.facet, at: old.place.row["position"], from: old)
            try strike(old, row.why, became: new)
            told.changed += 1
        }
    }

    /// 页上的那一句。用户自己改过字、标过、改过短句的不动
    private func spot(_ id: String, on page: String) throws -> Spot {
        let old = try turn.claim(id)
        guard let place = try turn.place(of: old.id, on: page) else { throw KnowledgeTurn.Declined(why: "这一句已经不在这一页上") }
        let mine = KnowledgeTable.mine(old.row["mine"]?.text), here = KnowledgeTable.mine(place.row["mine"]?.text)
        guard mine["text"] == nil, mine["mark"] == nil, here["short"] == nil, here["label"] == nil else { throw KnowledgeTurn.Declined(why: "这一句用户自己定过") }
        return (old.id, old.row, place)
    }

    /// 添一句。old 是它换掉的那一句：标着旧的那几条的，原话照抄过来
    private func add(_ row: KeepDraft.Row, to facet: String, at position: SQLite.Value? = nil, from old: Spot? = nil) throws -> String {
        let id = KnowledgeID.new(.claim), isLabeled = !row.label.isEmpty && row.cells.isEmpty, cited = cited(row.cites)
        let carried = try old.map { try self.carried(row, $0.id) } ?? []
        var (mark, why) = judged(row, cited)
        // 还是旧的那几条说的，只换了个说法：标记照旧
        if cited.isEmpty, !carried.isEmpty, let old {
            (mark, why) = (old.row["mark"]?.text.flatMap(Knowledge.Mark.init(rawValue:)) ?? .single, old.row["why"]?.text ?? "")
        }
        let isOwn = cited.isEmpty && carried.isEmpty
        if isOwn { told.own += 1 }
        try turn.insert(.claims, [
            "id": .text(id), "text": .text(isLabeled ? "\(row.label)：\(row.text)" : row.text),
            "kind": .text((isOwn ? .opinion : row.kind).rawValue), "mark": .text(mark.rawValue), "why": .text(why),
            "checked": .text("[]"), "state": .text("current"), "whole": .integer(0), "updated_at": .text(turn.stamp),
            "own": isOwn ? .integer(1) : .null,
        ])
        // unused 写成空的：这一句自己就是一行，不归「写正文」那条老路管
        var more: Row = ["short": isLabeled ? .text(row.text) : .null, "unused": .text("")]
        if let position { more["position"] = position }
        _ = try turn.put(id, in: facet, label: isLabeled ? row.label : nil, more: more)
        for one in cited { try cite(id, one, row.text) }
        for var source in carried {
            (source["id"], source["claim"], source["saying"]) = (.text(KnowledgeID.new(.source)), .text(id), .null)
            if !cited.isEmpty { source["relation"] = .text(Knowledge.Relation.adds.rawValue) }
            (source["at"], source["position"]) = (.text(turn.stamp), try turn.next(.sources, "claim", id))
            try turn.insert(.sources, source)
        }
        return id
    }

    /// 又有人这么说：添上出处，标记照现在的几处重算
    private func back(_ id: String, _ row: KeepDraft.Row) throws {
        let old = try turn.claim(id), had = Set(try database.rows("SELECT item FROM kb_sources WHERE claim = ?", [.text(old.id)]).compactMap { $0[0].integer })
        let fresh = cited(row.cites).filter { !had.contains($0.source.id) }
        guard !fresh.isEmpty else { return }
        for one in fresh { try cite(old.id, one, KnowledgeTurn.shown(old.row)) }
        told.same += 1
        guard let mark = old.row["mark"]?.text, [Knowledge.Mark.single.rawValue, Knowledge.Mark.opinion.rawValue].contains(mark),
              KnowledgeTable.mine(old.row["mine"]?.text)["mark"] == nil, had.isEmpty || mark == Knowledge.Mark.single.rawValue else { return }
        let names = Self.people(try database.rows(KnowledgeStore.voicesOfClaim, [.text(old.id)]).map { $0[1].text ?? "" })
        try turn.update(.claims, old.id, names.count > 1 ? ["mark": .text(Knowledge.Mark.confirmed.rawValue), "why": .text(KnowledgeWording.agreed(names))]
            : ["mark": .text(Knowledge.Mark.single.rawValue), "why": .text(KnowledgeWording.alone(names.first))])
    }

    /// 旧的那一句不算数了：为什么、换成了哪一句
    private func strike(_ old: Spot, _ why: String, became: String?) throws {
        try turn.update(.claims, old.id, [
            "state": .text(became == nil ? "ended" : "changed"), "because": .text(why.orNil ?? "照新存的一条改得更准"), "became": became.map(SQLite.Value.text) ?? .null,
            "turned_by": sources[head].map { .integer($0.id) } ?? .null, "updated_at": .text(turn.stamp),
        ])
        try turn.stale(citing: old.id)
    }

    // MARK: - 出处、标记

    private typealias Cited = (source: Source, who: String, isWhole: Bool, quotes: [KeptQuote])

    /// 一条收藏算一处，抄了几句的放在一起；转述别人的另算
    private func cited(_ cites: [KeepDraft.Cite]) -> [Cited] {
        cites.reduce(into: []) { found, cite in
            guard let source = sources[cite.key], let quote = cite.quote else { return }
            let who = Speaker.isAuthor(cite.who, source.kept.author, byline: "") ? "" : cite.who
            if let at = found.firstIndex(where: { $0.source.id == source.id && $0.who == who }) {
                found[at].quotes.append(quote)
                found[at].isWhole = found[at].isWhole || cite.isWhole
            } else {
                found.append((source, who, cite.isWhole, [quote]))
            }
        }
    }

    private func carried(_ row: KeepDraft.Row, _ old: String) throws -> [Row] {
        let items = Set(row.cites.filter { $0.quote == nil }.compactMap { sources[$0.key]?.id })
        return try database.rows("SELECT id, item FROM kb_sources WHERE claim = ? ORDER BY position, id", [.text(old)]).compactMap { found in
            guard let id = found[0].text, let item = found[1].integer, items.contains(item) else { return nil }
            return try turn.row(.sources, id)
        }
    }

    private func cite(_ claim: String, _ one: Cited, _ text: String) throws {
        try turn.insert(.sources, [
            "id": .text(KnowledgeID.new(.source)), "claim": .text(claim), "item": .integer(one.source.id), "position": try turn.next(.sources, "claim", claim),
            "text": .text(text), "quotes": try KnowledgeStore.json(one.quotes),
            "origin": .text((one.who.isEmpty ? Knowledge.Origin.author : .relayed).rawValue), "who": one.who.orNil.map(SQLite.Value.text) ?? .null,
            "day": one.source.kept.day.map(SQLite.Value.text) ?? .null,
            "relation": .text((one.isWhole ? Knowledge.Relation.same : .adds).rawValue), "at": .text(turn.stamp),
        ])
    }

    /// 没有出处的是 AI 补的；看法是观点；两个不相干的人各自都说全了的才算已证实；各说了一部分的还是单一来源
    private func judged(_ row: KeepDraft.Row, _ cited: [Cited]) -> (mark: Knowledge.Mark, why: String) {
        guard let first = cited.first else { return (.opinion, Self.added) }
        func name(_ one: Cited) -> String { one.who.orNil ?? one.source.kept.author }
        if row.kind == .opinion { return (.opinion, KnowledgeWording.opinion(of: first.source.kept.author, relayed: !first.who.isEmpty, who: first.who.orNil)) }
        let whole = Self.people(cited.filter(\.isWhole).map(name)), all = Self.people(cited.map(name))
        if whole.count > 1 { return (.confirmed, KnowledgeWording.agreed(whole)) }
        return (.single, whole.isEmpty && all.count > 1 ? "\(all.prefix(2).joined(separator: "、"))各说了一部分" : KnowledgeWording.alone(whole.first ?? all.first))
    }

    /// 收藏里没有人这么说的一句，写明是补的
    static let added = "收藏里没有人这么说，是 AI 写这一页时补的"

    /// 认得出名字的几个人，不重复
    private static func people(_ names: [String]) -> [String] {
        var had: Set<String> = []
        return names.map(Speaker.name).filter { !$0.isEmpty && !Speaker.isUnknown($0) && had.insert(Speaker.key($0)).inserted }
    }

    // MARK: - 表

    /// 一行一句说法，页上画成一张表，行尾引着那一句。那一节已经有表的，换哪一行、添哪一行都在原来那张上；用户改过那张表的，照一行一件事写
    private func lay(_ rows: [KeepDraft.Row], head: [String], in section: String, on page: String) throws {
        let facet = try facet(section, on: page)
        let there = try database.rows("SELECT id, text, mine FROM kb_paragraphs WHERE facet = ? AND gone_at IS NULL ORDER BY position, id", [.text(facet)])
            .first { $0[1].text?.contains(/\|\s*-{3}/) == true }
        if let there, KnowledgeTable.mine(there[2].text)["text"] != nil {
            for var row in rows {
                (row.text, row.cells) = (row.cells.dropFirst().filter { !$0.isEmpty }.joined(separator: "，"), [])
                try write(row, in: section, on: page)
            }
            return
        }
        let wide = rows.map(\.cells.count).max() ?? 0, top = head.isEmpty ? Array(repeating: "", count: wide) : head
        var lines = there?[1].text?.components(separatedBy: "\n") ?? [Self.line(top), Self.line(top.map { _ in "---" })]
        for row in rows {
            var old: Spot?
            switch row.was {
            case nil: break
            case .same(let id):
                try back(id, row)
                continue
            case .changed(let id), .gone(let id): old = try spot(id, on: page)
            }
            let at = old.flatMap { old in lines.firstIndex { $0.contains("[^\(old.id)]") } }
            if let old, case .gone = row.was {
                if let at { lines.remove(at: at) }
                try strike(old, row.why, became: nil)
                told.gone += 1
                continue
            }
            let id = try add(row, to: facet, from: old)
            var cells = (0..<max(top.count, 1)).map { row.cells.indices.contains($0) ? row.cells[$0] : "" }
            if let last = cells.lastIndex(where: { !$0.isEmpty }) { cells[last] += "[^\(id)]" }
            let end = (lines.lastIndex { $0.hasPrefix("|") } ?? lines.count - 1) + 1
            if let at { lines[at] = Self.line(cells) } else { lines.insert(Self.line(cells), at: end) }
            if let old { try strike(old, row.why, became: id) }
            if old == nil { told.added += 1 } else { told.changed += 1 }
        }
        let text = lines.joined(separator: "\n")
        if let id = there?[0].text { try turn.update(.paragraphs, id, ["text": .text(text), "stale": .integer(0), "updated_at": .text(turn.stamp)]) } else {
            try put(text, in: facet, on: page)
        }
    }

    private static func line(_ cells: [String]) -> String { "| " + cells.map { $0.replacing("|", with: "／") }.joined(separator: " | ") + " |" }

    private func put(_ text: String, in facet: String, on page: String) throws {
        try turn.insert(.paragraphs, ["id": .text(KnowledgeID.new(.paragraph)), "topic": .text(page), "facet": .text(facet),
                                      "position": try turn.next(.paragraphs, "topic", page), "text": .text(text), "updated_at": .text(turn.stamp)])
    }

    // MARK: - 拿去用、原图

    /// 页上已经有的那一份换成新的，别的留着
    private func hand(_ one: KeepDraft.Handy, on page: String) throws -> Bool {
        let text = KnowledgePage.handed(one.handy.title, one.handy.note, one.handy.text)
        if let id = one.id, try turn.row(.paragraphs, id) != nil {
            return try turn.update(.paragraphs, id, ["text": .text(text), "updated_at": .text(turn.stamp)])
        }
        try put(text, in: facet(KnowledgePage.handy, on: page), on: page)
        return true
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
