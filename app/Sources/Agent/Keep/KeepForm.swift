import Foundation
import Shared

/// 想到的摆成一屏：为什么收、分类（它直接改好，他不对再点），以后做什么事用得上，从收藏里补上的、还缺的、写成哪几页。
/// 只有「以后做什么事」是问他的：推荐的只写「推荐」，不替他勾。
struct KeepForm {
    /// 一颗胶囊从哪来：原因表、分类表
    struct Table: Sendable {
        var reasons: [(id: Int64, name: String)] = []
        /// 同一层里重名的写「上级/小类」
        var shelves: [(id: Int64, name: String)] = []
        /// 现在放在哪几类
        var placed: [Int64] = []
    }

    static let why = "why", kind = "kind", use = "use", with = "with", gaps = "gaps", page = "page"
    /// 记下来、写在页上的名字短一点
    static let usedFor = "以后用在"
    private static let short = [use: usedFor, with: "一起写的"]

    static func blocks(_ plan: KeepPlan, _ table: Table, _ refs: [String: AssistantAPI.Ref], pages: [String: String]) -> [AssistantFormAPI.Block] {
        var blocks: [AssistantFormAPI.Block] = []
        // 几条一起整理的、补进旧页的，原因和分类不在这里改：一条一个样，摆不下
        if plan.topic == nil, plan.heads.count == 1 {
            let reasons = table.reasons.map { AssistantFormAPI.Label(id: String($0.id), text: $0.name, on: plan.reasons.contains($0.id)) }
            if !reasons.isEmpty { blocks.append(.init(.labels, id: why, title: "为什么收", note: plan.whyGuess.orNil, labels: reasons)) }
            let shown = table.shelves.filter { plan.shelves.contains($0.id) || table.placed.contains($0.id) }
            let first = shown.isEmpty ? Array(table.shelves.prefix(3)) : shown, rest = table.shelves.filter { one in !first.contains { $0.id == one.id } }
            func label(_ one: (id: Int64, name: String)) -> AssistantFormAPI.Label {
                .init(id: String(one.id), text: one.name, on: plan.shelves.contains(one.id))
            }
            if !first.isEmpty {
                blocks.append(.init(.labels, id: kind, title: "分类", note: plan.shelfNote.orNil, labels: first.map(label), others: rest.map(label)))
            }
        }
        let asks = plan.topic == nil
        if asks {
            let choices = plan.uses.map {
                AssistantFormAPI.Choice(id: $0.id, text: $0.text, makes: $0.makes.orNil, note: $0.note.orNil, suggested: $0.suggested)
            }
            let none = AssistantFormAPI.Choice(id: KeepPlan.none, text: "不用写", note: plan.skip.orNil ?? (blocks.isEmpty ? "不写进知识库" : "只改上面的收藏原因和分类"),
                                               suggested: !plan.uses.contains(where: \.suggested), alone: "不写")
            blocks.append(.init(.choices, id: use, title: "以后做什么事用得上它", choices: choices + [none]))
        }
        func when(_ uses: [KeepPlan.Use]) -> [String] { asks ? uses.map(\.id) : [] }

        let items = ties(plan).compactMap { one in
            refs[one.tie.key].map {
                AssistantFormAPI.Item(id: one.tie.key, ref: $0, relation: one.tie.relation, note: one.tie.note, on: one.tie.isOn, when: when(one.uses))
            }
        }
        if !items.isEmpty { blocks.append(.init(.items, id: with, title: asks ? "从收藏里补上的" : "补进来的", items: items)) }
        let gaps = plan.uses.flatMap { use in use.gaps.map { AssistantFormAPI.Gap(text: $0, when: when([use])) } }
        if !gaps.isEmpty { blocks.append(.init(.gaps, id: Self.gaps, title: "收藏里还缺的", gaps: gaps)) }
        let made = plan.uses.map { use in
            let old = use.topic.flatMap { pages[$0] }, place = old.map { "已有的一页，\($0)" } ?? "新的一页" + (use.trunk.isEmpty ? "" : "，\(use.trunk)")
            return AssistantFormAPI.Page(id: use.id, title: use.page, note: [use.makes, place].filter { !$0.isEmpty }.joined(separator: "，"), when: when([use]))
        }
        if !made.isEmpty { blocks.append(.init(.pages, id: page, title: asks ? "写到知识树上" : "补进这一页", pages: made)) }
        return blocks
    }

