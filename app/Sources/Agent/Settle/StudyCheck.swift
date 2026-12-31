import Foundation

/// 核对 AI 读一份收藏交回来的那份（知识库第 15 张）。kept 是收得下的：不对的几样拿掉了，重名的在名字后面补了括号；
/// troubles 是哪里不对，写给它看，让它再交一回；dropped 是拿掉了哪几条，两回都不对时记下来给人看。
struct StudyCheck {
    enum Round: Sendable, Equatable {
        /// 头一遍：读全文
        case read
        /// 再看一眼：只看旧的要不要动，全文没给它看，不要原话
        case glance
        /// 旧的变了，靠着它的跟着改（第 20 张）：只许动列出来的几条（草稿里第几条），只许改这几页的页头
        case follow(claims: Set<Int>, pages: Set<Int>)

        var hows: [StudyAnswer.How] {
            switch self {
            case .read: StudyAnswer.How.allCases
            case .glance: [.ended, .changed, .wrong, .unsure]
            case .follow: [.ended, .changed, .unsure]
            }
        }
    }

    /// 新开的一样，和已经有的一页重名
    struct Clash {
        /// 新开的那一样编成了几号
        var thing: String
        var name: String
        /// 库里的号；这次先前几问里开的、已经给它看过的，编的号在 code
        var page: String?
        var code: String?
    }

    private(set) var kept = StudyAnswer()
    private(set) var troubles: [String] = []
    /// 不对的是哪几条：退回去只要这几条（StudyPatch）
    private(set) var rows: Set<StudyAnswer.Row> = []
    private(set) var dropped: [String] = []
    private(set) var clashes: [Clash] = []

    private let draft: StudyDraft
    private let finder: QuoteFinder
    /// 库里的名字和别的叫法（PageNames.key）→ 哪几页
    private let names: [String: [String]]
    private let round: Round
    /// 这一份叫什么：说话的人写成它的，就是没写
    private let title: String
    /// 这一份里它自己编的号：新开的几样、新写的几条
    private var things: Set<String> = []
    private var fresh: Set<String> = []

    init(_ answer: StudyAnswer, draft: StudyDraft, finder: QuoteFinder, names: [String: [String]], round: Round, title: String = "") {
        (self.draft, self.finder, self.names, self.round, self.title) = (draft, finder, names, round, title)
        if round == .read {
            things = Set(answer.things.map(\.id).filter { !$0.isEmpty })
            for one in answer.things { if let one = thing(one) { kept.things.append(one) } }
            things = Set(kept.things.map(\.id))
            name()
            kept.aliases = answer.aliases.compactMap { more($0) }
            kept.claims = answer.claims.compactMap { said($0) }
            fresh = Set(kept.claims.map(\.id))
        }
        if case .follow(_, let pages) = round { kept.heads = answer.heads.filter { head($0, pages) } } else {
            kept.joins = answer.joins.compactMap { join($0) }
        }
        kept.turned = answer.turned.compactMap { turned($0) }
        var seen: Set<Int> = []
        kept.turned.removeAll { one in draft.claim(one.id).map { !seen.insert($0).inserted } ?? true }
    }

    private mutating func wrong(_ row: StudyAnswer.Row, _ trouble: String) {
        rows.insert(row)
        troubles.append(trouble)
    }

    // MARK: - 东西

    private mutating func thing(_ one: StudyAnswer.Thing) -> StudyAnswer.Thing? {
        guard !one.id.isEmpty, !one.name.isEmpty else {
            wrong(one.row, "「东西」里有一样没写编号或者名字")
            return nil
        }
        guard !kept.things.contains(where: { $0.id == one.id }) else {
            wrong(one.row, "「东西」里有两样都编成了 \(one.id)")
            return nil
        }
        var one = one, seen = [PageNames.key(one.name)]
        one.aliases = one.aliases.filter { name in
            let key = PageNames.key(name)
            guard !key.isEmpty, !seen.contains(key) else { return false }
            seen.append(key)
            return true
        }
        // 写着像个编号、其实没有这个编号的，当没写
        if StudyDraft.bare(one.under).contains(/^(t|新)\d+$/), !isPage(one.under) || one.under == one.id { one.under = "" }
        if !isPage(one.maybe) || one.maybe == one.id { one.maybe = "" }
        return one
    }

