import Foundation

// 读完一份收藏，写进知识树（知识库第 15 张）：草稿（StudyDraft）整份算一回，能整回撤。
// 旧的只划掉，不删：改成的另写一条，旧的留着、写明换成了哪一条。碰到用户定过的（改过字的、拿掉了的、标记过的），那一样不动，别的照写。
extension KnowledgeStore {
    /// 从哪份收藏来的
    struct Studied {
        /// 资料库里的号
        var item: Int64
        /// 作者、给 AI 看的开头那行怎么写他、哪天发的（没写的空着）、哪天存的
        var author: String
        var byline = ""
        var day: String?
        var saved: String?
        /// 全文：看别的叫法在不在里头
        var text: String
        /// 不是自己读的，是别的 AI 补的一句：哪个工具（知识库第 37 张）
        var by: String?
    }

    /// 回写进树的那一回；什么都没写成是 nil。done 和它一起存盘：断在中间不会读第二遍
    func study(_ draft: StudyDraft, from source: Studied, model: String, at: Date, done: (String?) throws -> Void) throws -> KnowledgeTurn? {
        struct Nothing: Error {}
        do {
            return try turn(.ai, at: at, model: model) { turn in
                let work = try KnowledgeStudying(turn, draft, source, kept: enroll(source.item))
                try work.run()
                guard work.wrote else { throw Nothing() }
                // 窗口照它认：这一回是读收藏来的，说一声写到了哪。别的 AI 补的，由它自己跟用户说
                if source.by == nil { turn.touch(turn.id) }
                try done(turn.id)
            }
        } catch is Nothing {
            try done(nil)
            return nil
        }
    }
}

private final class KnowledgeStudying {
    private typealias Row = KnowledgeTable.Row

    private let turn: KnowledgeTurn
    private let draft: StudyDraft
    private let source: KnowledgeStore.Studied
    /// 收藏在 kb_items 里的号
    private let kept: Int64
    private var database: SQLite { turn.database }
    /// 草稿里的第几页、第几条，写进库以后是哪个号
    private var pages: [Int: String] = [:]
    private var claims: [Int: String] = [:]
    /// 名字、别的叫法 → 哪一页：认「谁说的」
    private var people: [String: String] = [:]
    /// 更新记录里每一页写什么。改过的在前
    private var said: [String: Told] = [:]
    private var order: [String] = []
    private(set) var wrote = false

    private struct Told {
        var fresh = false
        var added = 0
        var changed: [String] = []
        /// 这一份没直接说到，跟着别的一条改的
        var followed: [String] = []
        var same: [String] = []
        /// 别的 AI 补的几句
        var lent: [String] = []
        var laidOut = false
    }

    init(_ turn: KnowledgeTurn, _ draft: StudyDraft, _ source: KnowledgeStore.Studied, kept: Int64) throws {
        (self.turn, self.draft, self.source, self.kept) = (turn, draft, source, kept)
        for (at, page) in draft.pages.enumerated() { pages[at] = page.id }
        for (at, claim) in draft.claims.enumerated() where !claim.isNew { claims[at] = claim.said.id }
    }

    func run() throws {
        try database.execute("UPDATE kb_turns SET item = ? WHERE seq = ?", [.integer(kept), .integer(turn.seq)])
        try open()
        for name in try names() { people[PageNames.key(name.name)] = people[PageNames.key(name.name)] ?? name.page }
        for at in draft.claims.indices where draft.claims[at].isNew && draft.claims[at].was == nil { try step { try self.write(at) } }
        for at in draft.claims.indices where !draft.claims[at].isNew { try step { try self.move(at) } }
        for at in draft.pages.indices { try step { try self.name(at) } }
        for at in draft.pages.indices where draft.pages[at].retold && draft.pages[at].into == nil { try step { try self.retell(at) } }
        for at in draft.pages.indices where draft.pages[at].id != nil && draft.pages[at].into != nil { try step { try self.merge(at) } }
        guard wrote else { return }
        for id in order where said[id]?.fresh != true {
            try turn.bump(topic: id)
            guard source.by == nil else { continue }
            // 老页写的是一段段的正文：这一回动到了它，换成一行一件事
            if try turn.layOut(id) { tell(id) { $0.laidOut = true } }
        }
        if source.by == nil { try turn.climb() }
        try tell()
    }