    /// 照他交出来的，要写的是哪几件：一件没点的照推荐，点了「不用写」的没有。补进旧页的只有那一页，新来的一条都没勾就不写
    static func wanted(_ plan: KeepPlan, _ picks: KeepPicks) -> [KeepPlan.Use] {
        if plan.topic != nil { return (picks.picks[with] ?? []).isEmpty ? [] : plan.uses }
        let on = picks.picks[use] ?? []
        if on.contains(KeepPlan.none) { return [] }
        return plan.uses.filter { on.isEmpty ? $0.suggested : on.contains($0.id) }
    }

    /// 几件事都用得上的一条只列一行：关系取最要紧的那个
    static func ties(_ plan: KeepPlan) -> [(tie: KeepPlan.Tie, uses: [KeepPlan.Use])] {
        var found: [(tie: KeepPlan.Tie, uses: [KeepPlan.Use])] = []
        for use in plan.uses {
            for tie in use.ties {
                guard let at = found.firstIndex(where: { $0.tie.key == tie.key }) else {
                    found.append((tie, [use]))
                    continue
                }
                found[at].uses.append(use)
                if rank(tie.relation) < rank(found[at].tie.relation) { found[at].tie = tie }
            }
        }
        return found.enumerated().sorted { (rank($0.element.tie.relation), $0.offset) < (rank($1.element.tie.relation), $1.offset) }.map(\.element)
    }

    private static func rank(_ relation: AssistantFormAPI.Relation) -> Int {
        switch relation {
        case .adds: 0
        case .against: 1
        case .same: 2
        case .aside: 3
        }
    }

    static func send(_ plan: KeepPlan) -> (send: String, rest: String) {
        if plan.topic != nil { return ("补进这一页", "按推荐补") }
        return ("写到知识树上", plan.uses.contains(where: \.suggested) ? "按推荐写" : "不写")
    }

    /// 选了什么，照几块的先后。一样都没选的是照推荐的写；胶囊没动过的也算推荐的
    static func chosen(_ blocks: [AssistantFormAPI.Block], _ picks: KeepPicks) -> [AssistantFormAPI.Chosen] {
        blocks.compactMap { block in
            let on = picks.picks[block.id] ?? [], title = short[block.id] ?? block.title
            func row(_ texts: [String], advised: Bool = false) -> AssistantFormAPI.Chosen? {
                texts.isEmpty ? nil : .init(title: title, texts: texts, advised: advised ? true : nil)
            }
            switch block.kind {
            case .labels:
                return row(((block.labels ?? []) + (block.others ?? [])).filter { on.contains($0.id) }.map(\.text), advised: !picks.touched(block.id))
            case .items:
                return row((block.items ?? []).filter { on.contains($0.id) }
                    .map { [$0.ref.author ?? "", KeepWords.brief($0.ref.title)].filter { !$0.isEmpty }.joined(separator: "：") })
            case .choices:
                let all = block.choices ?? [], mine = all.filter { on.contains($0.id) }
                // 他自己另写了一件事的，没点的推荐那件不算
                let own = picks.picks[KeepPlan.own] ?? []
                return mine.isEmpty && own.isEmpty ? row(all.filter(\.suggested).map(\.text), advised: true) : row(mine.map(\.text) + own)
            case .gaps, .pages: return nil
            }
        }
    }

    /// 写在用户说的那一格里的：胶囊他动过的才写
    static func shown(_ chosen: [AssistantFormAPI.Chosen], _ blocks: [AssistantFormAPI.Block]) -> [AssistantFormAPI.Chosen] {
        let labels = Set(blocks.filter { $0.kind == .labels }.map(\.title))
        return chosen.filter { $0.advised != true || !labels.contains($0.title) }
    }

    /// 这一屏写成几行字：他接着问它话时，AI 看得到摆的是什么
    static func told(_ form: AssistantFormAPI.Form) -> String {
        form.blocks.map { block in
            let lines: [String] = switch block.kind {
            case .labels: [(block.labels ?? []).filter(\.on).map(\.text).joined(separator: "、")]
            case .choices: (block.choices ?? []).map { "\($0.text)\($0.makes.map { "（写成\($0)）" } ?? "")\($0.suggested ? "〔推荐〕" : "")" }
            case .items: (block.items ?? []).map { "\($0.id)《\($0.ref.title)》：\($0.note)\($0.on ? "" : "（没勾）")" }
            case .gaps: (block.gaps ?? []).map(\.text)
            case .pages: (block.pages ?? []).map { "\($0.title)（\($0.note)）" }
            }
            return "\(block.title)：\(lines.joined(separator: "；"))"
        }.joined(separator: "\n")
    }
}
