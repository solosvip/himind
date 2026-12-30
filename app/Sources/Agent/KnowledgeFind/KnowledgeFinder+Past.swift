import Foundation

// 新存进来一份，找库里可能有关的旧页、旧说法（工单 知识库 34）。三样一起找：名字和别的叫法、按字、按意思，各排各的名次再合。
// 不划「多像才算」的线：最像的前几名都给 AI 看，是不是一回事由它判。
// - 读以前：拿标题和全文找旧页（pages(for:)）。
// - 读完：新写的几条都是整理过的整句，各拿去再找几条最像的；新起的名字也拿去认一遍（pages 和 claims）。
// - 一条变了：拿它找全库最像的二十条（claims(like:)）。
// 按意思那一路先等向量模型起来，等过 patience 就这一回不用它，记一笔，不拦着读。
extension KnowledgeFinder {
    /// 找到的几样（号），最像的在前
    struct Past: Equatable, Sendable {
        var ids: [String]
        /// 这一回没用上按意思那一路：没开语义搜索、一段向量都还没有、模型没起来
        var wordsOnly = false
    }

    /// 三路各自的名次；合的时候各占多少在下面
    struct Ways: Equatable, Sendable {
        var named: [String] = []
        var words: [String] = []
        /// 按字找到的说法，在哪几页
        var written: [String] = []
        /// nil 是没用上
        var meaning: [String]?
    }

    static let pastPages = 12, pastSimilar = 20
    /// 三路各拿这么多名去合
    private static let pastPool = 60
    /// 现算向量时一份最多切几段；超过 longText 个字的一段也切长些。存进来时算好的那些不用再等，多拿几段
    private static let longText = 6000, mostParts = 48, mostReady = 240

    // MARK: 找旧页

    /// 标题和全文 → 最像的几页。item 是它在资料库里的号：存进来时算过的向量直接用，不再算一遍
    func pages(for title: String, _ text: String, item: Int64? = nil, patience: Duration = .seconds(180)) async throws -> Past {
        var vectors: [[Float]] = []
        if let item { vectors = try await library.semanticVectors(of: item) }
        let ways = try await pageWays(title, text, vectors: vectors, patience: patience)
        let order = Self.fused([(ways.named, 1), (ways.words, 1), (ways.written, 1), (ways.meaning ?? [], Self.meaningWeight)])
        return Past(ids: Array(order.prefix(Self.pastPages)), wordsOnly: ways.meaning == nil)
    }

    func pageWays(_ title: String, _ text: String, vectors: [[Float]] = [], patience: Duration) async throws -> Ways {
        let whole = title + "\n" + text
        guard !FindWords.plain(whole).isEmpty else { return Ways() }
        try await catchUp()
        let near = await close(patience) { finder in
            if !vectors.isEmpty { return Self.spread(vectors, Self.mostReady) }
            return try await finder.setup.vectors(Self.parts(title, text), instruction: Self.placeInstruction)
        }.map(Self.together)
        let words = try await library.knowledgeTelling(whole, kind: .topic, limit: Self.pastPool)
        let claims = try await library.knowledgeTelling(whole, kind: .claim, limit: Self.pastPool * 3)
        let homes = try await library.knowledgeHomes(claims + (near ?? []).compactMap { $0.kind == .claim ? $0.id : nil })
        return Ways(named: try await library.knowledgeNamed(title: title, text), words: words,
                    written: Self.firsts(claims.flatMap { homes[$0] ?? [] }),
                    meaning: near.map { near in Self.firsts(near.flatMap { $0.kind == .topic ? [$0.id] : homes[$0.id] ?? [] }) })
    }

    // MARK: 找旧说法