    /// 一样一样来：碰到用户定过的，那一样整个不做
    private func step(_ body: () throws -> Void) throws {
        try database.execute("SAVEPOINT study")
        let before = (said, order, wrote, claims)
        do {
            try body()
            try database.execute("RELEASE study")
        } catch {
            try database.execute("ROLLBACK TO study")
            try database.execute("RELEASE study")
            turn.forget()
            (said, order, wrote, claims) = before
            guard error is KnowledgeTurn.UserOwned || error is KnowledgeTurn.Declined else { throw error }
        }
    }

    // MARK: - 页

    /// 新开的几页：有说法放在上面的，和别的新页归在它下面的。先都放在树外，够了条数再上树（climb）
    private func open() throws {
        var used = Set(draft.claims.flatMap { $0.isNew ? $0.spots.compactMap { draft.page($0.page) } : [] }), next = Array(used)
        while let at = next.popLast() {
            if let above = draft.page(draft.pages[at].under), used.insert(above).inserted { next.append(above) }
        }
        let fresh = draft.pages.indices.filter { used.contains($0) && draft.pages[$0].id == nil && draft.pages[$0].into == nil }
        for at in fresh { pages[at] = try turn.grow(.topic, under: nil, name: draft.pages[at].name) }
        for at in fresh {
            let page = draft.pages[at]
            guard let id = pages[at] else { continue }
            let under = draft.page(page.under).map { pages[$0] ?? "" } ?? page.under, maybe = draft.page(page.maybe).flatMap { pages[$0] }
            let why = maybe == nil ? nil : page.why.orNil
            try turn.update(.nodes, id, ["what": page.what.orNil.map(SQLite.Value.text) ?? .null, "wants": under.orNil.map(SQLite.Value.text) ?? .null,
                                         "maybe": maybe.map(SQLite.Value.text) ?? .null, "maybe_why": why.map(SQLite.Value.text) ?? .null])
            tell(id) { $0.fresh = true }
        }
    }

    private func names() throws -> [(page: String, name: String)] {
        try database.rows("""
            SELECT id, COALESCE(json_extract(mine, '$.name'), name) FROM kb_nodes WHERE kind = 'topic' AND gone_at IS NULL
            UNION ALL SELECT a.topic, a.name FROM kb_aliases a JOIN kb_nodes n ON n.id = a.topic AND n.gone_at IS NULL WHERE a.gone_at IS NULL
            """).compactMap { row in row[0].text.map { ($0, row[1].text ?? "") } }
            + draft.pages.enumerated().filter { $0.element.into == nil }.flatMap { at, page in pages[at].map { id in page.added.map { (id, $0) } } ?? [] }
    }

    /// 添的别的叫法；以前是 AI 自己知道的，这份里真这么叫了，记上
    private func name(_ at: Int) throws {
        guard let id = pages[at], draft.pages[at].into == nil, order.contains(id) || !draft.pages[at].added.isEmpty,
              try turn.row(.nodes, id) != nil else { return }
        let there = try database.rows("SELECT id, key, said, gone_at, name FROM kb_aliases WHERE topic = ? ORDER BY rowid", [.text(id)])
        for row in there where row[2].integer == 0 && row[3] == .null {
            if let alias = row[0].text, isHere(row[4].text ?? "") { try turn.update(.aliases, alias, ["said": .integer(1), "item": .integer(kept)]) }
        }
        let own = try PageNames.key(turn.name(of: id))
        var known = Set(there.compactMap { $0[1].text })
        for name in draft.pages[at].added {
            let key = PageNames.key(name)
            // 用户删掉过的不再添
            guard key != own, known.insert(key).inserted else { continue }
            let here = isHere(name)
            try turn.insert(.aliases, ["id": .text(KnowledgeID.new(.alias)), "topic": .text(id), "name": .text(name), "key": .text(key),
                                       "item": here ? .integer(kept) : .null, "said": .integer(here ? 1 : 0)])
            wrote = true
        }
    }

