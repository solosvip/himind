import Foundation
import Shared

// 相近的项目（RelatedAPI，GitHub这条线第 10 张）：每个项目拿最前面那一段字比，那段里是名字、中文介绍、简介、话题和说明书的开头（GitHubContents），
// 说的就是它是干什么的；说明书后面讲怎么装、怎么配的那些段个个都像，不比。
// 每点开一个现读一遍：三千个项目约十毫秒，不用在内存里留一份。没打开语义搜索的不列，和按意思搜一个规矩。
struct RelatedProjects: Sendable {
    /// 多像才算像。2026-12-24 拿 107 个公开项目试的（十六个话题各取星多的几个，照上面那段算，向量模型是 Qwen3-VL-Embedding-2B）：
    /// 不同话题的两个，百分之九十九在 0.68 以下；定在 0.68，每个平均列得出三个，列出来的近九成是同一类，剩下的多半也沾边
    /// （转 PDF 的和 Markdown 编辑器）。低到 0.66，每六个里有一个不相干；高到 0.70，四分之一的项目一个都列不出来。
    /// 写没写中文介绍都是这条线。换了向量模型要重新试
    static let enough: Float = 0.68

    let library: Library
    let setup: SemanticSetup

    func find(_ id: Int64) async throws -> [WindowAPI.Item] {
        guard await setup.usable() else { return [] }
        let heads = try await library.projectHeads(dimensions: await setup.dimensions()), scale = await setup.scales().alike
        guard let own = heads.vector(of: id) else { return [] }
        let near = heads.best(own, comments: false, limit: RelatedAPI.most + 1).scaled(scale).filter { $0.item != id && $0.score >= Self.enough }
        let order = near.prefix(RelatedAPI.most).map(\.item)
        let rows = Dictionary(try await library.lookup(order).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return order.compactMap { rows[$0] }
    }
}

extension Library {
    /// 收着的 GitHub 项目（废纸篓里的不算）各自最前面那一段，算好了的才有
    func projectHeads(dimensions: Int) throws -> SemanticMatrix {
        try semanticIndex.heads(of: try ids(in: ItemPages.Scope(source: Source.github.id)), dimensions: dimensions)
    }
}
