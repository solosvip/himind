import Foundation
import Shared

// 一起整理（知识库第 42 张）在资料库这边的几步：记下点的那一句、摆一屏、收他交出来的、已经有的那一页给 AI 看的样子。存盘和撤销在 Library+Kept。
extension Library {
    /// 点了「存到知识库」：在聊天里记一句
    func hearKeep(_ items: [Int64], topic: String?) throws -> AssistantRecords.Line {
        let heads = try keepHeads(items).map { ($0.source.key, $0.source.title) }
        guard !heads.isEmpty else { throw KeepWords.gone }
        let page = try topic.map { id in
            guard let ref = try assistantRefs([id]).first else { throw KeepWords.noPage }
            return (ref.key, ref.title)
        }
        return try hear(page == nil ? "存到知识库" : "补进知识库的这一页", saw: KeepWords.place(heads, page: page))
    }

    /// 他交出来一屏：也是一句。另写的话放在 said 里，可以空着
    func hearFill(_ sheet: KeepSheet, _ picks: KeepPicks) throws -> AssistantRecords.Line {
        let chose = picks.chosen.map { "\($0.title)：\($0.texts.joined(separator: "、"))" }.joined(separator: "；")
        let line = try database.together {
            guard try database.keeps.waiting(sheet.id) != nil else { throw KeepWords.filled }
            let line = try add("\(picks.text)", "把摆出来的一屏点好交了：\(chose.isEmpty ? "都照推荐的" : chose)")
            try database.keeps.fill(sheet.id, by: line.id, picks, at: now())
            return line
        }
        changes.recordAssistant()
        return line
    }

    private func hear(_ said: String, saw place: String) throws -> AssistantRecords.Line {
        let line = try database.together { try add(said, place) }
        changes.recordAssistant()
        return line
    }

    private func add(_ said: String, _ place: String) throws -> AssistantRecords.Line {
        let talk = try database.assistant.current() ?? database.assistant.begin(at: now())
        return try database.assistant.add(said, place: place, to: talk.id, at: now())
    }

    /// 这几个编号是哪几条收藏，照给的先后。有一条没有了的说一声
    func keepItems(_ keys: [String]) throws -> [Int64] {
        try keys.map { key in
            guard let id = try extractItem(key) else { throw KeepWords.gone }
            return id
        }
    }

    /// 补进哪一页：写编号、写名字都行
    func keepTopic(_ into: String?) throws -> String? {
        guard let into else { return nil }
        guard let id = try KnowledgeID.isValid(into, .node) ? knowledge.home(into) : knowledge.topic(named: into) else { throw KeepWords.noPage }
        return id
    }

    // MARK: - 一屏

    func openKeep(_ line: Int64, _ plan: KeepPlan) throws {
        let refs = Dictionary(uniqueKeysWithValues: try assistantRefs(KeepForm.ties(plan).map(\.tie.key)).map { ($0.key, $0) })
        var table = KeepForm.Table(), pages: [String: String] = [:]
        if plan.topic == nil, plan.heads.count == 1, let item = try plan.heads.first.flatMap(extractItem) {
            let names = CategoryNames(try database.categories.all()), set = try database.categories.set(of: item)
            table.reasons = try database.reasons.all().map { ($0.id, $0.name) }
            table.shelves = names.all.filter { $0.source == set }.map { ($0.id, names.path($0.id)) }
            table.placed = try database.categories.of([item])[item] ?? []
        }
        for topic in Set(plan.uses.compactMap(\.topic)) { pages[topic] = try keepPlace(topic) }
        let blocks = KeepForm.blocks(plan, table, refs, pages: pages), (send, rest) = KeepForm.send(plan)
        _ = try database.together { try database.keeps.open(line, plan, at: now()) { .init(id: $0, send: send, rest: rest, blocks: blocks) } }
    }

    /// 已经有的那一页在树上哪儿：主干 › 分支
    private func keepPlace(_ topic: String) throws -> String {
        var names: [String] = [], above = try knowledge.shape[topic]?.parent
        while let id = above, names.count < 6, let spot = try knowledge.shape[id] {
            if !spot.name.isEmpty { names.insert(spot.name, at: 0) }
            above = spot.parent
        }
        return names.joined(separator: " › ")
    }