    /// 开头那句「是什么」过时了，换一句。用户自己改过简介的不动
    private func retell(_ at: Int) throws {
        guard let id = pages[at], let row = try turn.row(.nodes, id), row["gone_at"] ?? .null == .null else { return }
        guard KnowledgeTable.mine(row["mine"]?.text)["line"] == nil else { throw KnowledgeTurn.Declined(why: "简介是用户自己写的，不动") }
        let what = SQLite.Value.text(draft.pages[at].what)
        // 以前那条路写的简介在 line 里，页上照它显示：两处一起换
        try turn.update(.nodes, id, row["line"]?.text?.orNil == nil ? ["what": what] : ["what": what, "line": what])
        wrote = true
        tell(id) { $0.followed.append("跟着改了简介") }
    }

    private func isHere(_ name: String) -> Bool { !PageNames([("", name)]).counts(in: source.text).isEmpty }

    /// 库里的两页是同一样。两页都没被用户动过、并进去的那页没有写好的正文、也没和别处连着，才并；不然只记下「可能是同一样」，等用户看
    private func merge(_ at: Int) throws {
        guard let gone = pages[at], let into = draft.pages[at].into.flatMap(draft.page), let keep = pages[into], gone != keep,
              let old = try turn.home(of: gone), let new = try turn.home(of: keep), old.id != new.id else { return }
        let busy = try [old.row, new.row].contains { $0["mine"] ?? .null != .null || $0["starred"]?.integer == 1 } || !database.rows("""
            SELECT 1 FROM kb_paragraphs WHERE topic = ?1 AND gone_at IS NULL UNION ALL SELECT 1 FROM kb_related WHERE a = ?1 OR b = ?1
              UNION ALL SELECT 1 FROM kb_nodes WHERE parent = ?1 AND gone_at IS NULL AND mine IS NOT NULL
              UNION ALL SELECT 1 FROM kb_places p JOIN kb_nodes f ON f.id = p.facet WHERE f.parent = ?1 AND p.gone_at IS NULL AND p.mine IS NOT NULL LIMIT 1
            """, [.text(old.id)]).isEmpty
        guard !busy else {
            // 用户说过不是同一样的、已经等着他看的，不再提
            guard try !turn.areApart(old.id, new.id), old.row["maybe"]?.text != new.id, new.row["maybe"]?.text != old.id else { return }
            try turn.update(.nodes, old.id, ["maybe": .text(new.id), "maybe_why": draft.pages[at].why.orNil.map(SQLite.Value.text) ?? .null])
            wrote = true
            return tell(old.id) { $0.changed.append("可能和「\((try? self.turn.name(of: new.id)) ?? "")」是同一样") }
        }
        let name = try turn.name(of: old.id)
        for facet in try turn.children(of: old.id, .facet) {
            let there = try self.facet(on: new.id, KnowledgeTurn.name(facet.row))
            for found in try database.rows("SELECT id FROM kb_places WHERE facet = ? AND gone_at IS NULL ORDER BY position, id", [.text(facet.id)]) {
                guard let id = found[0].text, let claim = try turn.row(.places, id)?["claim"]?.text else { continue }
                if try turn.place(of: claim, on: new.id) != nil { try turn.update(.places, id, ["gone_at": .text(turn.stamp)]) } else {
                    try turn.update(.places, id, ["facet": .text(there), "position": turn.last(in: there)])
                }
            }
            try turn.update(.nodes, facet.id, ["gone_at": .text(turn.stamp), "gone_to": .text(there)])
        }
        // 挂在它下面的几页、它的别的叫法、还缺的跟过去；它原来的名字也算一个叫法
        try turn.rehang(old.id, onto: new.id)
        try turn.follow(topic: old.id, into: new.id)
        try turn.call(new.id, name)
        try turn.update(.nodes, old.id, ["gone_at": .text(turn.stamp), "gone_to": .text(new.id)])
        wrote = true
        tell(new.id) { $0.changed.append("合并「\(name)」") }
    }

    private func facet(on page: String, _ name: String) throws -> String {
        try turn.child(of: page, .facet, named: name) ?? turn.grow(.facet, under: page, name: name, first: name == StudyDraft.basics)
    }

    // MARK: - 说法

