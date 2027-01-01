import Foundation

// 整理一条收藏时替助手找的（知识库第 42 张）：照想到的几件事，在全部收藏里各找一遍；知识树上已经有哪几页。
extension AssistantHands {
    /// 一句话找一遍，各句轮着取，要整理的那几条不算。标了「不给其他 AI 看」的找不到
    func alike(_ asks: [String], besides heads: [Int64]) async -> [KeepRelating.Found] {
        await tools.search.warm()
        var lists: [[(id: Int64, ask: String, text: String?)]] = []
        for ask in asks where !Task.isCancelled {
            do {
                let results = try await tools.search.search(ask, scope: .init(source: nil, open: true), comments: false, patience: .words)
                let texts = Dictionary(results.hits.map { ($0.id, $0.text) }, uniquingKeysWith: { a, _ in a })
                lists.append(results.items.filter { !heads.contains($0.id) }.prefix(10).map { ($0.id, ask, texts[$0.id] ?? nil) })
            } catch { AgentLog.write("整理收藏：在收藏里找的时候出错：\(error)") }
        }
        var had: Set<Int64> = [], picked: [(id: Int64, ask: String, text: String?)] = []
        for rank in 0..<(lists.map(\.count).max() ?? 0) {
            for list in lists where list.indices.contains(rank) && had.insert(list[rank].id).inserted { picked.append(list[rank]) }
        }
        var found: [KeepRelating.Found] = []
        for one in picked.prefix(KeepRelating.mostFound) {
            guard let item = try? await library.keepHeads([one.id]).first else { continue }
            let text = ReportReading.trimmed(item.page, to: KeepRelating.excerpt, topic: one.ask, close: one.text.map { [$0] } ?? [])
            found.append(.init(key: item.source.key, title: item.source.title, author: item.source.author, text: text))
        }
        return found
    }

    /// 已经有的页最多给它看几页；再多就照几件事各找几页
    static let mostPages = 120

    func pages(near asks: [String]) async -> [KeepRelating.Page] {
        do {
            let all = try await library.keepPages()
            guard all.count > Self.mostPages else { return all }
            var near: Set<String> = []
            for ask in asks { near.formUnion(try await tools.finder.search(ask, wait: false).topics.prefix(8).map(\.id)) }
            return all.filter { near.contains($0.id) }
        } catch {
            AgentLog.write("整理收藏：没取到知识树上已经有的页：\(error)")
            return []
        }
    }
}

extension Library {
    /// 知识树上的页，AI 看得到的
    func keepPages() throws -> [KeepRelating.Page] {
        let hidden = try knowledge.readerGate().hidden, spots = try knowledge.shape.all(.topic).filter { !hidden.contains($0.id) }.sorted { $0.id < $1.id }
        return try knowledge.topicRows(spots).map { .init(id: $0.id, name: $0.name, line: $0.line ?? "") }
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