    /// 名字、别的叫法和已经有的一页一样：退回去再认；还是这么写的，名字后面补上括号，别的叫法不要了
    private mutating func name() {
        var taken: [String: String] = [:]
        for (at, page) in draft.pages.enumerated() where page.into == nil {
            for name in [page.name] + page.aliases { taken[PageNames.key(name)] = StudyDraft.pageCode(at) }
        }
        var mine: Set<String> = []
        for index in kept.things.indices {
            let one = kept.things[index]
            func clash(_ name: String) -> Clash? {
                let key = PageNames.key(name)
                if let code = taken[key] { return .init(thing: one.id, name: name, code: code) }
                return names[key]?.first.map { .init(thing: one.id, name: name, page: $0) }
            }
            for name in one.aliases { if let found = clash(name) { clashes.append(found) } }
            kept.things[index].aliases.removeAll { clash($0) != nil || mine.contains(PageNames.key($0)) }
            if let found = clash(one.name) {
                clashes.append(found)
            } else if mine.contains(PageNames.key(one.name)) {
                wrong(one.row, "这次新开的两样都叫「\(one.name)」。是同一样就只开一样；不是，名字后面用括号写清是哪一个")
            } else {
                mine.formUnion(([one.name] + kept.things[index].aliases).map(PageNames.key))
                continue
            }
            kept.things[index].name = bracketed(one) { taken[$0] == nil && names[$0] == nil && !mine.contains($0) }
            mine.insert(PageNames.key(kept.things[index].name))
        }
    }

    /// 名字后面用括号写清是哪一个：它归在谁下面，没有就取「是什么」开头几个字，都不行编个数
    private func bracketed(_ one: StudyAnswer.Thing, _ free: (String) -> Bool) -> String {
        let above = draft.page(one.under).map { draft.pages[$0].name } ?? kept.things.first { $0.id == one.under }?.name ?? one.under
        let what = one.what.prefix { !"，。；：、,;:（(".contains($0) }
        let tries = [above, String(what)].filter { !$0.isEmpty && $0 != one.name }.map { String($0.prefix(12)) } + (2...99).map(String.init)
        return tries.lazy.map { "\(one.name)（\($0)）" }.first { free(PageNames.key($0)) } ?? one.name
    }

    private mutating func more(_ one: StudyAnswer.More) -> StudyAnswer.More? {
        guard isPage(one.id) else {
            wrong(one.row, "「补别名」里的 \(one.id) 没有这个编号")
            return nil
        }
        var one = one
        let own = draft.page(one.id).flatMap { draft.pages[$0].id }
        // 和别的一页重名的不添：添上了，以后提到它就分不出说的是哪一页
        one.aliases.removeAll { name in
            let key = PageNames.key(name)
            return key.isEmpty || names[key]?.contains { $0 != own } == true || kept.things.contains { $0.id != one.id && PageNames.key($0.name) == key }
        }
        return one.aliases.isEmpty ? nil : one
    }

    private mutating func join(_ one: StudyAnswer.Join) -> StudyAnswer.Join? {
        guard isPage(one.keep), isPage(one.gone) else {
            wrong(one.row, "「合并」里的 \(isPage(one.keep) ? one.gone : one.keep) 没有这个编号")
            return nil
        }
        return one.keep == one.gone ? nil : one
    }

    private func isPage(_ code: String) -> Bool { things.contains(code) || draft.page(code) != nil }

    // MARK: - 说法

