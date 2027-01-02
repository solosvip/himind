import Foundation

// 聊着整理时替助手先找好的（知识库第 42 张）：他别的收藏里讲同一件事的几条，知识库里最沾边的两页。标了「不给其他 AI 看」的找不到。
extension AssistantHands {
    /// 最多找几条、几页；拿前几条去找，各带多少字
    private static let mostAlike = 12, mostPages = 2, mostAsking = 6, asking = 600

    func near(_ heads: [ReportMaterial], besides: [Int64]) async -> KeepTalk.Found {
        await tools.search.warm()
        var lists: [[Int64]] = [], isReady = true
        for head in heads.prefix(Self.mostAsking) where !Task.isCancelled {
            let about = head.source.title + "\n" + (head.full ?? head.page).prefix(Self.asking)
            let found = await tools.search.like(about, in: .init(source: nil, open: true), limit: Self.mostAlike + besides.count)
            isReady = isReady && found != nil
            lists.append(found ?? [])
        }
        // 各条轮着取
        var had = Set(besides), alike: [Int64] = []
        for rank in 0..<(lists.map(\.count).max() ?? 0) {
            for list in lists where list.indices.contains(rank) && had.insert(list[rank]).inserted { alike.append(list[rank]) }
        }
        alike = Array(alike.prefix(Self.mostAlike))
        do {
            // 讲同一件事的页，引着的就是这几条、或者讲同一件事的几条；没开语义搜索的才照题目找
            var pages = try await library.keepPages(citing: besides, or: alike)
            if pages.isEmpty, !isReady, let title = heads.first?.source.title { pages = try await tools.finder.search(title, wait: false).topics.map(\.id) }
            return .init(near: try await library.keepKeys(alike), pages: Array(pages.prefix(isReady ? Self.mostPages : 1)))
        } catch {
            AgentLog.write("整理收藏：找沾边的时候出错：\(error)")
            return .init()
        }
    }
}

extension Library {
    /// 知识库里引着这几条的页，引得多的在前；heads 是要整理的，引着它的排最前
    func keepPages(citing heads: [Int64], or near: [Int64]) throws -> [String] {
        let first = Set(try heads.compactMap(knowledge.enrolled)), rest = Set(try near.compactMap(knowledge.enrolled))
        let found = try knowledge.shape.all(.topic).compactMap { spot -> (id: String, score: Int)? in
            let score = spot.items.count(where: first.contains) * 100 + spot.items.count(where: rest.contains)
            return score > 0 ? (spot.id, score) : nil
        }
        return found.sorted { ($1.score, $0.id) < ($0.score, $1.id) }.map(\.id)
    }

    /// 一页能放在哪几根主干下面：知识树上有的，和他自己的分类里最上面那一层。home 是 item 的分类，都没有就是「其他」
    func keepTrunks(for item: Int64) throws -> (names: [String], home: String) {
        let all = try database.categories.all(), set = try database.categories.set(of: item), tops = all.filter { $0.parent == nil }
        var had: Set<String> = []
        let names = (try knowledge.shape.trunks().map(\.name) + tops.filter { $0.source == nil || $0.source == set }.map(\.name) + [Self.loose])
            .filter { !$0.isEmpty && had.insert($0).inserted }
        let placed = try database.categories.of([item])[item]?.first.flatMap { id in all.first { $0.id == id } }
        return (names, placed.flatMap { one in tops.first { $0.id == one.parent ?? one.id }?.name } ?? Self.loose)
    }

    private static let loose = "其他"
}
