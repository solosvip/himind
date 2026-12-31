import Foundation

// 待归类：没地方放的一摞，旁边写上树上和它最近的一根主干或分支（「放到「某某」下面」那颗按钮）。
// 拿存着的向量比，不为它把向量模型叫起来；没开语义搜索、还没算好的不写。
extension KnowledgeFinder {
    /// 只给前几摞找
    private static let nearStacks = 8

    func waiting(offset: Int, limit: Int) async throws -> Knowledge.Waiting {
        var found = try await library.withKnowledge { try $0.waiting(offset: offset, limit: limit) }
        guard !found.stacks.isEmpty, await setup.usable() else { return found }
        do {
            try await catchUp()
            for index in found.stacks.indices.prefix(Self.nearStacks) {
                found.stacks[index].near = try await limb(near: found.stacks[index].pages.map(\.id))
            }
        } catch {
            AgentLog.write("待归类：没找出放在哪根主干下面合适：\(error)")
        }
        return found
    }

    /// 几页各看树上和它最像的那个主题在哪：过半在同一个分支的，放那个分支；不然放最多的那根主干
    private func limb(near pages: [String]) async throws -> Knowledge.Place? {
        let gists = try await library.knowledgeGists(of: pages, dimensions: await setup.dimensions())
        guard !gists.isEmpty else { return nil }
        let matches = try await nearest(gists, paragraphs: false, limit: Self.candidates)
        let things = try await library.knowledgeThings(Array(Set(matches.joined().map(\.item))))
        let likest = matches.map { row in row.compactMap { things[$0.item].flatMap { $0.key.kind == .topic ? $0.key.id : $0.topic } } }
        return try await library.withKnowledge { try $0.limb(holding: likest) }
    }
}

extension KnowledgeStore {
    /// likest：一页一排，和它像的主题，最像的在前
    func limb(holding likest: [[String]]) throws -> Knowledge.Place? {
        var branches: [String: Int] = [:], trunks: [(id: String, times: Int)] = []
        for row in likest {
            let path = try row.lazy.compactMap { try? self.shape.path(to: $0) }.first { $0.first?.kind == .trunk } ?? []
            guard let trunk = path.first else { continue }
            if let at = trunks.firstIndex(where: { $0.id == trunk.id }) { trunks[at].times += 1 } else { trunks.append((trunk.id, 1)) }
            if path.count > 1, path[1].kind == .branch { branches[path[1].id, default: 0] += 1 }
        }
        let branch = branches.first { $0.value * 2 > likest.count }?.key
        return try (branch ?? trunks.max { $0.times < $1.times }?.id).flatMap(place)
    }

    func facetNames(of topic: String) throws -> [String] {
        try rows(.nodes, "WHERE parent = ? AND kind = 'facet' AND gone_at IS NULL ORDER BY position, id", [.text(topic)]).compactMap { $0["name"] }
    }
}
