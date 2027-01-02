import Foundation
import Shared

/// 「收藏里又有几条相关的」（知识库第 42 张）：一起整理过的一页，上回整理以后又存的里面，哪几条在讲同一件事。
/// 打开那一页时拿页名和「以后做什么事」去按意思比，不问 AI、不花钱；先回记着的，算出来和原来不一样再叫窗口重取一回。
/// 没开语义搜索、没算好的说不准，不写
actor KeepMore {
    /// 一页最多说几条；算过的多久以后再算（新存的收藏，它的向量过一会儿才有）
    private static let most = 12, fresh: Duration = .seconds(600)
    /// 以前摆一屏给他点的时候，「以后做什么事用得上」那一块的名字
    private static let uses = "以后用在"

    private struct Known {
        var about: String, items: Set<Int64>, at: ContinuousClock.Instant
        var ids: [Int64]
    }

    private let library: Library
    private let search: SemanticSearch
    private var known: [String: Known] = [:]
    private var looking: [String: Task<Void, Never>] = [:]

    init(library: Library, search: SemanticSearch) { (self.library, self.search) = (library, search) }

    func add(to page: Knowledge.Topic) async -> Knowledge.Topic {
        guard let last = page.rest.together?.first?.at else { return page }
        let scope = ItemPages.Scope(source: nil, search: .init(from: Int64(last.timeIntervalSince1970 * 1_000) + 1), open: true)
        guard let items = try? await library.ids(in: scope), !items.isEmpty else { return page }
        let uses = page.rest.together?.flatMap(\.picked).first { $0.title == Self.uses }?.texts ?? []
        let about = ([page.name] + uses + [page.line ?? ""]).filter { !$0.isEmpty }.joined(separator: "\n")
        var page = page
        let ids = known[page.id]?.ids.filter(items.contains) ?? []
        page.rest.more = ids.isEmpty ? nil : ids
        if let had = known[page.id], had.about == about, had.items == items, .now - had.at < Self.fresh { return page }
        if looking[page.id] == nil { looking[page.id] = Task { [id = page.id] in await self.look(id, about, items, scope, had: ids) } }
        return page
    }

    private func look(_ page: String, _ about: String, _ items: Set<Int64>, _ scope: ItemPages.Scope, had: [Int64]) async {
        defer { looking[page] = nil }
        guard let found = await search.like(about, in: scope, limit: Self.most) else { return }
        known[page] = .init(about: about, items: items, at: .now, ids: found)
        if found != had { await library.changes.recordKnowledge([page]) }
    }

    /// 都算完了（检查用）
    func idle() async { for task in looking.values { await task.value } }
}
