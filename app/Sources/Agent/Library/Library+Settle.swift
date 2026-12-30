import Foundation

// 沉淀从资料库里取的材料：要查证的几句，各由哪条收藏撑着、谁说的、哪天、原话；用户别的收藏里像是在说这件事的几段；
// 要写的一页现在是什么样。写好的正文也从这里存回去。
extension Library {
    // MARK: - 查证

    /// 归好的一份里哪几句要查证，照先后：新放上树的；树上的老句子，这回有人说得相反、有补充的，或者只有一处来源、又来了另一个人的。
    /// 观点没有对错可查；用户自己定过的不再动。不上网的（online 是 false），多一处补充比不出新的来，标着有争议、有误的也分不出更多，都不问
    func claimsToVerify(_ plan: SettlePlan, from entry: Knowledge.Pending, on ground: SettleGround, online: Bool) throws -> [VerifyQuestion.Claim] {
        var days: [String: String] = [:], others: [String: Knowledge.Entry] = [:], asked: [VerifyQuestion.Claim] = []
        for (index, one) in plan.fresh.enumerated() where one.said.kind != .opinion {
            var from = (item: entry.item, stake: entry.stake)
            if one.entry != entry.entry {
                // 从待归类里带上来的，是别的条目的
                let other = try others[one.entry] ?? knowledgeEntry(one.entry)
                others[one.entry] = other
                from = (other.item, other.stake)
            }
            asked.append(.init(key: .fresh(index), text: one.said.text, kind: one.said.kind, supports: [source(one.said, from.item, from.stake, &days)]))
        }

        var topics: [String: Knowledge.Topic] = [:], seen: Set<String> = []
        for claim in plan.holds.map(\.claim) where seen.insert(claim.id).inserted {
            guard !claim.owned, claim.kind != .opinion, claim.mark != .opinion,
                  let topic = ground.topics.first(where: { $0.facets.contains { $0.id == claim.facet } })?.id else { continue }
            let holds = plan.holds.filter { $0.claim.id == claim.id }, page = try topics[topic] ?? knowledgeTopic(topic)
            topics[topic] = page
            guard let there = page.claims.first(where: { $0.id == claim.id }) else { continue }
            let items = Dictionary(page.sources.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
            let old = there.supports.filter { $0.removed != true }.compactMap { one in items[one.item].map { (one.relation, judged(one, $0, &days)) } }
            let new = holds.map { ($0.relation, source($0.said, entry.item, entry.stake, &days)) }, known = Set(old.map(\.1.voice))
            // 标着别的记号的，又来一处这么说，改不了什么
            let turned = holds.contains { online ? $0.relation != .same : $0.relation == .against && (claim.mark == .single || claim.mark == .confirmed) }
            guard turned || (claim.mark == .single && new.contains { !known.contains($0.1.voice) }) else { continue }
            let all = old + new
            asked.append(.init(key: .old(claim.id), text: claim.text, kind: claim.kind, supports: all.filter { $0.0 != .against }.map(\.1),
                               against: all.filter { $0.0 == .against }.map(\.1), mark: claim.mark, checked: there.checked))
        }
        return asked
    }

    private func source(_ said: Knowledge.Pending.Said, _ item: Knowledge.Item, _ stake: String?, _ days: inout [String: String]) -> SettleSource {
        var source = source(item, said.text, said.quotes, said.from, said.who, stake, &days)
        source.said = said.id
        return source
    }

    private func source(_ one: Knowledge.Support, _ item: Knowledge.Item, _ days: inout [String: String]) -> SettleSource {
        source(item, one.text, one.quotes.map { $0.now ?? $0.text }, one.from, one.who, one.stake, &days)
    }

    /// 树上的老句子再查一回：带上上回查出来他那句差在哪
    private func judged(_ one: Knowledge.Support, _ item: Knowledge.Item, _ days: inout [String: String]) -> SettleSource {
        var source = source(one, item, &days)
        (source.said, source.fault, source.note) = (one.claim, one.fault, one.note)
        return source
    }

    /// 撑着一句话的一处。哪天发的只有原件里有，同一条收藏只读一回
    func source(_ item: Knowledge.Item, _ text: String, _ quotes: [String], _ from: Knowledge.Origin?, _ who: String?, _ stake: String?,
                _ days: inout [String: String]) -> SettleSource {
        let day = days[item.key] ?? self.day(of: item)
        days[item.key] = day
        return .init(item: item.key, title: item.title, author: item.author, day: day, text: text, quotes: quotes, from: from, who: who, url: item.url,
                     stake: stake, local: isOwnFile(item.source))
    }

    private func day(of item: Knowledge.Item) -> String {
        let day = item.state == .deleted ? "" : (try? knowledgeHead(of: item.key))?.published ?? ""
        return day.isEmpty ? LocalTime.day(item.savedAt, timeZone) + " 存下" : day
    }

    /// 用户拖进来的文件：里头可能是自己的稿子、合同
    private func isOwnFile(_ source: String) -> Bool { self.source(source)?.local ?? false }

    /// 按意思找到的几段，写成材料里「别处提到的」。作者、标题和知识库里的来源（KnowledgeStore.items）写得一样：两边不一样，同一个人就数成了两个。
    /// 已经撑着它、反着它的那几条不算；彻底删了的、还没补全的跳过。
    /// 用户标着不给其他 AI 看的也跳过：拿它作了参考，它的话会写进别句的「为什么」里
    func elsewhere(_ near: [SemanticSearch.Near], besides claim: VerifyQuestion.Claim) throws -> [VerifyQuestion.Elsewhere] {
        let held = Set((claim.supports + claim.against).map(\.item))
        return try near.compactMap { one in
            let asked = """
                SELECT i.source, i.source_id, i.saved_at, COALESCE(NULLIF(p.author_name, ''), i.author_handle), COALESCE(i.lead_translated, i.lead)
                FROM items i LEFT JOIN item_previews p ON p.item_id = i.id WHERE i.id = ? AND i.withheld = 0
                """
            guard let row = try knowledge.database.rows(asked, [.integer(one.item)]).first,
                  let source = row[0].text, let id = row[1].text, !held.contains(source + "/" + id),
                  let head = try? knowledgeHead(of: source + "/" + id) else { return nil }
            return .init(item: source + "/" + id, title: KnowledgeStore.title(row[4].text ?? ""), author: row[3].text ?? "",
                         day: head.published.isEmpty ? LocalTime.day(KnowledgeStore.date(row[2]), timeZone) + " 存下" : head.published,
                         url: head.url, text: one.text, local: isOwnFile(source))
        }
    }

    // MARK: - 写成一页

    /// 一个主题里等着写的几面，连同写它们要看的。没有要写的是 nil
    func pageToWrite(_ topic: String) throws -> WriteQuestion.Page? {
        let page = try knowledgeTopic(topic), waits = try knowledge.unwritten(in: page.id), bodies = try knowledge.bodies(of: page.id)
        guard !waits.isEmpty else { return nil }
        let items = Dictionary(page.sources.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var asked = WriteQuestion.Page(id: page.id, name: page.name, place: page.path.map(\.name).joined(separator: " › "), line: page.line ?? "",
                                       lineOwned: page.editedFields.contains("line"), voices: page.voices)
        asked.gaps = page.gaps.map { .init(id: $0.id, text: $0.text) }
        // 用户自己写了「常见误解」「有争议」的，里头那几句不用再讲；「结论」只说选哪个，凭什么正文里照讲
        let sections = try knowledge.sections(of: page.id)
        asked.own = page.paragraphs.filter { $0.by == .user && ($0.facet.map { ![nil, KnowledgePage.verdict].contains(sections[$0]) } ?? true) }.map(\.text)
        asked.verdict = try knowledge.section(KnowledgePage.verdict, in: page, bodies)
        asked.myths = try knowledge.section(KnowledgePage.myths, in: page, bodies)
        asked.clashes = try knowledge.section(KnowledgePage.clashes, in: page, bodies)
        asked.old = try knowledge.section(KnowledgePage.old, in: page, bodies).flatMap { $0.text.isEmpty ? nil : $0.id }
        // 从没定过「结论」的一页，写过的几面一起重写：定结论要看全部的说法，各节也一起换成一行一件事的写法
        let whole = asked.verdict.map { $0.id == nil } ?? false
        if whole { asked.verdict?.state = .must }

        var days: [String: String] = [:], supports: [Knowledge.Support] = []
        asked.facets = page.facets.filter { sections[$0.id] == nil }.map { facet in
            let here = page.paragraphs.filter { $0.facet == facet.id }
            let written = here.compactMap { $0.by == .ai ? bodies[$0.id] : nil }.joined(separator: "\n\n")
            return .init(id: facet.id, name: facet.name, writes: waits.contains(facet.id) || (whole && !written.isEmpty), text: written,
                         own: here.filter { $0.by == .user }.map(\.text))
        }
        // 头一节讲的是整页是什么：别的节变了，它也能跟着改
        if let first = asked.facets.firstIndex(where: { $0.name != WriteQuestion.start.name }), case let one = asked.facets[first] {
            asked.facets[first].mayWrite = !one.writes && !one.text.isEmpty && one.own.isEmpty
        }
        // 只有要写的几处、它们引着的、标着有误和有争议的几句要说得出是谁说的：哪天发的得读原件，不用的不读
        let writing = asked.facets.filter(\.isOpen).map(\.text) + asked.sections.map(\.now).filter { $0.state == .must }.map(\.text)
        let told = Set(writing.flatMap(KnowledgePage.cited))
            .union(page.claims.filter { ($0.mark == .disputed && asked.clashes != nil) || ($0.mark == .wrong && asked.myths != nil) }.map(\.id))
        for (index, facet) in asked.facets.enumerated() {
            asked.facets[index].claims = page.claims.filter { $0.facet == facet.id }.map { claim in
                let used = facet.isOpen || told.contains(claim.id) ? Self.picked(claim.supports) : []
                supports += used
                return .init(id: claim.id, text: claim.text, kind: claim.kind, mark: claim.mark, why: claim.why,
                             sources: used.compactMap { one in items[one.item].map { .init(relation: one.relation, from: source(one, $0, &days)) } },
                             checked: claim.checked, unused: claim.unused)
            }
        }
        let entries = try knowledge.rows(.entries, "WHERE id IN (SELECT value FROM json_each(?))", [KnowledgeStore.json(Array(Set(supports.map(\.entry))))])
            .reduce(into: [String: OwnedRow]()) { if let id = $1["id"] { $0[id] = $1 } }
        var seen: Set<String> = []
        asked.entries = supports.filter { seen.insert($0.entry).inserted }.map { one in
            .init(title: one.title, author: items[one.item]?.author ?? "", day: days[one.item] ?? "", summary: entries[one.entry]?["summary"] ?? "",
                  stake: one.stake)
        }
        // 里头有用户自己的字、自己的文件，就不开上网：搜一句等于发出去一句。只改过名字的不算
        asked.isPrivate = asked.lineOwned || page.paragraphs.contains { $0.by == .user } || entries.values.contains { !$0.mine.isEmpty }
            || page.claims.contains { $0.editedFields.contains("text") || $0.supports.contains { items[$0.item].map { isOwnFile($0.source) } ?? true } }
        return asked
    }

    /// 一句说法带哪几处来源给它看：最多五处，说得不一样的先占上。移出知识库的不带，全移出去了才带
    private static func picked(_ supports: [Knowledge.Support]) -> [Knowledge.Support] {
        let live = supports.filter { $0.removed != true }, all = live.isEmpty ? supports : live
        let other = all.filter { $0.relation != .same }.prefix(3)
        return Array(all.filter { $0.relation == .same }.prefix(5 - other.count)) + other
    }

    /// 写好的存回去。问的这会儿那一页动过（用户改了、又来了新的），这一回的不要，回 nil：照旧的样子写的，盖上去就错了
    func storeWritten(_ steps: [Knowledge.Settle.Step], asked page: WriteQuestion.Page, model: String) throws -> Knowledge.SettleReply? {
        guard (try? pageToWrite(page.id)) == page else { return nil }
        return try knowledge.settle(.init(entry: nil, model: model, ops: steps), at: now())
    }
}
