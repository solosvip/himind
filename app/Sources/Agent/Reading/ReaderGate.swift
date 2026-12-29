import Foundation
import Shared

// 用户标了「不给其他 AI 看」的收藏（知识库第 07 张）：给其他 AI 的东西都先过这道关，窗口里的照旧全有。
// 收藏自己搜不到、读不到（ItemPages.Scope.open、Library.itemForReader）；知识库里引自它的也不给：
// - 拆自它的条目不给，主题的「相关资源」里也不列；只有它撑着的说法不给；别人也说了的那句，换成别人的原话，「凭什么」和总评的理由（都是照着它一起写的）不给；
// - 主题里有引自它的：那句总结、还缺的不给，正文只留每一处都引自别的收藏的那几段（没标出处的分不清，也不给）；
// - 只剩它撑着的主题，整个当没有。
struct ReaderGate: Sendable {
    /// 挡住的收藏（来源/平台编号）、拆自它们的条目
    var items: Set<String> = []
    var entries: Set<String> = []
    /// 有它们撑着的说法、长着这些说法的主题
    var claims: Set<String> = []
    var topics: Set<String> = []
    /// 也撑着这几句说法的条目，拆自别的收藏
    var beside: Set<String> = []
    /// 这些主题里，还有别的收藏撑着的说法
    var open: Set<String> = []
    /// 这些主题里，一句都不剩的
    var hidden: Set<String> = []
    /// 主干、分支底下有几个主题一句都不剩
    var under: [String: Int] = [:]

    static let missingTopic = Rejection(status: 404, message: "找不到这个主题，可能已被删除")
    static let missingEntry = Rejection(status: 404, message: "找不到这个条目，可能已被删除")

    // MARK: - 一样样过

    func topic(_ whole: Knowledge.Topic) throws -> Knowledge.Topic {
        guard !hidden.contains(whole.id) else { throw Self.missingTopic }
        var topic = whole
        topic.rest.verdicts = whole.verdicts?.filter { !items.contains($0.item) }.map { one in
            var one = one
            if beside.contains(one.entry) { one.why = "" }
            return one
        }
        topic.rest.related = whole.related.filter { !hidden.contains($0.topic.id) }.map { one in
            var one = one
            if topics.contains(whole.id) || topics.contains(one.topic.id) { one.why = "" }
            return one
        }
        let uses = whole.uses?.map { group in
            var group = group
            group.rows.removeAll { entries.contains($0.id) }
            return group
        }.filter { !$0.rows.isEmpty }
        topic.rest.uses = uses?.isEmpty == true ? nil : uses
        guard topics.contains(whole.id) else { return topic }
        topic.first.line = nil
        topic.rest.gaps = []
        topic.rest.sources.removeAll { items.contains($0.key) }
        topic.rest.claims = whole.claims.compactMap(claim)
        topic.rest.paragraphs = whole.paragraphs.filter { one in
            let cited = KnowledgePage.cited(one.text)
            return !cited.isEmpty && cited.allSatisfy(clean)
        }
        return topic
    }

    /// 每一处都是别的收藏说的
    private func clean(_ claim: String) -> Bool { open.contains(claim) && !claims.contains(claim) }

    private func claim(_ whole: Knowledge.Claim) -> Knowledge.Claim? {
        guard open.contains(whole.id) else { return nil }
        guard claims.contains(whole.id) else { return whole }
        var claim = whole
        claim.supports.removeAll { items.contains($0.item) }
        for index in claim.supports.indices { claim.supports[index].note = nil }
        guard let first = claim.supports.first else { return nil }
        claim.text = first.text
        claim.why = ""
        claim.checked = []
        return claim
    }

    func entry(_ whole: Knowledge.Entry) throws -> Knowledge.Entry {
        guard !entries.contains(whole.id), !items.contains(whole.item.key) else { throw Self.missingEntry }
        var entry = whole
        entry.first.topics.removeAll { hidden.contains($0.id) }
        for index in entry.claims.indices where entry.claims[index].topic.map({ hidden.contains($0.id) }) == true { entry.rest.claims[index].first.topic = nil }
        return entry
    }

    /// 一份条目的总评
    func review(_ whole: Knowledge.Original.One) -> Knowledge.Original.One {
        var one = whole
        if beside.contains(one.id) { one.why = nil }
        return one
    }

