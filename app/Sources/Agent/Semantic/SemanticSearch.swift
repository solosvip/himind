import Foundation
import Shared

// 按意思搜（搜索第 05 张，规格「结果怎么排」）：输入一句话，和每条收藏最像的那段比，再和一字不差搜到的合在一起排。
// 1. 那句话带检索指令算一个向量（规格：查询一律带，实测不带明显变差；指令照 实验/外壳验证 用过的那句）。
// 2. 和算好的几段比（SemanticMatrix，整块在内存里；索引改过了只换改过的那几条，闲 idle 没人搜放掉），只比范围里的
//    （来源、分类、作者、收藏时间，不要废纸篓里的，先过一遍再挑：范围小时也挑得满），每条取最像的那段，最像的 candidates 条。
// 3. 关键词搜索照样搜（ItemSearch，同一个范围），从新到旧最多 keywordHits 条。
// 4. 合在一起排（名次合并，reciprocal rank fusion）：每条的分是 1/(fusion + 意思上排第几) 加 1/(fusion + 关键词里排第几)，两边都有的排得最前；
//    作者的名字、@账号和打的某个词（或整句）一字不差的排在最最前面（规格：人名、@账号一字不差的排前面）：「karpathy 讲长记忆的」
//    这样人名加一句描述的，karpathy 的排前面、里面再照意思排。最多 maxResults 条。
// 搜图片、视频（搜索第 07 张，SemanticAPI.What）：那句话照搜画面的检索指令算（实验/向量模型测试 测过的那两句），只和那一种画面比，
// 不并上关键词搜到的（只字里对上的没有能看的画面）；搜全部：字、图片、视频各照各的指令比一份、关键词一份，四份的名次合起来排。
// 命中的那张图、那一秒放进 hit.media；搜全部时只在画面的名次不比字的差时才写（字取意思上、一字不差里靠前的那个名次：
// 靠字搜到的，不框一张不相干的图），字的那段照旧写。
// 字够不够像照 Likeness（待定第 260 张）：最像的也不像，按意思搜到的字都不算，只留一字不差的、作者对上的、画面搜到的，一条都不剩就回 looked（查过多少条）；
// 说不准是不是的照排，回 near。
// 打的是一句话（AskedWords，搜索第 10 张）：再拆开了按字找一遍。没按意思找时（没开、没起来、出错）全靠它；按意思找过的，只掺进来对得特别准的几条。
// 给出来的那一段从答案前后截（excerpt）。
// 没开语义搜索、一段都还没算好：只排关键词搜到的（照从新到旧），不起向量服务；向量服务这一回算不成（出错、起不来）也一样，只记日志。
// 向量服务还没起来、网页没说等（wait）：先叫它起来，回「正在准备」，网页再问一回时等它起好（EmbeddingService 只起一个）。其他 AI 来搜的先给按字找到的。
// 先要照新的版本单补装库（本地模型统一管理第 02 张）：「正在准备」带 updating；带 wait 的最多等 hold，没补完照旧这么回，网页接着问。
// 向量是接口算的（待定第 303 张）：不用等它起来，也只有字能比；分数换算到本机那把尺子上再看够不够像。
// 要用向量模型先腾地方（本地模型统一管理第 04 张）：内存不够时后台在做的转文字马上停下让路，回话带 paused（网页弹提示条）；
// 算查询的那几句是 urgent：算完内存统筹再留一分钟，这一分钟里又搜了照常搜，让路的接着等。
actor SemanticSearch {
    static let instruction = "Given a vague recollection from the user, retrieve the saved article or tweet they are looking for."
    static let imageInstruction = "Given a description of a picture the user remembers, retrieve that image."
    static let videoInstruction = "Given a description of a scene the user remembers, retrieve the video frame that shows it."
    static let candidates = 1000
    static let keywordHits = 200
    static let fusion = 60.0
    /// 最前面几条到全文里截（长文几万字，条条都截要等）；跟在「意思上最像的那一小段」后面的那一截多长
    static let excerpts = 40, beside = 150

    private let library: Library
    private let setup: SemanticSetup
    private let idle: Duration
    /// 带 wait 的最多等多久（先补装库时；和等推送一样长，外框照它定一个请求等多久算超时）
    private let hold: Duration
    private var matrix = SemanticMatrix.empty
    /// 正在跟上语义索引的那一回：同时来的几个搜索等同一回，不各读一遍
    private var refreshing: Task<Void, Error>?
    /// 每搜一回加一（开始跟上语义索引之前）：闲着放掉那一整块的计时只认它排下时的那一回
    private var uses = 0

    init(library: Library, setup: SemanticSetup, idle: Duration = .seconds(600), hold: Duration = .seconds(WindowAPI.holdSeconds)) {
        self.library = library
        self.setup = setup
        self.idle = idle
        self.hold = hold
    }

    /// 一种段：字（media 是 nil）、图片、视频画面，和查询带哪句检索指令
    struct Kind: Sendable {
        let media: Contents.Media.Kind?
        let instruction: String

        static let text = Kind(media: nil, instruction: SemanticSearch.instruction)
        static let image = Kind(media: .image, instruction: SemanticSearch.imageInstruction)
        static let video = Kind(media: .video, instruction: SemanticSearch.videoInstruction)

        static func of(_ what: SemanticAPI.What) -> [Kind] {
            switch what {
            case .text: [.text]
            case .image: [.image]
            case .video: [.video]
            case .all: [.text, .image, .video]
            }
        }
    }

    /// 一种段里意思上最像的几条
    struct Ranked: Sendable {
        let kind: Kind
        let matches: [SemanticMatrix.Match]
        /// 够不够像。画面没划过线，不看
        var likeness: Likeness?
        /// 字都不像时：范围里查过几条
        var looked: SemanticAPI.Looked?
    }

    /// 向量服务还没起来时怎么办（哪种都马上叫它起来）
    enum Patience: Sendable {
        /// 先回「正在准备」：窗口头一回问
        case later
        /// 等它起好再搜：窗口带 wait 的那一回
        case hold
        /// 先给按字找到的，带着 preparing：其他 AI 来搜，一回就要有东西
        case words
    }

    /// scope 里的 search 只用收藏时间（词照 q 拆）
    func search(_ q: String, scope: ItemPages.Scope, what: SemanticAPI.What = .text, comments: Bool, patience: Patience) async throws -> SemanticAPI.Results {
        let words = ItemSearch.words(q)
        guard !words.isEmpty else { return SemanticAPI.Results(preparing: false, items: [], hits: []) }
        var plain = scope
        plain.search = ItemPages.Search(words: [], from: scope.search?.from, to: scope.search?.to)
        var meaning = await setup.usable()
        if meaning { meaning = try await library.semanticReady() }
        var early: SemanticAPI.Results?
        if meaning, patience != .hold, !(await setup.loaded) {
            let updating = await setup.needsUpdate()
            // 在补装库的不腾：补完试一回才装模型，那时照常排（不为了等补装叫转文字停下）
            let paused = updating ? [] : await setup.makeRoom()
            let setup = self.setup
            Task { _ = try? await setup.vectors([q], instruction: Self.instruction, urgent: true) }
            let started = SemanticAPI.Results(preparing: true, updating: updating ? true : nil, paused: Self.named(paused), items: [], hits: [])
            guard patience == .words else { return started }
            (early, meaning) = (started, false)
        }
        // 先补装库（himind 升级以后头一回用，本地模型统一管理第 02 张）要几分钟：带 wait 的也最多等一会儿，没补完照旧回「在更新库」，网页接着问
        if meaning, patience == .hold, !(await setup.updated(within: hold)) {
            return SemanticAPI.Results(preparing: true, updating: true, items: [], hits: [])
        }
        let paused = meaning ? await setup.makeRoom() : []
        var keyword = plain
        keyword.search?.words = words
        let sees = await setup.seesPictures()
        let kinds = Kind.of(what).filter { sees || $0.media == nil }
        let withText = kinds.contains { $0.media == nil }
        let exact = withText ? try await library.page(keyword, at: .newest, limit: Self.keywordHits)?.items ?? [] : []
        // 打的是一句话：拆开了再按字找一遍（AskedWords）
        let sentence = withText ? AskedWords(q) : nil
        var asked = if let sentence { try await library.asked(sentence, in: plain) } else { [ItemPages.Asked]() }
        let ranked = meaning ? await closest(q, kinds: kinds, scope: plain, comments: comments) : []
        // 按意思比过了，按字的只掺进来对得特别准的（多半是名字、型号）：别的掺进来，量过，排得更乱
        if ranked.contains(where: { $0.kind.media == nil }) { asked = asked.filter { $0.words >= Likeness.apart && $0.score >= Likeness.sure } }
        var results = try await merge(q: q, words: words, exact: exact, asked: asked, ranked: ranked)
        if let sentence { try await excerpt(&results, sentence) }
        results.preparing = early != nil
        results.updating = early?.updating
        results.paused = early?.paused ?? Self.named(paused)
        return results
    }

    /// 闲着放掉了的先等它起来（十来秒）：助手找之前叫，不拿只按字找到的去问模型。没开着、在补装库的不等
    func warm() async {
        guard await setup.usable(), !(await setup.loaded), (try? await library.semanticReady()) == true, !(await setup.needsUpdate()) else { return }
        _ = await setup.makeRoom()
        _ = try? await setup.vectors(["在"], instruction: Self.instruction, urgent: true)
    }

    /// 让路的那几个，网页照它写提示条（「转写」）；没有是 nil
    private static func named(_ paused: [String]) -> String? {
        paused.isEmpty ? nil : paused.joined(separator: "、")
    }

    /// 按意思找到的一段：哪条收藏、写着什么
    struct Near: Sendable, Equatable {
        var item: Int64
        var text: String
    }

    /// 沉淀查证时，找用户别的收藏里像是在说同一件事的几段，像的在前，每条收藏最多一段；和它不像的不给（Likeness.least），凑数的只会占地方。
    /// 后台慢慢做的：不叫别的本地模型让路，要等它们的这一回就不找；没开语义搜索、一段都没算好、算不成的，回空的
    func near(_ text: String, limit: Int) async throws -> [Near] {
        guard await setup.usable(), try await library.semanticReady(), !(await setup.needsUpdate()), await setup.wouldWait() == nil else { return [] }
        let matches = await closest(text, kinds: [.text], scope: .init(source: nil), comments: false, urgent: false).first?.matches ?? []
        var found: [Near] = []
        for match in matches.prefix(limit).prefix(while: { $0.score >= Likeness.least }) {
            if let text = try await library.semanticAround(item: match.item, seq: match.seq) { found.append(.init(item: match.item, text: text)) }
        }
        return found
    }

    /// scope 里和这段话讲同一件事的几条，像的在前；说不准的（Likeness.enoughOfItem）不算。也是后台慢慢做的，这会儿算不了回 nil
    func like(_ text: String, in scope: ItemPages.Scope, limit: Int) async -> [Int64]? {
        guard await setup.usable(), (try? await library.semanticReady()) == true, !(await setup.needsUpdate()), await setup.wouldWait() == nil,
              let matches = await closest(text, kinds: [.text], scope: scope, comments: false, urgent: false).first?.matches else { return nil }
        return matches.prefix { $0.score >= Likeness.enoughOfItem }.prefix(limit).map(\.item)
    }

    /// 这几条收藏里，和这句话最像的几段字，像的在前：写报告时长文带不下，照它挑着带（助手第 06 张）。没开语义搜索、算不成的回空的
    func closest(in items: [Int64], to text: String) async -> [Int64: [String]] {
        guard await setup.usable(), !(await setup.needsUpdate()),
              let query = try? await setup.vectors([text], instruction: Self.instruction, urgent: true).first else { return [:] }
        var found: [Int64: [String]] = [:]
        for item in items {
            let stored = (try? await library.semanticPassages(of: item)) ?? []
            let scored = stored.compactMap { one -> (text: String, score: Float)? in
                guard !one.comment, let vector = one.vector.map(SemanticIndex.decode), vector.count == query.count else { return nil }
                return (one.text, zip(vector, query).reduce(0) { $0 + $1.0 * $1.1 })
            }
            found[item] = scored.sorted { $0.score > $1.score }.map(\.text)
        }
        return found
    }

    /// 每一种段里意思上最像的几条。算不成（向量服务出错、起不来，读语义索引出错）只记日志、回空的：关键词搜到的照样排（规格：两样都管用）。
    /// urgent 是有人在搜（见 SemanticSetup.vectors）
    private func closest(_ q: String, kinds: [Kind], scope: ItemPages.Scope, comments: Bool, urgent: Bool = true) async -> [Ranked] {
        // 只搜图片、视频，用的又是接口的向量模型：没有能比的
        guard !kinds.isEmpty else { return [] }
        do {
            var queries: [[Float]] = []
            for kind in kinds { queries.append(try await setup.vectors([q], instruction: kind.instruction, urgent: urgent)[0]) }
            // 先记上这一回在用：之前排的「闲着放掉」这时到点也不放（不然跟上一半那一整块没了）
            uses += 1
            try await refresh(dimensions: queries[0].count)
            let allowed = try await library.ids(in: scope), scale = await setup.scales().asked
            forgetLater()
            return zip(kinds, queries).map { kind, query in
                let matches = matrix.best(query, comments: comments, media: kind.media, among: allowed, limit: Self.candidates).scaled(scale)
                guard kind.media == nil else { return Ranked(kind: kind, matches: matches) }
                let likeness = Likeness(matches.first?.score, enough: Likeness.enoughOfItem)
                guard likeness == .none else { return Ranked(kind: kind, matches: matches, likeness: likeness) }
                let written = matrix.written(among: allowed).count
                return Ranked(kind: kind, matches: matches, likeness: likeness, looked: .init(items: written, left: allowed.count - written))
            }
        } catch {
            AgentLog.write("按意思搜：这一回没算成\(urgent ? "，只排关键词搜到的" : "")：\(error)")
            return []
        }
    }

    /// 几份名次合在一起排，取前 maxResults 条，补上列表要的那一行和搜到的那一段、那张图
    private func merge(q: String, words: [String], exact: [WindowAPI.Item], asked: [ItemPages.Asked], ranked: [Ranked]) async throws -> SemanticAPI.Results {
        var score: [Int64: Double] = [:]
        for one in ranked {
            for (rank, match) in one.matches.enumerated() { score[match.item, default: 0] += 1 / (Self.fusion + Double(rank + 1)) }
        }
        for (rank, item) in exact.enumerated() { score[item.id, default: 0] += 1 / (Self.fusion + Double(rank + 1)) }
        for (rank, one) in asked.enumerated() { score[one.item, default: 0] += 1 / (Self.fusion + Double(rank + 1)) }
        let matches = ranked.flatMap(\.matches)
        // 每条的作者要拿来比名字：意思上搜到的也要那一行（最多 candidates 条），排完前 maxResults 条照用
        var rows = Dictionary(exact.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let more = score.keys.filter { rows[$0] == nil }
        if !more.isEmpty { for item in try await library.lookup(more) { rows[item.id] = item } }
        let names = Set((words + [q.trimmingCharacters(in: .whitespacesAndNewlines)]).map(Self.name))
        let named = Set(rows.values.filter { names.contains(Self.name($0.authorHandle)) || names.contains(Self.name($0.authorName)) }.map(\.id))
        let similarity = Dictionary(matches.map { ($0.item, $0.score) }, uniquingKeysWith: max)
        let pictures = Self.firsts(ranked.filter { $0.kind.media != nil })
        let exactIds = Set(exact.map(\.id)), sure = exactIds.union(named)
        // 字都不像，或者这一回没按意思找：意思上最像的、只对上零星几截的都不算
        let meant = ranked.first { $0.kind.media == nil }, unlike = (meant?.likeness ?? Likeness.none) == Likeness.none
        let worded = Set(asked.filter { Likeness($0) != .none }.map(\.item))
        let order = score.keys.filter { !unlike || sure.contains($0) || worded.contains($0) || pictures[$0] != nil }.sorted { a, b in
            let (na, nb) = (named.contains(a), named.contains(b))
            if na != nb { return na }
            if score[a]! != score[b]! { return score[a]! > score[b]! }
            if similarity[a, default: -2] != similarity[b, default: -2] { return similarity[a, default: -2] > similarity[b, default: -2] }
            return a > b
        }.filter { rows[$0] != nil }.prefix(SemanticAPI.maxResults)  // 没有那一行的：刚删掉的
        let text = unlike ? [:] : Self.firsts(ranked.filter { $0.kind.media == nil })
        let exactRanks = Dictionary(exact.enumerated().map { ($1.id, $0) }, uniquingKeysWith: min)
        var items: [WindowAPI.Item] = []
        var hits: [SemanticAPI.Hit] = []
        for id in order {
            var hit = SemanticAPI.Hit(id: id, part: nil, text: nil, exact: exactIds.contains(id))
            if let first = text[id], let passage = try await library.semanticPassage(item: id, seq: first.match.seq) {
                hit.part = passage.comment ? .comment : .body
                hit.text = passage.text
                hit.page = passage.page
            }
            if let first = pictures[id], first.rank <= min(text[id]?.rank ?? .max, exactRanks[id] ?? .max),
               let passage = try await library.semanticPassage(item: id, seq: first.match.seq), let media = passage.media {
                let place = try await library.semanticHitPlace(item: id, media: media)
                hit.media = SemanticAPI.Hit.Media(kind: media.kind == .image ? .image : .video, name: (media.path as NSString).lastPathComponent,
                                                  second: media.second, comment: passage.comment, tile: place.tile, thumb: place.thumb)
            }
            items.append(rows[id]!)
            hits.append(hit)
        }
        // 说不准是不是：按意思、按字都没有明摆着对得上的
        let doubtful = (meant.map { $0.likeness != .clear } ?? !asked.isEmpty) && Likeness(asked.first) != .clear
        return SemanticAPI.Results(preparing: false, near: doubtful && sure.isEmpty && !items.isEmpty ? true : nil,
                                   looked: items.isEmpty ? meant?.looked : nil, items: items, hits: hits)
    }

    /// 打的是一句话：每条给出来的换成答案前后那几句，列表那一行露的也是它（最多 ItemSearch.snippetLength 个字）。
    /// 给其他 AI 的长一些：意思上最像的那一小段，再加全文里字对得上最多的那几句——答案有一成多只在后面这一截里
    private func excerpt(_ results: inout SemanticAPI.Results, _ sentence: AskedWords) async throws {
        let bodies = try await library.searchBodies(results.items.prefix(Self.excerpts).map(\.id))
        for (index, item) in results.items.enumerated() {
            let names: Set<String> = [item.authorName, "@" + item.authorHandle], close = results.hits[index].text
            func cut(_ text: String?, _ length: Int) -> String? { text.flatMap { sentence.excerpt(of: $0, length: length, skipping: names) } }
            if item.snippet == nil { results.items[index].snippet = cut(close ?? bodies[item.id], ItemSearch.snippetLength) }
            guard results.hits[index].part != .comment else { continue }
            guard let close else {
                results.hits[index].text = cut(bodies[item.id], Passages.short)
                results.hits[index].part = results.hits[index].text == nil ? nil : .body
                continue
            }
            let near = cut(close, Passages.short) ?? close
            guard let far = cut(bodies[item.id], Self.beside) else { continue }
            // 两截是同一处的只给一截：后一截中间那几个字，前一截里就有
            results.hits[index].text = near.contains(far.dropFirst(far.count / 3).prefix(20)) ? near : near + "\n" + far
        }
    }

    /// 每条收藏排得最前的那一回和它的名次（图片、视频都比了时，哪种里名次靠前用哪种的那张）
    private static func firsts(_ ranked: [Ranked]) -> [Int64: (rank: Int, match: SemanticMatrix.Match)] {
        var first: [Int64: (rank: Int, match: SemanticMatrix.Match)] = [:]
        for one in ranked {
            for (rank, match) in one.matches.enumerated() where (first[match.item]?.rank ?? .max) > rank { first[match.item] = (rank, match) }
        }
        return first
    }

    /// 内存里那一整块跟上语义索引：没读过、换了模型（一段几个数不一样了）、记不到改了哪几条的整块重读，不然只换改过的那几条。
    /// 同时来的几个搜索等同一回
    private func refresh(dimensions: Int) async throws {
        if let refreshing { return try await refreshing.value }
        let task = Task { try await self.catchUp(dimensions: dimensions) }
        refreshing = task
        defer { refreshing = nil }
        try await task.value
    }

    private func catchUp(dimensions: Int) async throws {
        switch try await library.semanticRefresh(since: matrix.generation, had: matrix.dimensions, want: dimensions) {
        case .same: break
        case .changed(let items, let fresh): matrix.replace(items, with: fresh)
        case .whole(let whole): matrix = whole
        }
    }

    /// 闲 idle 没人搜：放掉那一整块（几万段几百 MB），下回搜再读。之后又搜过（uses 变了）的不放
    private func forgetLater() {
        let started = uses
        // 不攥着自己：后台停了马上放得掉，不用等这个计时到点
        Task { [weak self, idle] in
            try? await Task.sleep(for: idle)
            await self?.forget(since: started)
        }
    }

    private func forget(since use: Int) {
        guard use == uses else { return }
        matrix = .empty
    }

    /// 比名字时：不分大小写、不管开头的 @
    private static func name(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.hasPrefix("@") { trimmed.removeFirst() }
        return trimmed
    }
}