    /// 还等着他点的那一屏。交过了、后来又来了一屏的，说一声
    func keepSheet(_ id: Int64) throws -> KeepSheet {
        guard let sheet = try database.keeps.waiting(id) else { throw KeepWords.filled }
        return sheet
    }

    /// 他另写的话分清以后，定下来的是哪几件
    func settleKeep(_ line: Int64, _ picks: KeepPicks) throws { try database.keeps.settle(line, picks) }

    /// 没写成：那一屏摆回来，他点好的还在，再点一次就好
    func reopenKeep(_ sheet: KeepSheet, on line: Int64) throws { try database.keeps.refill(sheet.id, on: line) }

    /// 聊天里这一句带着的一屏、交出去的是什么、写的那一回撤得了吗；没想成的，再来一回照哪几条
    func keepShown(_ line: AssistantRecords.Line) throws -> (form: AssistantFormAPI.Form?, chosen: [AssistantFormAPI.Chosen]?,
                                                            undo: AssistantAPI.Line.Undo?, again: AssistantFormAPI.Keep?) {
        let form = line.state == .running ? nil : try database.keeps.waiting(on: line.id)?.form, filled = try database.keeps.filled(by: line.id)
        let undo = try database.keeps.turn(by: line.id).flatMap { one -> AssistantAPI.Line.Undo? in
            guard one.turn != nil || !one.edits.isEmpty else { return nil }
            // 在那一页的更新记录里撤了的也算撤了
            let isOver = try one.isUndone || one.edits.isEmpty && one.turn.map { try !knowledge.isStanding($0) } ?? false
            return isOver ? .done : .can
        }
        var again: AssistantFormAPI.Keep?
        if line.state == .failed, let asked = KeepWords.keys(in: line.place), let items = try? keepItems(asked.items) {
            again = .init(items: items, topic: asked.topic)
        }
        return (form, filled.map { KeepForm.shown($0.picks.chosen, $0.form.blocks) }, undo, again)
    }

    /// 这几句摆过的一屏，写成几行字给 AI 看
    func keepTold(_ lines: [Int64]) throws -> [Int64: String] {
        try lines.reduce(into: [:]) { told, line in told[line] = try database.keeps.sheet(on: line).map { KeepForm.told($0.form) } }
    }

    // MARK: - 已经有的那一页

    /// 要写进去的那一页已经有了的：一句一行，前面是那一句的编号。说了接到哪一页的是它，同名的也是它
    func keepOld(_ use: KeepPlan.Use) throws -> KeepWriting.Old? {
        guard let id = try use.topic.flatMap(knowledge.home) ?? knowledge.topic(named: use.page) else { return nil }
        return try keepOld(id)
    }

    func keepOld(_ topic: String) throws -> KeepWriting.Old? {
        guard let id = try knowledge.home(topic), let page = try? knowledge.readerGate().topic(knowledge.topic(id)) else { return nil }
        var parts = [page.line ?? ""]
        for facet in page.facets {
            let rows = page.claims.filter { $0.facet == facet.id }.map { one in
                // 一处争议写全：只写「几边说法相反」，看不出两边各说了什么
                let whole = facet.name == KnowledgePage.clashes ? page.paragraphs.first { $0.text.contains("[^\(one.id)]") } : nil
                return "\(one.id) " + (one.label.map { "\($0)：" } ?? "") + (whole.map { KeepWriting.Old.plain($0.text) } ?? one.short ?? one.text)
            }
            if !rows.isEmpty { parts.append("## \(facet.name)\n" + rows.joined(separator: "\n")) }
        }
        if !page.gaps.isEmpty { parts.append("还缺：" + page.gaps.map(\.text).joined(separator: "；")) }
        let disputed = Set(page.facets.filter { $0.name == KnowledgePage.clashes }.map(\.id))
        let clashes = page.claims.filter { disputed.contains($0.facet) }.map { one in
            KeepClash(claim: one.id, about: one.text.replacing("，几边说法相反", with: ""),
                      quotes: one.supports.flatMap { support in support.quotes.map { .init(key: support.item, text: $0.text) } })
        }
        return .init(id: id, name: page.name, body: parts.filter { !$0.isEmpty }.joined(separator: "\n\n"), claims: Set(page.claims.map(\.id)),
                     clashes: clashes)
    }
}