    /// 新写的一条
    private func write(_ at: Int) throws {
        let one = draft.claims[at], spots = try placed(one)
        guard !spots.isEmpty else { return }
        let id = try insert(one, kind: one.opinion ? .opinion : .fact)
        claims[at] = id
        try cite(id, one, relation: .same)
        for spot in spots { try put(id, spot.spot, on: spot.page) }
        try mark(id)
        if let how = one.how, how != .unsure { try strike(id, one, how) }
        for spot in spots {
            tell(spot.page) { if let by = source.by { $0.lent.append("\(by) 补了" + KnowledgeTurn.brief(one.said.text)) } else { $0.added += 1 } }
        }
    }

    private func insert(_ one: StudyDraft.Claim, kind: Knowledge.Kind) throws -> String {
        let id = KnowledgeID.new(.claim), said = one.said
        func value(_ text: String?) -> SQLite.Value { text.map(SQLite.Value.text) ?? .null }
        try turn.insert(.claims, [
            "id": .text(id), "text": .text(said.text), "kind": .text(kind.rawValue),
            "mark": .text((kind == .opinion ? Knowledge.Mark.opinion : .single).rawValue),
            "why": .text(""), "checked": .text("[]"), "holds": value(said.holds), "since": value(said.since), "until": value(said.until),
            "dated": said.since == nil && said.until == nil ? .null : .text("happened"), "state": .text(one.how == .unsure ? "unsure" : "current"),
            "because": one.how == .unsure ? value(one.why.orNil) : .null, "whole": .integer(one.whole ? 1 : 0), "updated_at": .text(turn.stamp),
        ])
        wrote = true
        return id
    }

    /// 放得下的几处：草稿里的页号换成库里的号；页已经被用户删了的没有
    private func placed(_ one: StudyDraft.Claim) throws -> [(page: String, spot: StudyAnswer.Spot)] {
        try one.spots.compactMap { spot in
            guard let at = draft.page(spot.page), let id = pages[at], let home = try turn.home(of: id), home.kind == .topic else { return nil }
            return (home.id, spot)
        }
    }

    private func put(_ claim: String, _ spot: StudyAnswer.Spot, on page: String, at position: SQLite.Value? = nil) throws {
        func value(_ text: String) -> SQLite.Value { text.orNil.map(SQLite.Value.text) ?? .null }
        let facet = try facet(on: page, spot.section.orNil ?? StudyDraft.basics)
        // unused 写成空的：这一处不归「写正文」那条老路管
        let more: Row = ["short": value(spot.short), "event": value(spot.event), "unused": .text("")]
        try turn.put(claim, in: facet, label: spot.label.orNil, more: more.merging(position.map { ["position": $0] } ?? [:]) { $1 })
        try turn.update(.nodes, facet, ["updated_at": .text(turn.stamp)])
    }

    /// 动一条旧的
    private func move(_ at: Int) throws {
        let one = draft.claims[at]
        guard one.cited || one.how != nil else { return }
        let old = try turn.claim(one.said.id), mine = KnowledgeTable.mine(old.row["mine"]?.text)
        let homes = try turn.places(of: old.id).compactMap { place in try turn.topic(ofFacet: place.facet).map { (page: $0, place: place) } }
        if one.cited, try database.rows("SELECT 1 FROM kb_sources WHERE claim = ? AND item = ?", [.text(old.id), .integer(kept)]).isEmpty {
            let first = try voices(old.id).isEmpty
            try cite(old.id, one, relation: .same)
            try mark(old.id, again: first)
            try turn.update(.claims, old.id, ["updated_at": .text(turn.stamp)])
            wrote = true
            for home in homes { tell(home.page) { $0.same.append(KnowledgeTurn.brief(KnowledgeTurn.shown(old.row))) } }
        }
        guard let how = one.how, how != .same else { return }
        let brief = KnowledgeTurn.brief(KnowledgeTurn.shown(old.row))
        if mine["text"] != nil || mine["mark"] != nil { return try beside(old, one, homes, brief) }
        // 跟着改的写上为什么：这一份里没有一句直接说它
        let why = one.follows && !one.why.isEmpty ? "（\(KnowledgeWording.ended(one.why))）" : ""
        func say(_ page: String, _ text: String) { tell(page) { if one.follows { $0.followed.append("跟着" + text + why) } else { $0.changed.append(text) } } }
        switch how {
        case .same: break
        case .unsure:
            try turn.update(.claims, old.id, [
                "state": .text("unsure"), "because": .text(one.why), "turned_by": .integer(kept), "updated_at": .text(turn.stamp),
            ])
            for home in homes { say(home.page, one.follows ? "标为说不准：\(brief)" : "\(brief)现在说不准") }
        case .ended, .wrong:
            try strike(old.id, one, how)
            for home in homes { say(home.page, "划掉\(brief)" + (how == .wrong ? "：有误" : "")) }
        case .changed:
            guard let code = one.became, let next = draft.claim(code) else { return }
            let new = try replace(old, with: next, homes, one.why)
            claims[next] = new
            try strike(old.id, one, how)
            for spot in draft.claims[next].spots {
                guard let home = homes.first(where: { $0.page == draft.page(spot.page).flatMap { pages[$0] } }) else { continue }
                let label = spot.label.orNil ?? home.place.row["label"]?.text
                let text = spot.short.orNil ?? KnowledgeWording.head(of: draft.claims[next].said.text)
                say(home.page, "改了\(label.map { "「\($0)」" } ?? brief)：\(text)")
            }
        }
        try turn.stale(citing: old.id)
        wrote = true
    }

