import Foundation
import Shared

// 知识库「找」（工单 知识库 06）：按字（KnowledgeIndex 的三张表）和按意思（向量）两路，主题、树上的说法、条目各排各的名次再合，
// 长短不混排；意思那一路占两份。排法和两句检索指令是定下做法时量过的那一套，改了要重量。
// 主题按意思有多像：它自己的几小段和长在它上面的说法里最像的那一个。
// 按意思那一路：没开语义搜索、一段向量都还没算好，只按字；向量模型还没起来、窗口没说等（wait），先回按字的、带 thinking。
// 够不够像照 Likeness（待定第 260 张）：最像的也不像，按意思的都不算，按字的只留整句写着它的（撞上一两个字的不算）；说不准是不是的照列，带 near。
// 向量在后台算（KnowledgeFinder+Fill.swift）。
actor KnowledgeFinder {
    static let askInstruction = "Given a question, retrieve the notes that answer it."
    static let placeInstruction = "Given a claim taken from a new article, retrieve the existing notes about the same matter."
    static let fusion = 10.0
    static let meaningWeight = 2.0
    /// 两路各取这么多再合
    static let candidates = 200
    /// 按意思那一路，三样混在一起取最像的这么多样再分开
    static let pool = 3000

    /// 回给窗口的最多几样
    static func limit(_ kind: KnowledgeIndex.Kind) -> Int { kind == .topic ? 20 : 30 }

    let library: Library
    let setup: SemanticSetup
    private let idle: Duration
    /// 带 wait 的最多等多久（先补装库时；外框照它定一个请求等多久算超时）
    private let hold: Duration
    private var matrix = SemanticMatrix.empty
    private var refreshing: Task<Void, Error>?
    private var uses = 0
    /// 对过一回：索引里没有别的长短的向量（换过模型的不要、重新算）
    private var dimensions = 0
    /// 后台算向量的那件活、算着的时候又被叫了、等它停下的（检查用）
    var job: Task<Void, Never>?
    var again = false
    var waiters: [CheckedContinuation<Void, Never>] = []

    init(library: Library, setup: SemanticSetup, idle: Duration = .seconds(600), hold: Duration = .seconds(WindowAPI.holdSeconds)) {
        self.library = library
        self.setup = setup
        self.idle = idle
        self.hold = hold
    }

    /// 按字一路找到的几个：named 是名称里整句有的（排在最前），ids 是全部、照先后
    struct Words {
        var named: Set<String> = []
        var ids: [String] = []
    }

    /// plain 是只按字找：⌘K 一边打字一边问，不为它把向量模型叫起来、让别的本地活让出内存
    func search(_ q: String, wait: Bool, plain: Bool = false) async throws -> Knowledge.Found {
        guard !FindWords.plain(q).isEmpty else { return Knowledge.Found(topics: [], claims: [], entries: []) }
        try await catchUp()
        if !plain { wake() }
        var meaning: [KnowledgeIndex.Kind: [String]]?, likeness = Likeness.clear
        var thinking = false, paused: [String] = []
        var usable = plain ? false : await setup.usable()
        if usable { usable = try await library.knowledgeHasVectors() }
        if usable, !wait, !(await setup.loaded) {
            thinking = true
            if !(await setup.needsUpdate()) { paused = await setup.makeRoom() }
            let setup = self.setup
            Task { _ = try? await setup.vectors([q], instruction: Self.askInstruction, urgent: true) }
        } else if usable, wait, !(await setup.updated(within: hold)) {
            thinking = true
        } else if usable {
            paused = await setup.makeRoom()
            if let near = await byMeaning(q, instruction: Self.askInstruction, paragraphs: true, urgent: true) {
                (meaning, likeness) = (near.ids, Likeness(near.best))
            }
        }
        var words: [KnowledgeIndex.Kind: Words] = [:], written = false
        for kind in KnowledgeIndex.Kind.allCases {
            words[kind] = try await byWords(q, kind, singles: meaning == nil)
            guard likeness != .clear else { continue }
            let whole = try await writing(q, kind), had = words[kind] ?? Words()
            written = written || !whole.isEmpty || !had.named.isEmpty
            if likeness == .none { words[kind] = Words(named: had.named, ids: had.ids.filter { had.named.contains($0) || whole.contains($0) }) }
        }
        if likeness == .none { meaning = [:] }

        let order = { (kind: KnowledgeIndex.Kind) in
            Self.merged(words[kind] ?? Words(), meaning?[kind] ?? [], limit: Self.limit(kind))
        }
        var found = try await library.knowledgeHits(topics: order(.topic), claims: order(.claim), entries: order(.entry))
        found.thinking = thinking ? true : nil
        found.wordsOnly = meaning == nil && !thinking ? true : nil
        found.near = likeness == .near && !written ? true : nil
        found.paused = paused.isEmpty ? nil : paused.joined(separator: "、")
        return found
    }

    // MARK: 一段话最像哪些主题（后台自己用，不走接口）

    enum Purpose {
        /// 一张新卡该归到哪：AI 先看这二十个
        case placing
        /// AI 想新开主题：拿它起的名称和那一句话再找一遍，确认真没有
        case naming

        var count: Int { self == .placing ? 20 : 5 }
    }

    /// 回主题的号，最像的在前
    func similarTopics(_ text: String, for purpose: Purpose) async throws -> [String] {
        guard !FindWords.plain(text).isEmpty else { return [] }
        try await catchUp()
        // 刚开的几个主题还没算向量：先补上，不然「拿新名字再找一遍」漏掉它们
        await fill(most: 200)
        var meaning: [KnowledgeIndex.Kind: [String]]?
        if await setup.usable(), try await library.knowledgeHasVectors() {
            let instruction = purpose == .placing ? Self.placeInstruction : Self.askInstruction
            meaning = await byMeaning(text, instruction: instruction, paragraphs: purpose == .naming, urgent: false)?.ids
        }
        let words = try await byWords(text, .topic, singles: meaning == nil)
        return Self.merged(Words(ids: words.ids), meaning?[.topic] ?? [], limit: purpose.count)
    }

    // MARK: 两路

    /// 索引跟上知识库
    func catchUp() async throws {
        let library = self.library
        try await Self.follow { try await library.knowledgeFindStep() }
    }

    /// 一批一批做到没有为止。每批之间看一眼取消：停后台时不等整个建完（三万条约 11 秒），做过的记在索引里，下回接着建
    static func follow(_ step: @Sendable () async throws -> Bool) async throws {
        while try await step() { try Task.checkCancellation() }
    }

    private func byWords(_ q: String, _ kind: KnowledgeIndex.Kind, singles: Bool) async throws -> Words {
        let found = try await library.knowledgeMatches(q, kind: kind, limit: Self.candidates, singles: singles)
        let things = try await library.knowledgeThings(found.numbers)
        return Words(named: Set(found.numbers.prefix(found.named).compactMap { things[$0]?.key.id }),
                     ids: found.numbers.compactMap { things[$0]?.key.id })
    }

    /// 字里整句写着它的几样
    private func writing(_ q: String, _ kind: KnowledgeIndex.Kind) async throws -> Set<String> {
        let numbers = try await library.knowledgeWriting(q, kind: kind, limit: Self.candidates)
        return Set(try await library.knowledgeThings(numbers).values.map(\.key.id))
    }

    /// 按意思一路找到的：三样各自从最像往下，best 是最像的那一小段的分数
    private struct Meant {
        var ids: [KnowledgeIndex.Kind: [String]]
        var best: Float?
    }

    /// 算不成（向量服务出错、起不来）只记日志、回 nil：按字找到的照样给。
    /// urgent：用户在等（后台别的本地模型让路）；后台自己归类时不是
    private func byMeaning(_ q: String, instruction: String, paragraphs: Bool, urgent: Bool) async -> Meant? {
        do {
            let query = try await setup.vectors([q], instruction: instruction, urgent: urgent)
            let matches = try await nearest(query, paragraphs: paragraphs, limit: Self.pool)[0]
            let things = try await library.knowledgeThings(matches.map(\.item))
            var found: [KnowledgeIndex.Kind: [String]] = [:]
            var topics: Set<String> = []
            for match in matches {
                guard let thing = things[match.item] else { continue }
                // 说法像，它长在的那个主题也跟着排上（从最像往下走，头一回出现的就是最像的那一下）
                if let topic = thing.key.kind == .topic ? thing.key.id : thing.topic, topics.insert(topic).inserted {
                    found[.topic, default: []].append(topic)
                }
                if thing.key.kind != .topic { found[thing.key.kind, default: []].append(thing.key.id) }
            }
            return Meant(ids: found.mapValues { Array($0.prefix(Self.candidates)) }, best: matches.first?.score)
        } catch {
            AgentLog.write("知识库里按意思找：这一回只按字找：\(error)")
            return nil
        }
    }

    /// 几段话（算好的向量）各自最像的几样（索引里的号），最像的在前
    func nearest(_ queries: [[Float]], paragraphs: Bool, limit: Int) async throws -> [[SemanticMatrix.Match]] {
        guard let width = queries.first?.count else { return [] }
        if width != dimensions {
            try await library.dropKnowledgeVectors(otherThan: width * MemoryLayout<Float16>.size)
            dimensions = width
            wake()
        }
        uses += 1
        try await refresh(width)
        forgetLater()
        return queries.map { matrix.best($0, comments: paragraphs, limit: limit) }
    }

    /// 两路的名次合起来：每一样是 1/(fusion + 按字第几) 加 2/(fusion + 按意思第几)；名称里整句有的排最前
    static func merged(_ words: Words, _ meaning: [String], limit: Int) -> [String] {
        var score: [String: Double] = [:]
        for (rank, id) in words.ids.enumerated() { score[id, default: 0] += 1 / (fusion + Double(rank)) }
        for (rank, id) in meaning.enumerated() { score[id, default: 0] += meaningWeight / (fusion + Double(rank)) }
        let order = score.keys.sorted { a, b in
            let (first, second) = (words.named.contains(a), words.named.contains(b))
            if first != second { return first }
            return score[a]! != score[b]! ? score[a]! > score[b]! : a < b
        }
        return Array(order.prefix(limit))
    }

    // MARK: 内存里那一整块

    private func refresh(_ dimensions: Int) async throws {
        if let refreshing { return try await refreshing.value }
        let task = Task { try await self.load(dimensions) }
        refreshing = task
        defer { refreshing = nil }
        try await task.value
    }

    private func load(_ dimensions: Int) async throws {
        switch try await library.knowledgeRefresh(since: matrix.generation, had: matrix.dimensions, want: dimensions) {
        case .same: break
        case .changed(let things, let fresh): matrix.replace(things, with: fresh)
        case .whole(let whole): matrix = whole
        }
    }

    /// 闲 idle 没人找：放掉那一整块，下回找再读
    private func forgetLater() {
        let started = uses
        Task { [idle] in
            try? await Task.sleep(for: idle)
            self.forget(since: started)
        }
    }

    private func forget(since use: Int) {
        guard use == uses else { return }
        matrix = .empty
    }
}
