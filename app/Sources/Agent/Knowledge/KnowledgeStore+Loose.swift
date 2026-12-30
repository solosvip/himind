import Foundation

// 读：树上没地方放的几页（照 AI 想放的地方收成一摞一摞）、可能是同一样东西的两页。都等用户点头，点以前不动。
// 哪两页像是同一样，是读收藏时定的（StudyDraft）：照名字、别的叫法、「是什么」按字和按意思找出来的旧页给 AI 看，由它说像不像，这里只列。
extension KnowledgeStore {
    /// 自己上不了树的几摞，有新页的在前
    func stacks() throws -> [Knowledge.Waiting.Stack] {
        var stacks: [(key: String, name: String?, heaps: [KnowledgeLoose.Heap])] = []
        for heap in try KnowledgeLoose(database).heaps() {
            let name: String?
            if case .words(let words)? = heap.aim { name = words } else { name = nil }
            let key = name.map(PageNames.key) ?? ""
            if let at = stacks.firstIndex(where: { $0.key == key }) { stacks[at].heaps.append(heap) } else { stacks.append((key, name, [heap])) }
        }
        func latest(_ heaps: [KnowledgeLoose.Heap]) -> Int { heaps.map(\.latest).max() ?? 0 }
        return try stacks.sorted { latest($0.heaps) > latest($1.heaps) }.map { stack in
            let pages = try stack.heaps.compactMap { heap in try waitingPage(heap.top, with: heap.pages) }
            return .init(id: pages.first?.id ?? "", name: stack.name, why: KnowledgeWording.homeless(stack.name), pages: pages)
        }.filter { !$0.pages.isEmpty }
    }

    func stackCount() throws -> Int {
        Set(try KnowledgeLoose(database).heaps().map { heap in
            if case .words(let words)? = heap.aim { return PageNames.key(words) }
            return ""
        }).count
    }

    /// with：没上树、要跟着它走的几页；已经挂在它们下面的也算
    private func waitingPage(_ id: String, with pages: [String] = []) throws -> Knowledge.Waiting.Page? {
        guard let spot = try shape[id], let row = try topicRows([spot]).first else { return nil }
        let all = Set(try ([id] + pages).flatMap { try shape.topics(under: $0).map(\.id) }), path = try shape.path(to: id).map(\.name)
        return .init(id: id, name: row.name, line: row.line, items: row.items, below: all.count - 1, path: path.isEmpty ? nil : path)
    }

    static let maybes = "SELECT id, maybe, maybe_why FROM kb_nodes WHERE maybe IS NOT NULL AND kind = 'topic' AND gone_at IS NULL ORDER BY created_at DESC, id"

    /// 可能是同一样的几对：并掉了的跟过去，已经是同一页的、用户说过不是的不列，一对只列一回
    func twinPairs() throws -> [(from: String, into: String, why: String?)] {
        var seen: Set<Set<String>> = []
        return try database.rows(Self.maybes).compactMap { row in
            guard let from = row[0].text, let into = try row[1].text.flatMap(home), try shape[into]?.kind == .topic, from != into else { return nil }
            guard try !areApart(from, into), seen.insert([from, into]).inserted else { return nil }
            return (from, into, row[2].text)
        }
    }

    func twins() throws -> [Knowledge.Waiting.Twin] {
        try twinPairs().compactMap { pair in
            let pages = try [pair.from, pair.into].compactMap { try waitingPage($0) }
            return pages.count == 2 ? .init(pages: pages, why: pair.why) : nil
        }
    }

    private func areApart(_ a: String, _ b: String) throws -> Bool {
        func said(_ one: String, _ other: String) throws -> Bool {
            let mine = try database.rows("SELECT mine FROM kb_nodes WHERE id = ?", [.text(one)]).first?[0].text
            return try KnowledgeTurn.apart(["mine": mine.map(SQLite.Value.text) ?? .null]).contains { try home($0) == other }
        }
        return try said(a, b) || said(b, a)
    }
}
