import Foundation

// 一个主题的「相关资源」按意思挑（工单 知识库 22）。
// 主题拿名称和那一句话（两段向量加起来），条目拿最前面那一段（标题加摘要），比的都是一段对一段，和拿一句问话去找不是一把尺。
extension KnowledgeFinder {
    /// 多像才列：和这一页用到的收藏是同一条拆出来的，沾边的机会大，线低一点；别处的要更像。宁可少列。
    /// 拿真模型（Qwen3-VL-Embedding-2B）量的，主题和条目都是编的，60 对该配上的、其余都是不相干的：0.75 列得出一半，列出来的 31 对里 30 对是对的；
    /// 降到 0.72 只剩四分之三是对的。另拿 26 份写法各不相同的条目去比不相干的主题，最高 0.726。
    /// 写作方法的标题像在下指令，和「怎么给 AI 派活」一类的主题天生就近，光按意思不准：它的话长在哪一页就列在哪一页。换了向量模型要重新量
    static let besideLine: Float = 0.68, apartLine: Float = 0.75

    /// 一个主题的一页，连它的「相关资源」。没开语义搜索、还没算好的，只列有话长在这一页的
    nonisolated func topic(_ id: String) async throws -> Knowledge.Topic {
        try await library.knowledgePage(id, dimensions: setup.usable() ? await setup.dimensions() : nil, scale: setup.scales().alike)
    }

    /// 够得上的几个：有话长在这一页的在前，照页上的先后；别的从最像往下
    static func picked(_ all: [KnowledgeStore.Useful], _ likeness: [String: Float]) -> [KnowledgeStore.Useful] {
        all.compactMap { one -> (first: Int, score: Float, one: KnowledgeStore.Useful)? in
            let score = likeness[one.entry] ?? -1
            return switch one.tie {
            case .here(let at): (at, 0, one)
            case .beside: score >= besideLine ? (.max, score, one) : nil
            case .apart: score >= apartLine ? (.max, score, one) : nil
            }
        }.enumerated().sorted { a, b in
            if a.element.first != b.element.first { return a.element.first < b.element.first }
            return a.element.score == b.element.score ? a.offset < b.offset : a.element.score > b.element.score
        }.map(\.element.one)
    }
}
