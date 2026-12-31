import Foundation

/// 读一份收藏时手上那份草稿（知识库第 15 张）：给 AI 看过的旧页、旧说法，和它要新写、要动的，都先记在这里，几问都问完了一回写进库（KnowledgeStore+Study）。
/// 真的号太长，AI 容易抄错：给它看的是临时编的，页 t1、t2，说法 c1、c2。它自己起的号（新1、a1）收下以后也接着编，下一问就指得着。
struct StudyDraft: Sendable {
    typealias Past = KnowledgeStore.PastClaim
    typealias Spot = StudyAnswer.Spot

    struct Page: Sendable {
        /// 库里的号；这次新开的没有
        var id: String?
        var name: String
        /// 别的叫法；added 是这次添的几个
        var aliases: [String] = []
        var added: [String] = []
        var what = ""
        /// 库里的那一页，「是什么」这次换了
        var retold = false
        /// 归在哪下面：编的号，或者几个字
        var under = ""
        /// 可能和哪一页是同一样（编的号）
        var maybe = ""
        /// 并进了哪一页（编的号）
        var into: String?
        /// 凭什么说是同一样、可能是同一样
        var why = ""
        /// 没给它看的还有几条；一条都没给的（只露了个名字）是 nil
        var left: Int?
    }

    struct Claim: Sendable {
        /// 字、条件、日子、谁说的和库里的号；这次新写的，号是空的
        var said: Past
        /// 放在哪几页（编的号）
        var spots: [Spot]
        var opinion = false
        var whole = false
        /// 这一份也说了它，原话是哪一句（整份留着的可以没有）
        var cited = false
        var quote: KeptQuote?
        /// 旧的那条，这一份里是谁说的；空的是写这份的人自己
        var heard = ""
        /// 这次怎么动它的、为什么、从哪天起、换成了哪一条（编的号）
        var how: StudyAnswer.How?
        var why = ""
        var from = ""
        var became: String?
        /// 从哪一条改成的（编的号）
        var was: String?
        /// 这一份没直接说到它，是跟着别的一条变的
        var follows = false

        var isNew: Bool { said.id.isEmpty }
        /// 旧的，这一份又说了一遍（或者写明照旧）：后面那几问没有原文，不许再动它
        var isKept: Bool { !isNew && cited && how == nil }
        /// 还算数的、说不准的
        var isLive: Bool { how == nil || how == .unsure }
    }

    private(set) var pages: [Page] = []
    private(set) var claims: [Claim] = []

    /// 没写放在哪一节的，叫这个
    static let basics = "基本情况"

    // MARK: - 号

    static func pageCode(_ index: Int) -> String { "t\(index + 1)" }
    static func claimCode(_ index: Int) -> String { "c\(index + 1)" }

    /// AI 写回来的号收拾一下：「[T3]」是 t3
    static func bare(_ code: String) -> String {
        let code = code.trimmingCharacters(in: CharacterSet(charactersIn: "[]［］【】（）() \u{3000}"))
        return code.contains(/^[TC]\d+$/) ? code.lowercased() : code
    }

    private static func index(_ code: String, _ letter: Character, _ count: Int) -> Int? {
        guard code.first == letter, let number = Int(code.dropFirst()), (1...max(count, 1)).contains(number), count > 0 else { return nil }
        return number - 1
    }

    /// 哪一页；并掉了的跟过去
    func page(_ code: String) -> Int? {
        var at = Self.index(Self.bare(code), "t", pages.count)
        for _ in 0..<50 { if let there = at.flatMap({ pages[$0].into }) { at = Self.index(there, "t", pages.count) } else { break } }
        return at
    }

    func claim(_ code: String) -> Int? { Self.index(Self.bare(code), "c", claims.count) }

    /// 给它看过的旧说法（库里的号）
    var shown: Set<String> { Set(claims.lazy.map(\.said.id).filter { !$0.isEmpty }) }
    /// 整页给它看过的旧页（库里的号）
    var opened: Set<String> { Set(pages.lazy.filter { $0.left != nil }.compactMap(\.id)) }

