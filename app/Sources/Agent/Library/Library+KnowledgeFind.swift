import Foundation

// 知识库「找」在资料库这一头（工单 知识库 06）：索引（KnowledgeIndex）跟着知识库走，算好的向量存回去，搜的时候读出来。
extension Library {
    /// 索引跟知识库对一遍，再重做最多 limit 样。回 true 是还有没做完的：分批做，整个重做时别让别的请求排着干等
    @discardableResult
    func knowledgeFindStep(_ limit: Int = 300) throws -> Bool {
        try knowledgeIndex.healing(false) {
            let head = try knowledge.findHead()
            if let mark = try knowledgeIndex.mark(), mark.seq <= head.seq, try knowledge.findFollows(mark) {
                if mark != head {
                    let keys = try knowledge.findChanged(after: mark.seq) { try knowledgeIndex.owners(of: $0) }
                    try knowledgeIndex.enqueue(keys, at: head)
                }
            } else {
                try knowledgeIndex.restart(knowledge.findKeys(), at: head)
            }
            let keys = try knowledgeIndex.todo(limit)
            try knowledgeIndex.database.transaction {
                for key in keys { try knowledgeIndex.apply(key, knowledge.findDoc(key)) }
            }
            return keys.count == limit
        }
    }

    /// 按字找：这一种里最像的几样（索引里的号）
    func knowledgeMatches(_ q: String, kind: KnowledgeIndex.Kind, limit: Int, singles: Bool) throws -> (numbers: [Int64], named: Int) {
        try knowledgeIndex.matches(q, kind: kind, limit: limit, singles: singles)
    }

    /// 字里整句写着它的几样（索引里的号）
    func knowledgeWriting(_ q: String, kind: KnowledgeIndex.Kind, limit: Int) throws -> [Int64] {
        try knowledgeIndex.writing(q, kind: kind, limit: limit)
    }

    // MARK: 找旧页（KnowledgeFinder+Past.swift）

    /// 拿一整份字按字找（KnowledgeIndex+Telling.swift）
    func knowledgeTelling(_ text: String, kind: KnowledgeIndex.Kind, limit: Int) throws -> [String] {
        let numbers = try knowledgeIndex.telling(text, kind: kind, limit: limit), things = try knowledgeIndex.things(numbers)
        return numbers.compactMap { things[$0]?.key.id }
    }

    /// 这条收藏的正文存进来时算好的向量；还没算、正文又变过等着重算的是空的
    func semanticVectors(of item: Int64) throws -> [[Float]] {
        guard try !semanticIndex.queuedItems().contains(item), let first = try semanticIndex.passages(of: item).first(where: { $0.vector != nil })?.vector
        else { return [] }
        let all = try semanticIndex.matrix(of: [item], dimensions: first.count / MemoryLayout<Float16>.size)
        return (0..<all.count).filter { all.kinds[$0] == 0 && !all.comments[$0] }.map { index in
            all.vectors[(index * all.dimensions)..<((index + 1) * all.dimensions)].map(Float.init)
        }
    }

    /// 这几句说法在哪几页
    func knowledgeHomes(_ claims: [String]) throws -> [String: [String]] { try knowledge.homes(of: claims) }