    private mutating func said(_ one: StudyAnswer.Said) -> StudyAnswer.Said? {
        let what = one.id.isEmpty ? "说法「\(KnowledgeWording.head(of: one.text))」" : "说法 \(one.id) "
        guard !one.text.isEmpty else {
            wrong(one.row, "\(what)没写内容")
            return nil
        }
        if !one.whole, finder.kept(one.quote) == nil {
            wrong(one.row, "\(what)的原话在这份里找不到，要一字不差地抄这份里连着的一小段")
            dropped.append(Self.lost(one.text, one.quote.isEmpty ? "没有原话" : "原话在原文中找不到"))
            return nil
        }
        var one = one
        for spot in one.spots where !isPage(spot.page) { wrong(one.row, "\(what)放的页 \(spot.page) 没有这个编号") }
        one.spots = one.spots.filter { isPage($0.page) }.map { tidy($0, basics: true) }
        guard !one.spots.isEmpty else {
            wrong(one.row, "\(what)没写放在哪一页")
            dropped.append(Self.lost(one.text, "没有写放在哪一页"))
            return nil
        }
        (one.since, one.until) = (Self.day(one.since), Self.day(one.until))
        if StudyWords.order(one.since, one.until) == .orderedDescending {
            wrong(one.row, "\(what)的「到」\(one.until) 早于「从」\(one.since)")
            one.until = ""
        }
        (one.holds, one.who) = (StudyWords.condition(one.holds), speaker(one.who))
        callNames(one.row, what, [one.text] + one.spots.map(\.short))
        return one
    }

    /// 拿「作者」「我」当说话的人的：退回去换成名字。换不成的照收
    private mutating func callNames(_ row: StudyAnswer.Row, _ what: String, _ texts: [String]) {
        guard round == .read, let found = texts.lazy.compactMap(Speaker.faceless).first else { return }
        wrong(row, "\(what)写着「\(found)」，离开这一份就看不出是谁：换成名字，原文没写是谁的，写「没写是谁」")
    }

    private static func lost(_ text: String, _ why: String) -> String { "「\(KnowledgeWording.head(of: text))」：\(why)" }

    // MARK: - 动旧的

    private mutating func turned(_ one: StudyAnswer.Turned) -> StudyAnswer.Turned? {
        guard let at = draft.claim(one.id), draft.claims[at].isLive, isListed(at) else {
            wrong(one.row, "「动旧的」里的 \(one.id) 不在给你的那几条里")
            return nil
        }
        guard let how = one.how, round.hows.contains(how) else {
            if one.how != .same { wrong(one.row, "动 \(one.id) 的「怎样」只能是：\(round.hows.map(\.rawValue).joined(separator: "、"))") }
            return nil
        }
        guard round == .read || !draft.claims[at].isKept else {
            dropped.append(Self.lost(draft.claims[at].said.text, "这一份刚说过它照旧，后面又要动"))
            return nil
        }
        if case .follow = round, let why = loose(one, how, draft.claims[at]) {
            dropped.append(Self.lost(draft.claims[at].said.text, why))
            return nil
        }
        // 编号收拾过以后和它交来的不一样了：退回去认的是它交来的那个
        let raw = one.row
        var one = one
        one.id = StudyDraft.bare(one.id)
        (one.holds, one.who) = (StudyWords.condition(one.holds), speaker(one.who))
        if !fresh.contains(one.by), draft.claim(one.by) == nil { one.by = "" }
        if how == .changed, one.text.isEmpty {
            wrong(raw, "\(one.id) 写了改成，没写改好以后的整句")
            dropped.append(Self.lost(draft.claims[at].said.text, "要改，没有写改成什么"))
            return nil
        }
        // 凭这次新写的哪一条改的，那一条的原话就是它的
        if round == .read, how == .same || (how == .changed && one.by.isEmpty), finder.kept(one.quote) == nil {
            wrong(raw, "动 \(one.id) 的原话在这份里找不到，要一字不差地抄这份里连着的一小段")
            dropped.append(Self.lost(draft.claims[at].said.text, "\(how == .same ? "又说了一遍" : "要改")，原话在原文中找不到"))
            return nil
        }
        one.from = Self.day(one.from)
        one.spots = one.spots.filter { isPage($0.page) }.map { tidy($0, basics: false) }
        if how == .changed { callNames(raw, "\(one.id) 改成的那句", [one.text] + one.spots.map(\.short)) }
        return one
    }