    /// 别的收藏的原文：它也撑着的那几句，为什么、查过哪几处不给
    func original(_ whole: Knowledge.Original) -> Knowledge.Original {
        var page = whole
        page.entries = whole.entries.map(review)
        for index in page.notes.indices where claims.contains(page.notes[index].claim) { (page.notes[index].why, page.notes[index].checked) = ("", []) }
        return page
    }

    func found(_ whole: Knowledge.Found) -> Knowledge.Found {
        var found = whole
        found.topics = whole.topics.filter { !hidden.contains($0.id) }.map { one in
            var one = one
            if topics.contains(one.id) { one.line = nil }
            return one
        }
        found.claims.removeAll { topics.contains($0.topic.id) && !clean($0.id) }
        found.entries.removeAll { entries.contains($0.id) }
        return found
    }

    func tree(_ whole: Knowledge.Tree) -> Knowledge.Tree {
        guard !items.isEmpty else { return whole }
        func node(_ whole: Knowledge.Node) -> Knowledge.Node {
            var one = whole
            one.topics -= under[whole.id] ?? 0
            one.children = whole.children?.map(node)
            one.list = whole.list?.filter { !hidden.contains($0.id) }
            return one
        }
        var tree = whole
        tree.trunks = whole.trunks.map(node)
        tree.totals.topics -= hidden.count
        tree.totals.items -= min(items.count, whole.totals.items)
        return tree
    }
}

extension KnowledgeStore {
    /// 照现在标着的算一份；一条都没标、标着的都没拆过时是空的，什么都不挡
    func readerGate() throws -> ReaderGate {
        var gate = ReaderGate()
        for row in try database.rows("""
            SELECT COALESCE(i.source, k.source) || '/' || COALESCE(i.source_id, k.source_id) FROM kb_items k LEFT JOIN items i ON i.id = k.item_id
            WHERE k.withheld = 1
            """) { if let key = row[0].text { gate.items.insert(key) } }
        guard !gate.items.isEmpty else { return gate }
        for row in try database.rows("SELECT e.id FROM kb_items k JOIN kb_entries e ON e.item = k.id WHERE k.withheld = 1") {
            if let entry = row[0].text { gate.entries.insert(entry) }
        }
        for row in try database.rows("""
            SELECT DISTINCT c.id, f.parent FROM kb_items k JOIN kb_entries e ON e.item = k.id JOIN kb_sayings s ON s.entry = e.id
              JOIN kb_supports u ON u.saying = s.id JOIN kb_claims c ON c.id = u.claim JOIN kb_nodes f ON f.id = c.facet
            WHERE k.withheld = 1
            """) {
            if let claim = row[0].text { gate.claims.insert(claim) }
            if let topic = row[1].text { gate.topics.insert(topic) }
        }
        for chunk in Self.chunks(gate.claims.sorted()) {
            for row in try database.rows("""
                SELECT DISTINCT s.entry FROM kb_supports u JOIN kb_sayings s ON s.id = u.saying WHERE u.claim IN (\(Self.marks(chunk.count)))
                """, chunk.map(SQLite.Value.text)) { if let entry = row[0].text, !gate.entries.contains(entry) { gate.beside.insert(entry) } }
        }
        var left: Set<String> = []
        for chunk in Self.chunks(gate.topics.sorted()) {
            for row in try database.rows("""
                SELECT DISTINCT c.id, f.parent FROM kb_nodes f JOIN kb_claims c ON c.facet = f.id AND c.gone_at IS NULL
                  JOIN kb_supports u ON u.claim = c.id JOIN kb_sayings s ON s.id = u.saying JOIN kb_entries e ON e.id = s.entry JOIN kb_items k ON k.id = e.item
                WHERE f.parent IN (\(Self.marks(chunk.count))) AND f.gone_at IS NULL AND k.withheld = 0
                """, chunk.map(SQLite.Value.text)) {
                if let claim = row[0].text { gate.open.insert(claim) }
                if let topic = row[1].text { left.insert(topic) }
            }
        }
        for topic in gate.topics.subtracting(left) where try shape[topic] != nil {
            gate.hidden.insert(topic)
            for above in try shape.path(to: topic) { gate.under[above.id, default: 0] += 1 }
        }
        return gate
    }
}
