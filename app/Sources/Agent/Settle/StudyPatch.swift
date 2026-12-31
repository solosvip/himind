import Foundation

/// 读收藏时交回来的那份里有几条不对（知识库第 41 张）：只退这几条，它只重写这几条，换上去，别的一个字不动。
/// 一份两三万字，整份重交要再等几分钟，收下过的也会跟着变样。
struct StudyPatch: Sendable {
    let answer: StudyAnswer
    /// 哪几条要重写
    let rows: Set<StudyAnswer.Row>
    /// 其中和库里的一页重名的几样：可能就是那一样，也可能要改名
    var clashes: Set<String> = []

    /// 退回去的那一问：只带不对的几条
    func again(_ troubles: [String]) -> SettleText.Again {
        var shown = [answer.only(rows).json]
        if !answer.things.isEmpty { shown.append("这次新开的几样：" + answer.things.map { "\($0.id) \(SettleText.line($0.name))" }.joined(separator: "、")) }
        if !clashes.isEmpty {
            // 是不是同一样、旧说法要不要跟着动，要拿新写的几条去比
            shown.append("这次新写的几条：\n" + answer.claims.map { "\($0.id) \(SettleText.line($0.text))　放在：\($0.spots.map(\.page).joined(separator: "、"))" }
                .joined(separator: "\n"))
        }
        return .init(answer: shown.joined(separator: "\n\n"), ask: Self.ask(troubles, clashes: !clashes.isEmpty), lead: SettleText.Again.onlyWrong)
    }

    private static func ask(_ troubles: [String], clashes: Bool) -> String {
        """
        哪里不对：
        \(troubles.map { "- " + $0 }.joined(separator: "\n"))

        只交要改的这几条，收下的不要再交一遍。还是说明里的那个 JSON，没有要交的那几样写空的。一条照原来的编号写全，不对的地方改好，别的地方照原来的。

        - 原话找不到的：回 <材料> 里找到那一句，一字不差地抄。真没有这句话的，那一条不交。
        """ + (clashes ? """

        - 重名的，先想清楚是不是同一样。是同一样：只在「合并」里写一格，「留」写库里的编号，「并进来」写你编的号，放在它那里的几条会跟着挪过去，不用重写；\
        再拿这次新写的几条，去比库里那一页的旧说法，要动的写进「动旧的」。不是同一样：在「东西」里把你编的这一样重写一遍，名字后面用括号写清是哪一个，别名里也不写它。
        """ : "") + "\n\n别的话不写。"
    }

    /// 重写的几条换上去。没点名的几条，它又交了一遍也不要；它编了新号的几样，用得着才添
    func merged(_ patch: StudyAnswer) -> StudyAnswer {
        // 放在重名的那几样上的说法，直接改了放在哪一页的也认
        let may = rows.union(answer.claims.filter { claim in clashes.contains(where: claim.isOn) }.map(\.row))
        var merged = answer
        merged.things = Self.swapped(answer.things, patch.things, may)
        merged.aliases = Self.swapped(answer.aliases, patch.aliases, may)
        merged.joins = Self.swapped(answer.joins, patch.joins, may)
        merged.claims = Self.swapped(answer.claims, patch.claims, may, adds: false)
        merged.turned = Self.swapped(answer.turned, patch.turned, may)
        merged.heads = Self.swapped(answer.heads, patch.heads, may)
        for join in patch.joins { merged.absorb(join) }
        // 没写「合并」，把放在它那里的几条都改到库里同一页上去了：说的就是同一样
        for thing in clashes {
            let its = answer.claims.filter { $0.isOn(thing) }.map(\.id), now = merged.claims.filter { its.contains($0.id) }
            guard !its.isEmpty, !merged.claims.contains(where: { $0.isOn(thing) }) else { continue }
            let known = Set(answer.things.map(\.id)), pages = now.map { Set($0.spots.map { StudyDraft.bare($0.page) }).subtracting(known) }
            if let page = pages.dropFirst().reduce(pages[0], { $0.intersection($1) }).min() { merged.absorb(.init(keep: page, gone: thing)) }
        }
        let used = answer.used, now = merged.used, before = Set(answer.things.map(\.id))
        merged.things.removeAll { !now.contains($0.id) && (used.contains($0.id) || !before.contains($0.id)) }
        return merged
    }

    /// 点了名的换成重写的，先后照旧；没重写的留着原来那条。adds：原来没有的号添在后面
    private static func swapped<One: StudyRow>(_ old: [One], _ new: [One], _ may: Set<StudyAnswer.Row>, adds: Bool = true) -> [One] {
        let known = Set(old.map(\.row)), found = Dictionary(grouping: new, by: \.row)
        var put: Set<StudyAnswer.Row> = [], swapped: [One] = []
        for one in old {
            guard may.contains(one.row), let better = found[one.row] else {
                swapped.append(one)
                continue
            }
            if put.insert(one.row).inserted { swapped += better }
        }
        return swapped + (adds ? new.filter { !known.contains($0.row) } : [])
    }
}

private extension StudyAnswer.Said {
    func isOn(_ thing: String) -> Bool { spots.contains { StudyDraft.bare($0.page) == thing } }
}

/// 那份 JSON 里的一条，认得出是哪一条
protocol StudyRow { var row: StudyAnswer.Row { get } }

extension StudyAnswer {
    /// 哪一条：照它的编号认
    enum Row: Hashable, Sendable {
        case thing(String), alias(String), join(String, String), claim(String), turned(String), head(String)
    }

    /// 只留这几条
    func only(_ rows: Set<Row>) -> StudyAnswer {
        var kept = StudyAnswer()
        kept.things = things.filter { rows.contains($0.row) }
        kept.aliases = aliases.filter { rows.contains($0.row) }
        kept.joins = joins.filter { rows.contains($0.row) }
        kept.claims = claims.filter { rows.contains($0.row) }
        kept.turned = turned.filter { rows.contains($0.row) }
        kept.heads = heads.filter { rows.contains($0.row) }
        return kept
    }