    /// 几句说法各自最像的 each 条旧的，合在一起；第一条说法最像的、第二条说法最像的……这样排。except 里的不算
    func claims(like texts: [String], each: Int, except: Set<String> = [], patience: Duration = .seconds(180)) async throws -> Past {
        let texts = texts.filter { !FindWords.plain($0).isEmpty }
        guard !texts.isEmpty else { return Past(ids: []) }
        try await catchUp()
        let near = await close(patience) { try await $0.setup.vectors(texts, instruction: Self.placeInstruction) }
        var rows: [[String]] = []
        for (index, text) in texts.enumerated() {
            let words = try await library.knowledgeTelling(text, kind: .claim, limit: Self.pastPool)
            let meaning = near?[index].map(\.key).filter { $0.kind == .claim }.prefix(Self.pastPool).map(\.id) ?? []
            let order = Self.fused([(words, 1), (meaning, Self.meaningWeight)]).filter { !except.contains($0) }
            let homes = try await library.knowledgeHomes(order)
            rows.append(Array(order.filter { homes[$0] != nil }.prefix(each)))
        }
        return Past(ids: Self.firsts((0..<each).flatMap { rank in rows.compactMap { $0.indices.contains(rank) ? $0[rank] : nil } }), wordsOnly: near == nil)
    }

    // MARK: 按意思

    typealias Near = (key: KnowledgeIndex.Key, score: Float)

    /// 几段话合在一起看，最像的几样：一样东西照它最像的那一段算
    private static func together(_ near: [[Near]]) -> [KnowledgeIndex.Key] {
        var best: [KnowledgeIndex.Key: Float] = [:]
        for one in near.joined() { best[one.key] = max(best[one.key] ?? -1, one.score) }
        return best.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.id < $1.key.id }.map(\.key)
    }

    /// 几段话（vectors 给它们的向量）各自最像的几样。用不上（没开、一段都没算好、等过了头、出错）是 nil，只记日志
    private func close(_ patience: Duration, _ vectors: @escaping @Sendable (KnowledgeFinder) async throws -> [[Float]]) async -> [[Near]]? {
        do {
            guard await setup.usable() else { return nil }
            let found = try await Deadline.within(patience) {
                // 上一份刚写的几条还没算向量：先补上，不然挨着存的两份互相找不到
                await self.fill(most: 400)
                guard try await self.library.knowledgeHasVectors() else { return [[SemanticMatrix.Match]]() }
                return try await self.nearest(vectors(self), paragraphs: false, limit: Self.candidates)
            }
            guard let found else {
                AgentLog.write("找旧页：向量模型等了 \(patience) 还没起来，这一回只按名字和字找")
                return nil
            }
            guard !found.isEmpty else { return nil }
            let things = try await library.knowledgeThings(Array(Set(found.joined().map(\.item))))
            return found.map { $0.compactMap { match in things[match.item].map { ($0.key, match.score) } } }
        } catch {
            AgentLog.write("找旧页：按意思那一路没成，这一回只按名字和字找：\(error)")
            return nil
        }
    }

    /// 全文切成去算向量的几段，标题单独一段
    static func parts(_ title: String, _ text: String) -> [String] {
        let whole = Passages.split(text)
        let body = text.count > longText ? whole : Passages.shortened(whole.map { .init(text: $0) }).map(\.text)
        return spread([title].filter { !FindWords.plain($0).isEmpty } + body, mostParts)
    }

    /// 太多的隔几段取一段，头尾都取得到
    static func spread<Part>(_ all: [Part], _ most: Int) -> [Part] {
        all.count > most ? (0..<most).map { all[$0 * (all.count - 1) / (most - 1)] } : all
    }

    // MARK: 合名次

    /// 每一路第几名各折成 占几份/(fusion + 第几)，加起来；一样多的照号排，回回一样
    static func fused(_ ways: [(ids: [String], weight: Double)]) -> [String] {
        var score: [String: Double] = [:]
        for way in ways { for (rank, id) in way.ids.prefix(pastPool).enumerated() { score[id, default: 0] += way.weight / (fusion + Double(rank)) } }
        return score.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    /// 每个头一回出现的留着
    private static func firsts(_ ids: [String]) -> [String] {
        var seen: Set<String> = []
        return ids.filter { seen.insert($0).inserted }
    }
}