    /// 不算数了、换掉了的旧说法（第几条）：靠着它们的要跟着看一遍。用户自己定过的不会真动，不算
    var struck: [Int] { claims.indices.filter { !claims[$0].isNew && !claims[$0].isLive && !claims[$0].said.own } }

    /// 这回写过、动过的几页（第几页）：新开的，和有新写的、动过的说法的
    var busy: [Int] {
        let moved = Set(claims.filter { $0.isNew || $0.how != nil || $0.cited }.flatMap(\.spots).compactMap { page($0.page) })
        return pages.indices.filter { pages[$0].into == nil && (pages[$0].id == nil || moved.contains($0)) }
    }

    // MARK: - 拿旧的给它看

    /// 几页旧的。回各是第几页
    @discardableResult
    mutating func show(_ found: [KnowledgeStore.PastPage]) -> [Int] {
        found.map { one in
            let at = known(page: one.id, one.name)
            if pages[at].left == nil {
                for name in one.aliases where !pages[at].aliases.contains(name) { pages[at].aliases.append(name) }
                if pages[at].what.isEmpty { pages[at].what = one.what ?? "" }
            }
            pages[at].left = one.left
            for claim in one.claims { put(claim, on: at, in: one.shelf[claim.id] ?? "") }
            return at
        }
    }

    /// 几条旧的，不带整页；names 是它们在的那几页（库里的号）叫什么。回各是第几条
    @discardableResult
    mutating func show(_ found: [Past], names: [String: String]) -> [Int] {
        found.map { one in
            for page in one.pages { if let name = names[page] { put(one, on: known(page: page, name), in: "") } }
            return claims.firstIndex { $0.said.id == one.id } ?? {
                claims.append(.init(said: one, spots: []))
                return claims.count - 1
            }()
        }
    }

    private mutating func known(page id: String, _ name: String) -> Int {
        if let at = pages.firstIndex(where: { $0.id == id }) { return page(Self.pageCode(at)) ?? at }
        pages.append(.init(id: id, name: name))
        return pages.count - 1
    }

    private mutating func put(_ claim: Past, on page: Int, in section: String) {
        let at = claims.firstIndex { $0.said.id == claim.id } ?? {
            claims.append(.init(said: claim, spots: []))
            return claims.count - 1
        }()
        let code = Self.pageCode(page)
        if let spot = claims[at].spots.firstIndex(where: { $0.page == code }) {
            if claims[at].spots[spot].section.isEmpty { claims[at].spots[spot].section = section }
        } else {
            claims[at].spots.append(.init(page: code, section: section))
        }
    }

    // MARK: - 写给它看

    /// 一页：名字、是什么，下面照节列着还算数的几条
    func text(ofPage at: Int, most: Int = .max) -> String {
        let page = pages[at], code = Self.pageCode(at)
        let aliases = page.aliases.map { SettleText.line($0) }.joined(separator: "、")
        var lines = ["## \(SettleText.line(page.name)) [\(code)]" + (aliases.isEmpty ? "" : "　又叫：" + aliases)]
        if !page.what.isEmpty { lines.append("是什么：" + SettleText.line(page.what)) }
        if let maybe = self.page(page.maybe), maybe != at { lines.append("可能和 \(Self.pageCode(maybe)) 是同一样") }
        var sections: [(name: String, lines: [String])] = [], count = 0
        for index in claims.indices where claims[index].isLive {
            guard let spot = claims[index].spots.first(where: { $0.page == code }) else { continue }
            count += 1
            guard count <= most else { continue }
            let name = spot.section.isEmpty ? Self.basics : spot.section
            if !sections.contains(where: { $0.name == name }) { sections.append((name, [])) }
            if let there = sections.firstIndex(where: { $0.name == name }) { sections[there].lines.append(line(index)) }
        }
        for section in sections { lines += ["节：" + SettleText.line(section.name)] + section.lines }
        let left = (page.left ?? 0) + max(0, count - most)
        if left > 0 { lines.append("（还有 \(left) 条没列出来）") }
        return lines.joined(separator: "\n")
    }

    /// 名（别的叫法）：是什么
    func title(ofPage at: Int) -> String {
        let page = pages[at], names = page.aliases.isEmpty ? "" : "（" + page.aliases.joined(separator: "、") + "）"
        return SettleText.line(page.name + names + (page.what.isEmpty ? "" : "：" + page.what))
    }