    private typealias Home = (page: String, place: KnowledgeTurn.Place)

    /// 用户自己定过的一句，照他的留着，只在旁边记下有了新的说法、为什么；改成的那一句挨着它另放一条
    private func beside(_ old: (id: String, row: Row), _ one: StudyDraft.Claim, _ homes: [Home], _ brief: String) throws {
        var values: Row = ["because": .text(one.why), "became": .null, "turned_by": .integer(kept), "updated_at": .text(turn.stamp)]
        if !one.follows, let next = one.became.flatMap(draft.claim), claims[next] == nil {
            let new = try replace(old, with: next, homes, one.why, beside: true)
            (claims[next], values["became"]) = (new, .text(new))
        }
        try turn.update(.claims, old.id, values)
        wrote = true
        for home in homes { tell(home.page) { $0.changed.append(brief + "有了新的说法") } }
    }

    /// 改成的那一条：原来在哪几页、哪一节、叫什么小名字都照旧（它另写了的照它的）；这一份的出处在头一个，旧的几处跟在后面。
    /// beside：旧的那句还在，它的出处不抄过来
    private func replace(_ old: (id: String, row: Row), with at: Int, _ homes: [Home], _ why: String, beside: Bool = false) throws -> String {
        let one = draft.claims[at], kind = old.row["kind"]?.text.flatMap(Knowledge.Kind.init(rawValue:)) ?? .fact
        let id = try insert(one, kind: kind)
        // 跟着改的，这一份说的是它靠着的那件事，没直接说它
        if one.cited { try cite(id, one, relation: one.follows ? .adds : .same) }
        for row in try beside ? [] : database.rows("SELECT id FROM kb_sources WHERE claim = ? ORDER BY position, id", [.text(old.id)]) {
            guard var source = try row[0].text.flatMap({ try turn.row(.sources, $0) }) else { continue }
            (source["id"], source["claim"], source["saying"]) = (.text(KnowledgeID.new(.source)), .text(id), .null)
            source["relation"] = .text(Knowledge.Relation.adds.rawValue)
            source["at"] = .text(turn.stamp)
            source["position"] = try turn.next(.sources, "claim", id)
            try turn.insert(.sources, source)
        }
        let spots = try placed(one)
        for home in homes {
            var spot = spots.first { $0.page == home.page }?.spot ?? .init(page: "")
            if spot.label.isEmpty { spot.label = home.place.row["label"]?.text ?? "" }
            if spot.section.isEmpty { spot.section = try turn.name(of: home.place.facet) }
            // 还在原来那一节的，坐它原来的位置
            let stays = try turn.name(of: home.place.facet) == spot.section
            try put(id, spot, on: home.page, at: stays ? home.place.row["position"] : nil)
        }
        for spot in spots where !homes.contains(where: { $0.page == spot.page }) { try put(id, spot.spot, on: spot.page) }
        try mark(id, because: why)
        return id
    }

