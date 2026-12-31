import Foundation

// 算好的全部几段在内存里的一整块（搜索第 05 张，规格：存好的向量整块放进内存直接比，6.9 万段约 35 毫秒，不用专门的向量数据库）。
// 向量是模型算出来就归一化了的（embedding_service.py 的 normalize_embeddings），两段多像就是两串数对应相乘再加起来（余弦）。
// 存成半精度省一半内存，比的时候换成单精度一边乘一边加；几万段以上分几份同时比。
// 一条收藏几段都像时取最像的那段（规格「同一条收藏几段命中取最像的那段」）；「含评论」不勾时评论那几段不比；
// 只比要的那一种：字、图片、视频画面（kind，同 SemanticIndex 的 kind 列，搜索第 07 张）。
struct SemanticMatrix: Sendable {
    let dimensions: Int
    /// 每一段是哪条收藏的（换掉了的是 gone）、它的第几段、是不是评论、是字还是哪种画面（Contents.Media.Kind.code）
    private(set) var items: [Int64]
    private(set) var seqs: [Int32]
    private(set) var comments: [Bool]
    private(set) var kinds: [UInt8]
    /// 一段接一段，每段 dimensions 个数
    private(set) var vectors: [Float16]
    /// 从语义索引读出来时它改到第几回了（SemanticIndex.generation）
    private(set) var generation: Int
    /// 换掉了的几段：先只标上 gone（不挪动几百 MB），攒多了再整块挤一回
    private var gone = 0

    static let empty = SemanticMatrix(dimensions: 0, items: [], seqs: [], comments: [], kinds: [], vectors: [], generation: -1)
    private static let goneItem: Int64 = -1

    /// kinds 不给是全是字
    init(dimensions: Int, items: [Int64], seqs: [Int32], comments: [Bool], kinds: [UInt8]? = nil, vectors: [Float16], generation: Int) {
        self.dimensions = dimensions
        self.items = items
        self.seqs = seqs
        self.comments = comments
        self.kinds = kinds ?? Array(repeating: 0, count: items.count)
        self.vectors = vectors
        self.generation = generation
    }

    var count: Int { items.count }

    /// 这条收藏的第一段（拿它去和别的比）；没有是 nil
    func vector(of item: Int64) -> [Float]? {
        items.firstIndex(of: item).map { index in vectors[(index * dimensions)..<((index + 1) * dimensions)].map(Float.init) }
    }

    /// 怎么跟上语义索引（Library.semanticRefresh）
    enum Refresh: Sendable {
        /// 没改过
        case same
        /// 这几条改过了，它们现在的几段
        case changed(Set<Int64>, SemanticMatrix)
        /// 整块重读的
        case whole(SemanticMatrix)
    }

    struct Match: Equatable, Sendable {
        var item: Int64
        /// 最像的是第几段
        var seq: Int64
        var score: Float
    }

    /// 这几条改过了：它们原来的几段不要了，换上 fresh 里它们现在的（一段都没有了的就没了）。
    /// 存一条只换这一条，不把几万段整块重读（规格：之后几乎立刻出来）
    mutating func replace(_ changed: Set<Int64>, with fresh: SemanticMatrix) {
        precondition(fresh.dimensions == dimensions || fresh.count == 0)
        for index in items.indices where changed.contains(items[index]) {
            items[index] = Self.goneItem
            gone += 1
        }
        items += fresh.items
        seqs += fresh.seqs
        comments += fresh.comments
        kinds += fresh.kinds
        vectors += fresh.vectors
        generation = fresh.generation
        if gone * 4 > count { squeeze() }
    }

    /// 标了 gone 的几段整块挤掉
    private mutating func squeeze() {
        let keep = items.indices.filter { items[$0] != Self.goneItem }
        var packed = [Float16]()
        packed.reserveCapacity(keep.count * dimensions)
        for index in keep { packed += vectors[(index * dimensions)..<((index + 1) * dimensions)] }
        items = keep.map { items[$0] }
        seqs = keep.map { seqs[$0] }
        comments = keep.map { comments[$0] }
        kinds = keep.map { kinds[$0] }
        vectors = packed
        gone = 0
    }