    func line(_ at: Int) -> String { Self.claimCode(at) + " " + SettleText.line(claims[at].said.line) }

    /// 一条单独列的旧说法，后面写着它在哪几页
    func placedLine(_ at: Int) -> String {
        let pages = claims[at].spots.compactMap { page($0.page) }.map { "\(SettleText.line(self.pages[$0].name)) \(Self.pageCode($0))" }
        return line(at) + (pages.isEmpty ? "" : "　在：" + pages.joined(separator: "、"))
    }

    /// 刚变的一条：原来怎么说、现在怎样
    func turnedLine(_ at: Int) -> String {
        let one = claims[at], now = one.became.flatMap(claim).map { "，" + line($0) } ?? ""
        let notes = [one.why.orNil, one.from.orNil.map { $0 + " 起" }].compactMap { $0.map { SettleText.line($0) } }
        return "- \(Self.claimCode(at)) 原来：\(SettleText.line(one.said.line))\n  现在：\(one.how?.rawValue ?? "")\(now)"
            + (notes.isEmpty ? "" : "（" + notes.joined(separator: "；") + "）")
    }

    // MARK: - 收下它交回来的

    struct Taken: Sendable {
        var pages: [Int] = []
        var claims: [Int] = []
    }

    /// answer 是核对过的（StudyCheck）；saved 是这份哪天存的；follows 是跟着别的一条改的那一问。回新开了哪几页、新写了哪几条
    @discardableResult
    mutating func take(_ answer: StudyAnswer, _ finder: QuoteFinder, saved: String, follows: Bool = false) -> Taken {
        var taken = Taken(), ids: [String: String] = [:]
        for thing in answer.things {
            pages.append(.init(name: thing.name, aliases: thing.aliases, added: thing.aliases, what: thing.what, left: 0))
            taken.pages.append(pages.count - 1)
            ids[thing.id] = Self.pageCode(pages.count - 1)
        }
        func code(_ asked: String) -> String { ids[asked] ?? ids[Self.bare(asked)] ?? Self.bare(asked) }
        for (thing, at) in zip(answer.things, taken.pages) {
            if let under = page(code(thing.under)) { pages[at].under = under == at ? "" : Self.pageCode(under) } else { pages[at].under = thing.under }
            if let maybe = page(code(thing.maybe)), maybe != at { (pages[at].maybe, pages[at].why) = (Self.pageCode(maybe), thing.why) }
        }
        for more in answer.aliases { if let at = page(code(more.id)) { more.aliases.forEach { add(alias: $0, to: at) } } }
        for one in answer.claims {
            let said = Past(id: "", text: one.text, holds: one.holds.orNil, since: one.since.orNil, until: one.until.orNil,
                            who: one.who.isEmpty ? [] : [one.who], saved: saved)
            claims.append(.init(said: said, spots: placed(one.spots, code), opinion: one.opinion, whole: one.whole, cited: true, quote: finder.kept(one.quote)))
            taken.claims.append(claims.count - 1)
            if !one.id.isEmpty { ids[one.id] = Self.claimCode(claims.count - 1) }
        }
        for one in answer.turned {
            guard let at = claim(code(one.id)) else { continue }
            if follows { claims[at].follows = true }
            if let new = turn(at, one, finder, saved, code) { taken.claims.append(new) }
        }
        for head in answer.heads { if let at = page(code(head.id)) { (pages[at].what, pages[at].retold) = (head.what, true) } }
        for join in answer.joins { if let keep = page(code(join.keep)), let gone = page(code(join.gone)) { merge(gone, into: keep, join.why) } }
        return taken
    }

    /// 一页上只放一处
    private func placed(_ spots: [Spot], _ code: (String) -> String) -> [Spot] {
        spots.reduce(into: []) { found, spot in
            guard let at = page(code(spot.page)) else { return }
            var spot = spot
            spot.page = Self.pageCode(at)
            if !found.contains(where: { $0.page == spot.page }) { found.append(spot) }
        }
    }