    /// 名字、别的叫法写在这份里的几页，最认得出的在前：写得多的、写在标题里的在前，库里到处都有的名字（「AI」）往后
    func knowledgeNamed(title: String, _ text: String) throws -> [String] {
        let names = PageNames(try knowledge.names()), topped = Set(names.counts(in: title).map(\.name.text))
        var scores: [String: Double] = [:]
        for (name, times) in names.counts(in: title + "\n" + text) {
            let seen = try knowledgeIndex.written(name.text)
            let weight = (1 + log(Double(times))) * (topped.contains(name.text) ? 2 : 1) * seen
            for page in name.pages { scores[page, default: 0] += weight }
        }
        return scores.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    /// 找到的几页旧的、几条旧的，写成给 AI 看的
    func knowledgePast(pages: [String], best: [String]) throws -> [KnowledgeStore.PastPage] { try knowledge.past(pages: pages, best: best, timeZone) }
    /// 整页都要：一页几百条的也装得下
    func knowledgeWhole(pages: [String], best: [String]) throws -> [KnowledgeStore.PastPage] {
        try knowledge.past(pages: pages, best: best, most: 400, room: 36_000, timeZone)
    }
    func knowledgePast(claims: [String]) throws -> [KnowledgeStore.PastClaim] { try knowledge.past(claims, timeZone) }

    func knowledgeThings(_ numbers: [Int64]) throws -> [Int64: (key: KnowledgeIndex.Key, topic: String?)] {
        try knowledgeIndex.things(numbers)
    }

    func knowledgeHits(topics: [String], claims: [String], entries: [String]) throws -> Knowledge.Found {
        try knowledge.findHits(topics: topics, claims: claims, entries: entries)
    }

    /// 一个主题的一页，连它的「相关资源」。dimensions 是一段向量几个数，nil 是没开语义搜索；分数照 scale 换算
    func knowledgePage(_ asked: String, dimensions: Int?, scale: VectorScale = .same) throws -> Knowledge.Topic {
        var page = try knowledgeTopic(asked)
        let all = try knowledge.useful(on: page)
        let near = try dimensions.map { try knowledgeIndex.likeness(of: page.id, facets: page.facets.map(\.name), to: all.map(\.entry), dimensions: $0) }?
            .mapValues { scale($0) }
        // 一起整理时写的那份（KnowledgeStore.handy）在最前面
        let uses = (page.uses ?? []) + (try knowledge.uses(KnowledgeFinder.picked(all, near ?? [:])) ?? [])
        page.rest.uses = uses.isEmpty ? nil : uses
        return page
    }

    // MARK: 向量

    /// 这几页各讲的是什么（算好了的才有）
    func knowledgeGists(of topics: [String], dimensions: Int) throws -> [[Float]] {
        try topics.compactMap { id in
            let facets = try knowledge.shape[id] == nil ? [] : knowledge.facetNames(of: id)
            return try knowledgeIndex.gist(of: id, facets: facets, dimensions: dimensions)
        }
    }

    /// 主题的头两段、条目的头一段算好了，「相关资源」可能就多出几样：开着主题页的窗口重取。
    /// maker 是算的时候找的谁：算到一半换了人的不存
    func storeKnowledgeVectors(_ computed: [(piece: KnowledgeIndex.Waiting, vector: Data)], by maker: String?) throws {
        guard try vectorSource().maker == maker else { return }
        try knowledgeIndex.store(computed)
        let heads = try knowledgeIndex.things(computed.filter { $0.piece.seq < 2 }.map(\.piece.thing)).values.map(\.key)
        changes.recordKnowledge(heads.filter { $0.kind != .claim }.map(\.id).sorted())
    }

    func knowledgeHasVectors() throws -> Bool {
        try knowledgeIndex.anyVector()
    }

    /// 内存里那一整块怎么跟上索引（同 semanticRefresh）
    func knowledgeRefresh(since: Int, had dimensions: Int, want wanted: Int) throws -> SemanticMatrix.Refresh {
        if since == knowledgeIndex.generation, dimensions == wanted { return .same }
        if dimensions == wanted, let changed = knowledgeIndex.changed(since: since) {
            return .changed(changed, try knowledgeIndex.matrix(of: changed, dimensions: wanted))
        }
        return .whole(try knowledgeIndex.matrix(dimensions: wanted))
    }

    /// 换过模型的向量不要了（bytes 是一段现在几个字节）；nil 是全不要
    func dropKnowledgeVectors(otherThan bytes: Int?) throws {
        try knowledgeIndex.dropVectors(otherThan: bytes)
    }
}