    /// 每条收藏最像的那段，从最像往下排，最多 limit 条；只比 media 这一种（不给是字）；
    /// among 是范围里的那几条（先照范围过一遍再挑，范围小时也挑得满）
    func best(_ query: [Float], comments withComments: Bool, media: Contents.Media.Kind? = nil, among allowed: Set<Int64>? = nil, limit: Int) -> [Match] {
        guard query.count == dimensions, dimensions > 0, count > 0 else { return [] }
        let kind = Contents.Media.Kind.code(media)
        let scores = self.scores(query)
        var best: [Int64: Match] = [:]
        for index in 0..<count where items[index] != Self.goneItem && kinds[index] == kind && (withComments || !comments[index]) {
            if let allowed, !allowed.contains(items[index]) { continue }
            let score = scores[index]
            if let had = best[items[index]], had.score >= score { continue }
            best[items[index]] = Match(item: items[index], seq: Int64(seqs[index]), score: score)
        }
        return best.values.sorted { $0.score != $1.score ? $0.score > $1.score : $0.item > $1.item }.prefix(limit).map { $0 }
    }

    /// allowed 里有字可比的是哪几条（评论不算）
    func written(among allowed: Set<Int64>) -> Set<Int64> {
        var found: Set<Int64> = []
        for index in 0..<count where kinds[index] == 0 && !comments[index] && allowed.contains(items[index]) { found.insert(items[index]) }
        return found
    }

    /// 每一段和 query 多像
    private func scores(_ query: [Float]) -> [Float] {
        var scores = [Float](repeating: 0, count: count)
        let parts = count < 20_000 ? 1 : ProcessInfo.processInfo.activeProcessorCount
        let size = (count + parts - 1) / parts
        scores.withUnsafeMutableBufferPointer { out in
            let out = UnsafeMutableSendable(out)
            vectors.withUnsafeBufferPointer { stored in
                query.withUnsafeBufferPointer { asked in
                    nonisolated(unsafe) let stored = stored, asked = asked  // 只读，几条线一起读没事
                    DispatchQueue.concurrentPerform(iterations: parts) { part in
                        let range = (part * size)..<min(count, (part + 1) * size)
                        for index in range {
                            out.buffer[index] = Self.dot(stored, from: index * dimensions, asked)
                        }
                    }
                }
            }
        }
        return scores
    }

    /// 一段（半精度）和 query（单精度）对应相乘再加起来：一次 8 个数
    private static func dot(_ stored: UnsafeBufferPointer<Float16>, from start: Int, _ query: UnsafeBufferPointer<Float>) -> Float {
        let n = query.count
        guard let stored = stored.baseAddress, let asked = query.baseAddress else { return 0 }
        let a = UnsafeRawPointer(stored + start)
        let b = UnsafeRawPointer(asked)
        var sum = SIMD8<Float>.zero
        var i = 0
        while i + 8 <= n {
            let x = SIMD8<Float>(a.loadUnaligned(fromByteOffset: i * MemoryLayout<Float16>.size, as: SIMD8<Float16>.self))
            let y = b.loadUnaligned(fromByteOffset: i * MemoryLayout<Float>.size, as: SIMD8<Float>.self)
            sum = sum.addingProduct(x, y)
            i += 8
        }
        var total = sum.sum()
        while i < n {
            total += Float(stored[start + i]) * asked[i]
            i += 1
        }
        return total
    }
}

/// 几份同时往同一块结果里写（各写各的格子，不重叠）
private struct UnsafeMutableSendable: @unchecked Sendable {
    let buffer: UnsafeMutableBufferPointer<Float>
    init(_ buffer: UnsafeMutableBufferPointer<Float>) { self.buffer = buffer }
}

extension [SemanticMatrix.Match] {
    /// 接口算的，分数换算到本机模型那把尺子上（VectorScale）；先后不变
    func scaled(_ scale: VectorScale) -> Self {
        scale == .same ? self : map { .init(item: $0.item, seq: $0.seq, score: scale($0.score)) }
    }
}