    /// 有说法放在它那里，或者别的一样挂在它下面、说可能就是它的
    fileprivate var used: Set<String> {
        Set((claims.flatMap(\.spots) + turned.flatMap(\.spots)).map { StudyDraft.bare($0.page) } + things.flatMap { [$0.under, $0.maybe] }.map(StudyDraft.bare))
    }

    /// 这次新开的一样，就是 keep 那一样：放在它那里的都挪过去，它的几个叫法添成别名，自己不开了
    fileprivate mutating func absorb(_ join: Join) {
        var (keep, gone) = (StudyDraft.bare(join.keep), StudyDraft.bare(join.gone))
        // 写反了的：留的总是库里的那一样
        if !things.contains(where: { $0.id == gone }), things.contains(where: { $0.id == keep }) { swap(&keep, &gone) }
        guard keep != gone, let at = things.firstIndex(where: { $0.id == gone }) else { return }
        let old = things.remove(at: at), names = [old.name] + old.aliases
        func moved(_ code: String) -> String { StudyDraft.bare(code) == gone ? keep : code }
        if let there = things.firstIndex(where: { $0.id == keep }) {
            things[there].aliases += names
            if things[there].what.isEmpty { things[there].what = old.what }
        } else {
            aliases.append(.init(id: keep, aliases: names))
        }
        for index in things.indices {
            (things[index].under, things[index].maybe) = (moved(things[index].under), moved(things[index].maybe))
        }
        for index in aliases.indices { aliases[index].id = moved(aliases[index].id) }
        for index in claims.indices { for spot in claims[index].spots.indices { claims[index].spots[spot].page = moved(claims[index].spots[spot].page) } }
        for index in turned.indices { for spot in turned[index].spots.indices { turned[index].spots[spot].page = moved(turned[index].spots[spot].page) } }
        for index in joins.indices { (joins[index].keep, joins[index].gone) = (moved(joins[index].keep), moved(joins[index].gone)) }
        joins.removeAll { StudyDraft.bare($0.keep) == StudyDraft.bare($0.gone) }
    }

    // MARK: - 写给它看

    /// 照说明书里的样子，一条一行；空着的不写
    var json: String {
        func text(_ value: JSONValue) -> String { (try? value.encoded()).map { String(decoding: $0, as: UTF8.self) } ?? "null" }
        func line(_ fields: [(String, String)], _ more: [(String, JSONValue)] = []) -> String {
            let all = fields.filter { !$0.1.isEmpty }.map { ($0.0, JSONValue.string($0.1)) } + more
            return "{" + all.map { "\"\($0.0)\":\(text($0.1))" }.joined(separator: ",") + "}"
        }
        func names(_ all: [String]) -> [(String, JSONValue)] { all.isEmpty ? [] : [("别名", .array(all.map(JSONValue.string)))] }
        func places(_ spots: [Spot]) -> [(String, JSONValue)] {
            spots.isEmpty ? [] : [("放在", .array(spots.map { spot in
                let fields = [("页", spot.page), ("节", spot.section), ("小名字", spot.label), ("短句", spot.short), ("时间线", spot.event)]
                return .object(Dictionary(uniqueKeysWithValues: fields.filter { !$0.1.isEmpty }.map { ($0.0, JSONValue.string($0.1)) }))
            }))]
        }
        let rows: [(String, [String])] = [
            ("东西", things.map {
                line([("id", $0.id), ("名", $0.name), ("是什么", $0.what), ("归在哪下面", $0.under), ("可能就是", $0.maybe), ("凭什么", $0.why)], names($0.aliases))
            }),
            ("补别名", aliases.map { line([("id", $0.id)], names($0.aliases)) }),
            ("合并", joins.map { line([("留", $0.keep), ("并进来", $0.gone), ("凭什么", $0.why)]) }),
            ("说法", claims.map { one in
                let marks: [(String, JSONValue)] = (one.opinion ? [("看法", .bool(true))] : []) + (one.whole ? [("整份", .bool(true))] : [])
                return line([("id", one.id), ("内容", one.text), ("条件", one.holds), ("从", one.since), ("到", one.until), ("谁说的", one.who), ("原话", one.quote)],
                            marks + places(one.spots))
            }),
            ("动旧的", turned.map { one in
                line([("id", one.id), ("靠着", one.leans), ("怎样", one.how?.rawValue ?? ""), ("内容", one.text), ("条件", one.holds),
                      ("从", one.sameDays ? "照旧" : one.from), ("凭", one.by), ("谁说的", one.who), ("原话", one.quote), ("为什么", one.why)], places(one.spots))
            }),
            ("页头", heads.map { line([("id", $0.id), ("是什么", $0.what)]) }),
        ]
        return "{" + rows.filter { !$0.1.isEmpty }.map { "\"\($0.0)\":[" + $0.1.joined(separator: ",\n") + "]" }.joined(separator: ",\n") + "}"
    }
}

extension StudyAnswer.Thing: StudyRow { var row: StudyAnswer.Row { .thing(id) } }
extension StudyAnswer.More: StudyRow { var row: StudyAnswer.Row { .alias(id) } }
extension StudyAnswer.Join: StudyRow { var row: StudyAnswer.Row { .join(keep, gone) } }
extension StudyAnswer.Said: StudyRow { var row: StudyAnswer.Row { .claim(id) } }
extension StudyAnswer.Turned: StudyRow { var row: StudyAnswer.Row { .turned(id) } }
extension StudyAnswer.Head: StudyRow { var row: StudyAnswer.Row { .head(id) } }
