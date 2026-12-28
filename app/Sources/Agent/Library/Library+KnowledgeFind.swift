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

    func knowledgeThings(_ numbers: [Int64]) throws -> [Int64: (key: KnowledgeIndex.Key, topic: String?)] {
        try knowledgeIndex.things(numbers)
    }

    func knowledgeHits(topics: [String], claims: [String], entries: [String]) throws -> Knowledge.Found {
        try knowledge.findHits(topics: topics, claims: claims, entries: entries)
    }

    // MARK: 向量

    func knowledgeWaiting(_ limit: Int) throws -> [KnowledgeIndex.Waiting] {
        try knowledgeIndex.waiting(limit)
    }

    func storeKnowledgeVectors(_ computed: [(piece: KnowledgeIndex.Waiting, vector: Data)]) throws {
        try knowledgeIndex.store(computed)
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