    /// 跟着改的，得抄得出旧句里哪几个字写着它靠什么；抄来的就是页名、那样东西叫什么，不算。已经标了说不准的，不再标一遍。收不下的回为什么
    private func loose(_ one: StudyAnswer.Turned, _ how: StudyAnswer.How, _ old: StudyDraft.Claim) -> String? {
        if how == .unsure, old.how == .unsure || old.said.unsure { return "已经标了说不准" }
        func bare(_ text: String) -> String { String(PageNames.key(text).filter { $0.isLetter || $0.isNumber }) }
        let leans = bare(one.leans)
        guard !leans.isEmpty, bare(old.said.text + (old.said.holds ?? "")).contains(leans) else { return "要跟着改，旧句里没有写它靠着什么" }
        let names = old.spots.compactMap { draft.page($0.page) }.flatMap { [draft.pages[$0].name] + draft.pages[$0].aliases }.map(bare)
        return leans.count < 2 || names.contains(leans) ? "要跟着改，抄来的只是它的名字" : nil
    }

    /// 说话的人写成了这一份材料自己的，就是没写
    private func speaker(_ who: String) -> String {
        let own = Speaker.key(title.trimmingCharacters(in: Self.marks))
        guard own.isEmpty || Speaker.key(who.trimmingCharacters(in: Self.marks)) != own else { return "" }
        // 「鲁迅（zh.example.org转述）」：转述两个字是 AI 自己接上去的，和英文、数字空一格；名字里头不动
        return who.replacing(/([A-Za-z0-9])转述/) { "\($0.output.1) 转述" }
    }

    private static let marks = CharacterSet(charactersIn: "《》「」“”\" ")

    /// 跟着改的那一问，没列给它的不许动
    private func isListed(_ at: Int) -> Bool {
        if case .follow(let claims, _) = round { claims.contains(at) } else { true }
    }

    /// 页头：给它看过的几页，字真变了的
    private mutating func head(_ one: StudyAnswer.Head, _ pages: Set<Int>) -> Bool {
        guard let at = draft.page(one.id), pages.contains(at) else {
            wrong(one.row, "「页头」里的 \(one.id) 不在给你的那几页里")
            return false
        }
        return one.what != draft.pages[at].what
    }

    // MARK: - 小件

    /// 页上写的几样：太长的不要（页上改写整句），不许用的节名换掉
    private func tidy(_ spot: Spot, basics: Bool) -> Spot {
        var spot = spot
        if (KnowledgePage.sections + [KnowledgePage.old]).contains(spot.section) || SettleText.width(spot.section) > Self.longest.section { spot.section = "" }
        if basics, spot.section.isEmpty { spot.section = StudyDraft.basics }
        if SettleText.width(spot.label) > Self.longest.label { spot.label = "" }
        spot.short = StudyWords.short(spot.short)
        if SettleText.width(spot.short) > Self.longest.short { spot.short = "" }
        if SettleText.width(spot.event) > Self.longest.short { spot.event = "" }
        return spot
    }

    private typealias Spot = StudyAnswer.Spot
    /// 节名、小名字、短句最多几个字（SettleText.width：连着的英文、一个数算两个）
    static let longest = (section: 12, label: 10, short: 40)

    /// 2025、2025-07、2025-07-30；别的写法不要
    static func day(_ text: String) -> String {
        guard let found = text.wholeMatch(of: /(\d{4})(?:-(\d{2})(?:-(\d{2}))?)?/) else { return "" }
        func fits(_ part: Substring?, _ range: ClosedRange<Int>) -> Bool { part.map { range.contains(Int($0) ?? 0) } ?? true }
        return fits(found.output.2, 1...12) && fits(found.output.3, 1...31) ? text : ""
    }
}