    /// 不算数了的一条：写到哪天为止、为什么、换成了哪一条
    private func strike(_ id: String, _ one: StudyDraft.Claim, _ how: StudyAnswer.How) throws {
        let state = how == .changed ? "changed" : how == .wrong ? "wrong" : "ended"
        var values: Row = ["state": .text(state), "because": .text(one.why), "updated_at": .text(turn.stamp),
                           "became": one.became.flatMap(draft.claim).flatMap { claims[$0] }.map(SQLite.Value.text) ?? .null, "turned_by": .integer(kept)]
        if how != .wrong { try close(id, on: one.from.orNil, &values) }
        try turn.update(.claims, id, values)
        // 不算数了，就不等着写进正文了
        for place in try turn.places(of: id) where place.row["unused"] ?? .null == .null { try turn.update(.places, place.id, ["unused": .text("")]) }
    }

    /// 到哪天为止。就是开始那天的不写；还没到日子就作废了的打算，原定的那天不要了：它从来没有开始过
    private func close(_ id: String, on day: String?, _ values: inout Row) throws {
        let since = try turn.claim(id).row["since"]?.text
        guard StudyWords.order(since, day ?? source.day ?? source.saved) != .orderedDescending else {
            (values["since"], values["until"]) = (.null, day.map(SQLite.Value.text) ?? .null)
            return
        }
        guard let day else { return }
        let isSame = StudyWords.order(since, day) == .orderedSame && day.count <= (since?.count ?? 0)
        values["until"] = isSame ? .null : .text(day)
    }

    // MARK: - 出处

    /// 这一份也这么说：谁说的、原话、哪天
    private func cite(_ claim: String, _ one: StudyDraft.Claim, relation: Knowledge.Relation) throws {
        // 旧的那条，「谁说的」写的是以前那几个人；这一份是谁说的另记着
        let who = one.isNew ? one.said.who.first ?? "" : one.heard, relayed = !Speaker.isAuthor(who, source.author, byline: source.byline)
        let speaker = relayed ? people[PageNames.key(who)] ?? people[Speaker.key(who)] : people[PageNames.key(source.author)]
        try turn.insert(.sources, [
            "id": .text(KnowledgeID.new(.source)), "claim": .text(claim), "item": .integer(kept), "position": try turn.next(.sources, "claim", claim),
            "text": .text(one.isNew && !one.follows ? one.said.text : one.quote?.text ?? one.said.text),
            "quotes": try KnowledgeStore.json(one.quote.map { [$0] } ?? []),
            "origin": .text((relayed ? Knowledge.Origin.relayed : .author).rawValue), "who": relayed ? .text(who) : .null,
            "speaker": speaker.map(SQLite.Value.text) ?? .null, "day": source.day.map(SQLite.Value.text) ?? .null, "relation": .text(relation.rawValue),
            "at": .text(turn.stamp),
        ])
    }

    /// 直接说了这一句的一个人
    private struct Voice {
        /// 凭什么认他：他那一页的号、名字、账号，有一样对得上就是同一个人。没写是谁的，空着
        var keys: Set<String>
        var name: String

        var isKnown: Bool { !keys.isEmpty }
    }

    /// 直接说了这一句的几个人，不重复。照源头算：几份转述的是同一个人，还是一个
    private func voices(_ claim: String) throws -> [Voice] {
        try database.rows(KnowledgeStore.voicesOfClaim, [.text(claim)]).reduce(into: []) { found, row in
            let name = Speaker.name(row[1].text ?? "")
            guard !Speaker.isUnknown(name) else { return found.append(.init(keys: [], name: name)) }
            // 一格里写了几个人的，拆开认
            let calls = ([name, row[2].text ?? ""] + name.split(separator: "、").map(String.init)).map(Speaker.key).filter { !$0.isEmpty }
            var one = Voice(keys: Set(calls + calls.compactMap { people[$0] } + [row[0].text].compactMap { $0 }), name: name)
            let same = found.indices.filter { !found[$0].keys.isDisjoint(with: one.keys) }
            guard let first = same.first else { return found.append(one) }
            for index in same { one.keys.formUnion(found[index].keys) }
            found[first].keys = one.keys
            for index in same.dropFirst().reversed() { found.remove(at: index) }
        }
    }