    private mutating func add(alias name: String, to at: Int, new: Bool = true) {
        let key = PageNames.key(name)
        guard !([pages[at].name] + pages[at].aliases).contains(where: { PageNames.key($0) == key }) else { return }
        pages[at].aliases.append(name)
        if new { pages[at].added.append(name) }
    }

    /// 动一条。改成的另写一条，回它是第几条；这次刚写的那条就地改，不留旧的
    private mutating func turn(_ at: Int, _ one: StudyAnswer.Turned, _ finder: QuoteFinder, _ saved: String, _ code: (String) -> String) -> Int? {
        guard claims[at].isLive, let how = one.how else { return nil }
        let follows = claims[at].follows
        var by = claim(code(one.by))
        // 跟着改的，凭的是刚变的那一条：它换成了新的，这一份的原话就在新的那条上
        if follows { by = by.map { claims[$0].became.flatMap(claim) ?? $0 } }
        let quote = finder.kept(one.quote) ?? by.flatMap { claims[$0].quote }
        switch how {
        case .same:
            claims[at].cited = true
            claims[at].quote = claims[at].quote ?? quote
            if claims[at].heard.isEmpty { claims[at].heard = one.who }
        case .unsure:
            (claims[at].how, claims[at].why, claims[at].said.unsure) = (.unsure, one.why, true)
        case .ended, .wrong:
            (claims[at].how, claims[at].why, claims[at].from) = (how, one.why, one.from)
            claims[at].became = follows ? nil : by.flatMap { $0 == at ? nil : Self.claimCode($0) }
        case .changed:
            let wanted = placed(one.spots, code)
            var spots = claims[at].spots.map { old in
                guard var new = wanted.first(where: { $0.page == old.page }) else { return Spot(page: old.page, section: old.section) }
                if new.section.isEmpty { new.section = old.section }
                return new
            }
            spots += wanted.filter { one in !spots.contains { $0.page == one.page } }
            // 旧的那句是谁说的，和改过以后的不相干：凭这次哪一条改的，就是那一条的人；它自己写了的照它；都没写的就是这一份的作者
            let who = by.map { claims[$0].said.who } ?? [one.who].filter { !$0.isEmpty }
            var said = Past(id: "", text: one.text, holds: one.holds.orNil, since: one.from.orNil, who: who, saved: saved)
            if one.sameDays { (said.since, said.until, said.dated) = (claims[at].said.since, claims[at].said.until, claims[at].said.dated) }
            guard !claims[at].isNew else {
                if said.since == nil { said.since = claims[at].said.since }
                if said.who.isEmpty { said.who = claims[at].said.who }
                (claims[at].said, claims[at].spots) = (said, spots)
                return nil
            }
            claims.append(.init(said: said, spots: spots, cited: quote != nil, quote: quote, was: Self.claimCode(at), follows: follows))
            (claims[at].how, claims[at].why, claims[at].from, claims[at].became) = (.changed, one.why, one.from, Self.claimCode(claims.count - 1))
            return claims.count - 1
        }
        return nil
    }

    /// 两页是同一样：留库里的那一页，别的叫法、放在那一页的几条跟过去
    private mutating func merge(_ from: Int, into to: Int, _ why: String) {
        guard from != to else { return }
        let (gone, keep) = pages[from].id != nil && pages[to].id == nil ? (to, from) : (from, to)
        let old = Self.pageCode(gone), new = Self.pageCode(keep)
        (pages[gone].into, pages[gone].why) = (new, why)
        // 两页都是库里的，别的叫法由写进库的那一步搬过去
        for name in [pages[gone].name] + pages[gone].aliases { add(alias: name, to: keep, new: pages[gone].id == nil) }
        if pages[keep].what.isEmpty { pages[keep].what = pages[gone].what }
        for at in claims.indices {
            guard let spot = claims[at].spots.firstIndex(where: { $0.page == old }) else { continue }
            if claims[at].spots.contains(where: { $0.page == new }) { claims[at].spots.remove(at: spot) } else { claims[at].spots[spot].page = new }
        }
        for at in pages.indices {
            if pages[at].under == old { pages[at].under = at == keep ? "" : new }
            if pages[at].maybe == old { pages[at].maybe = at == keep ? "" : new }
        }
    }
}

extension String {
    var orNil: String? { isEmpty ? nil : self }
}
