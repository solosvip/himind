import Foundation
import Shared

// 其他 AI 打开知识库的一页（知识库第 37 张）：拿名字、别的叫法认是哪一页；哪几条收藏提到它、还没写进来。
// 只剩「不给其他 AI 看」的收藏撑着的页、只有它们这么叫过的叫法，一律当没有。
extension Library {
    /// 叫这个名字、有这个叫法的几页
    func readerPages(named name: String) throws -> [Knowledge.Place] {
        let key = PageNames.key(name)
        guard !key.isEmpty else { return [] }
        var seen: Set<String> = []
        return try openNames().filter { PageNames.key($0.name) == key && seen.insert($0.page).inserted }.compactMap { try knowledge.place($0.page) }
    }

    /// 一句话里写着名字的几页，长的名字在前
    func readerPages(in query: String) throws -> [String] {
        var seen: Set<String> = []
        return PageNames(try openNames()).counts(in: query).map(\.name).sorted { ($0.text.count, $1.text) > ($1.text.count, $0.text) }
            .flatMap(\.pages).filter { seen.insert($0).inserted }
    }

    private func openNames() throws -> [(page: String, name: String)] {
        let gate = try knowledge.readerGate()
        return try knowledge.names().filter { !gate.hidden.contains($0.page) && gate.aliases[$0.page]?.contains($0.name) != true }
    }

    /// 写着这一页的名字、它自己和归在它下面的几页都没用到的收藏，新存的在前；more 是还有没列的
    func readerMentions(of page: Knowledge.Topic, most: Int) throws -> (items: [WindowAPI.Item], more: Bool) {
        // 一个字的名字哪儿都撞得上，不拿它找
        let parts = try ([page.name] + (page.aliases ?? [])).filter { PageNames.key($0).count > 1 }
            .compactMap { try database.search.condition(ItemSearch.words($0))?.list }
        guard !parts.isEmpty else { return ([], false) }
        let pages = [page.id] + (page.below ?? []).map(\.id)
        let ids = try knowledge.database.rows("""
            SELECT id FROM items WHERE trashed_at IS NULL AND withheld = 0 AND needs_completion = 0
              AND (\(parts.map { "(\($0.sql))" }.joined(separator: " OR ")))
              AND NOT EXISTS (SELECT 1 FROM kb_items k JOIN kb_sources o ON o.item = k.id JOIN kb_places p ON p.claim = o.claim
                JOIN kb_nodes f ON f.id = p.facet WHERE k.item_id = items.id AND f.parent IN (\(KnowledgeStore.marks(pages.count))))
            ORDER BY saved_at DESC, id DESC LIMIT \(Self.mentionsLooked)
            """, parts.flatMap(\.values) + pages.map(SQLite.Value.text)).compactMap { $0[0].integer }
        // 按字找的认不出整个词：「小红」撞上「小红书」、「Go」撞上「Google」，回去认一遍
        let names = PageNames(try knowledge.names()), bodies = try database.search.bodies(ids)
        let found = ids.lazy.filter { id in names.counts(in: bodies[id] ?? "").contains { $0.name.pages.contains(page.id) } }.prefix(most + 1)
        return (try lookup(Array(found.prefix(most))), found.count > most)
    }

    private static let mentionsLooked = 60
}