    /// 标记：看法是观点；两个认得出名字、又不是同一个人的都这么说，已证实；别的单一来源。有争议、有误、用户自己标的不动。
    /// 一处直接这么说的都没有，是照 because 推出来的，写明；后来头一回有人直接说了（again），理由重写
    private func mark(_ claim: String, because: String = "", again: Bool = false) throws {
        let row = try turn.claim(claim).row
        guard KnowledgeTable.mine(row["mine"]?.text)["mark"] == nil, let old = row["mark"]?.text.flatMap(Knowledge.Mark.init(rawValue:)),
              old == .single || old == .opinion else { return }
        let voices = try voices(claim), known = voices.filter(\.isKnown), unsaid = row["why"]?.text?.isEmpty != false || again
        if voices.isEmpty {
            if unsaid { try turn.update(.claims, claim, ["why": .text(KnowledgeWording.derived(because))]) }
        } else if old == .opinion {
            guard unsaid, let first = voices.first else { return }
            let relayed = first.name != source.author && !first.name.isEmpty
            let why = KnowledgeWording.opinion(of: source.author, relayed: relayed, who: relayed && first.isKnown ? first.name : nil)
            try turn.update(.claims, claim, ["why": .text(why)])
        } else if known.count > 1 {
            try turn.update(.claims, claim, ["mark": .text(Knowledge.Mark.confirmed.rawValue), "why": .text(KnowledgeWording.agreed(known.map(\.name)))])
        } else {
            let name = known.first?.name, why = KnowledgeWording.alone(name, hazy: voices.count > max(known.count, 1))
            // 写着的是上面这几种的，跟着换；AI 写的理由不动
            let own = [nil, name].flatMap { one in [true, false].map { KnowledgeWording.alone(one, hazy: $0) } }
            if unsaid || own.contains(row["why"]?.text ?? "") { try turn.update(.claims, claim, ["why": .text(why)]) }
        }
    }

    // MARK: - 更新记录

    private func tell(_ page: String, _ change: (inout Told) -> Void) {
        if said[page] == nil { order.append(page) }
        change(&said[page, default: .init()])
    }

    /// 一页一句：这一份直接改了的几页在前，跟着改的其次，只多了几句的在后
    private func tell() throws {
        func rank(_ page: String) -> Int { said[page]!.changed.isEmpty ? said[page]!.followed.isEmpty ? 2 : 1 : 0 }
        let pages = (0...2).flatMap { wanted in order.filter { rank($0) == wanted } }
        for page in pages {
            guard let one = said[page] else { continue }
            if one.fresh { try turn.did(page, .newTopic, one.added > 0 ? "新建这一页，\(one.added) 句" : "新建这一页") }
            for text in one.changed + one.followed { try turn.did(page, .correct, text) }
            for text in one.lent { try turn.did(page, .add, text) }
            if !one.fresh, one.added > 0 { try turn.did(page, .add, "新增 \(one.added) 句") }
            if !one.same.isEmpty { try turn.did(page, .support, one.same.count == 1 ? one.same[0] + "又有一处这么说" : "\(one.same.count) 句又有一处这么说") }
            if one.laidOut { try turn.did(page, .edit, KnowledgeTurn.laidOut) }
        }
    }
}

extension KnowledgeStore {
    /// 一条说法是谁直接说的（补充的、相反的不算）：认到了页的给页的号，转述的给他转的那一位，别的给作者和他的账号
    static let voicesOfClaim = """
        SELECT o.speaker, CASE WHEN o.origin = 'relayed' THEN COALESCE(o.who, k.author) ELSE COALESCE(NULLIF(p.author_name, ''), i.author_handle, k.author) END,
          CASE WHEN o.origin = 'relayed' THEN NULL ELSE i.author_handle END
        FROM kb_sources o JOIN kb_items k ON k.id = o.item LEFT JOIN items i ON i.id = k.item_id LEFT JOIN item_previews p ON p.item_id = i.id
        WHERE o.claim = ? AND o.relation = 'same' ORDER BY o.position, o.id
        """
}
