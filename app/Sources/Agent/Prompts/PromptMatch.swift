/// 一篇里有好几条提示词、好几张图时，哪条配哪张（提示词第 12 张）。整理时交给模型的只有字，它看不见图；这里照本机看图模型算的「多像」来配。
/// - 从最像的配起，一张只归一条，拼图是一格归一条。不够像的不配，照旧显示字。
/// - 数得清先后的（一串图正好几格，后面跟着的提示词就是几条），照先后；看着明显不对的不照。
/// - 模型说的只在看图分不出来时才算数：它是照字里的先后猜的，作者发图的先后常和字里的反着。
/// - 本来就要画拼图、分镜的拿整张，整篇只有一条的也拿整张；别的只拿拼图里自己那一格，整张跟在后面。
///   字里写着九宫格、其实是「九宫格火锅」的，里面会有一格比整张像得多：照样拿那一格。
/// - 没有看图模型时只照数得清的先后配，别的照模型说的。
struct PromptMatch: Sendable {
    struct Prompt: Sendable, Equatable {
        /// 头一行在原文第几行；找不到的是 nil
        var row: Int?
        /// 模型说是照它做出来的、喂给 AI 的参考图：pictures 里的第几个
        var said: [Int] = [], inputs: [Int] = []
        /// 要的是视频
        var film = false
        /// 字里写着要画拼图、分镜
        var sheet = false
        /// 用户自己挑过图：不动它，只帮着数先后
        var fixed = false
    }

    /// 一张图。没人要的视频也算一张，拿封面当图
    struct Picture: Sendable, Equatable {
        var row: Int?
        /// 几格拼的；不是拼的是 0
        var tiles = 0
        var film = false
        /// 截下来的一页字：没说是它的不拿来配
        var page = false
    }

    /// 整张，或者拼图里的第几格（从 0 数）
    struct Cell: Sendable, Hashable {
        var picture: Int
        var tile: Int?
    }

    var prompts: [Prompt]
    var pictures: [Picture]
    /// 用户自己挑走的
    var taken: Set<Cell> = []
    /// 这一张和哪张是同一张：重传的、拼图里又放了一遍的
    var twins: [Cell: Cell] = [:]
    /// 每条提示词和每张图多像；没有看图模型是 nil，读不出来的那张不写
    var likes: [[Cell: Float]]?

    /// 多像才配。拿真模型（Qwen3-VL-Embedding-2B）、真文章量的：真的一对一半在 0.55 以上，一成不到 0.35；不相干的九成九在 0.46 以下。换了模型要重新量。
    private enum Least {
        /// 照先后数得清的
        static let lined: Float = 0.15
        /// 图就挨着它、模型说是它的
        static let close: Float = 0.3
        static let apart: Float = 0.4
        /// 模型说是别人的，和别人共用一张的
        static let others: Float = 0.55
    }

    /// 差不多一样像的先挑哪张：照先后对得上的，挨着的，单独放着的（比拼图里抠出来的一格清楚）；要视频的先挑视频
    private enum Favor {
        static let lined: Float = 0.05, near: Float = 0.03, single: Float = 0.05, film: Float = 0.08
    }

    /// 照先后配的，平均比各挑最像的差了这么多，就是作者没照先后摆
    private static let doubt: Float = 0.05
    /// 拼图里有一格比整张多像这么多，就是作者自己拼起来的。拿真图量过：真要画九宫格的 4% 到得了，作者拼的 86% 到得了
    private static let clearly: Float = 0.04

    /// 每条放哪几样：先是配到的（拼图里的一格后面跟着整张），再是模型说的别的几张；配到的模型也说了，就照它说的先后。空的是一张都没配上
    func chosen() -> [[Cell]] {
        let pairs = self.pairs()
        return prompts.indices.map { index in
            let mine = pairs[index], others = Set(pairs.filter { $0.key != index }.values).union(taken.map(first))
            let kept = prompts[index].said.map { Cell(picture: $0) }.filter { cell in
                // 没看过图、照先后也没配上的，全照它说的：和别人放了同一张也比空着强
                if cell == mine || likes == nil && mine == nil { return true }
                // 和配到的是同一张、给了别人的不留
                guard cell.picture != mine?.picture, first(cell) != mine, !others.contains(first(cell)) else { return false }
                // 没看过图的也照它说的；整篇只有一条的，图只能是它的
                guard likes != nil, prompts.count > 1 else { return true }
                // 看过了：整张拼图是别的几条的，配到了又看着不像的也不留
                return fits(index, cell) && (mine == nil || like(index, cell) ?? 1 >= Least.close)
            }
            guard let mine else { return kept }
            if mine.tile != nil { return [mine, Cell(picture: mine.picture)] + kept }
            return kept.contains(mine) ? kept : [mine] + kept
        }
    }

    /// 要拿去和提示词比的：整张、拼图里的一格，同一张的只留一份，哪条都用不上的不留
    var cells: [Cell] {
        pictures.indices.flatMap { index in
            [Cell(picture: index)] + (0..<(pictures[index].tiles > 1 ? pictures[index].tiles : 0)).map { Cell(picture: index, tile: $0) }
        }.filter { cell in twins[cell] == nil && prompts.indices.contains { fits($0, cell) || drawsSheet($0) && allowed($0, cell) } }
    }

    private func first(_ cell: Cell) -> Cell { twins[cell] ?? cell }
    private func like(_ prompt: Int, _ cell: Cell) -> Float? { likes?[prompt][first(cell)] }

    /// 这一张能不能给这一条
    private func allowed(_ prompt: Int, _ cell: Cell) -> Bool {
        let one = prompts[prompt], picture = pictures[cell.picture]
        return !one.fixed && !one.inputs.contains(cell.picture) && (one.film || !picture.film) && (!picture.page || one.said.contains(cell.picture))
    }

    /// 同上，还要看拿的是整张还是一格
    private func fits(_ prompt: Int, _ cell: Cell) -> Bool {
        allowed(prompt, cell) && (pictures[cell.picture].tiles < 2 || (cell.tile == nil) == takesWhole(prompt, cell.picture))
    }

    /// 好几条里，字里写着要画拼图的那种：整张和一格都量了才知道拿哪个
    private func drawsSheet(_ prompt: Int) -> Bool { prompts.count > 1 && prompts[prompt].sheet }

    /// 一张拼图，这一条拿整张还是拿自己那一格
    private func takesWhole(_ prompt: Int, _ picture: Int) -> Bool {
        guard drawsSheet(prompt), let whole = like(prompt, Cell(picture: picture)) else { return prompts.count == 1 || prompts[prompt].sheet }
        let tiles = (0..<pictures[picture].tiles).compactMap { like(prompt, Cell(picture: picture, tile: $0)) }
        return (tiles.max() ?? whole) - whole <= Self.clearly
    }

    // MARK: - 配

    private struct Bid {
        let prompt: Int
        let cell: Cell
        let like: Float
        /// 排先后用的：多像，加上 Favor 那几样
        let weight: Float
        let enough: Bool
    }

    private func pairs() -> [Int: Cell] {
        let runs = self.runs, lined = self.lined(runs)
        var pairs = films()
        guard likes != nil else { return pairs.merging(lined) { film, _ in film } }
        let near = self.near(runs), cells = self.cells
        // 同一张图在几处出现过：哪一处挨着、哪一处是模型说的都算
        let places = Dictionary(grouping: twins.keys) { twins[$0]! }.mapValues { Set($0.map(\.picture)) }
        var bids: [Bid] = []
        for prompt in prompts.indices where pairs[prompt] == nil {
            for cell in cells where fits(prompt, cell) && !taken.contains(where: { first($0) == cell }) {
                guard let like = like(prompt, cell) else { continue }
                let seen = places[cell, default: []].union([cell.picture]), beside = !seen.isDisjoint(with: near[prompt])
                let said = !seen.isDisjoint(with: prompts[prompt].said), inLine = lined[prompt] == cell
                let others = !said && pictures[cell.picture].tiles < 2 && prompts.contains { $0.said.contains(cell.picture) }
                let least = inLine ? Least.lined : others ? Least.others : beside || said ? Least.close : Least.apart
                let favor = (inLine ? Favor.lined : beside ? Favor.near : 0) + (cell.tile == nil ? Favor.single : 0)
                    + (pictures[cell.picture].film ? Favor.film : 0)
                bids.append(Bid(prompt: prompt, cell: cell, like: like, weight: like + favor, enough: like >= least))
            }
        }
        bids.sort { ($0.weight, -$0.prompt) > ($1.weight, -$1.prompt) }
        for bid in bids where bid.enough && pairs[bid.prompt] == nil && !pairs.values.contains(where: { Self.clash($0, bid.cell) }) {
            pairs[bid.prompt] = bid.cell
        }
        // 还空着的：有一张很像的就和别人共用；模型也说是它的，不用那么像
        for prompt in prompts.indices where pairs[prompt] == nil {
            pairs[prompt] = bids.first { bid in
                bid.prompt == prompt && !pictures[bid.cell.picture].film
                    && bid.like >= (prompts[prompt].said.contains(bid.cell.picture) ? Least.close : Least.others)
            }?.cell
        }
        return pairs
    }

    /// 同一格；整张给了一条，里面的格子就不是别人的
    private static func clash(_ one: Cell, _ other: Cell) -> Bool {
        one == other || one.picture == other.picture && (one.tile == nil || other.tile == nil)
    }

    /// 没人要的视频和还缺视频的提示词一样多：照先后
    private func films() -> [Int: Cell] {
        let films = pictures.indices.filter { pictures[$0].film }, lacking = prompts.indices.filter { prompts[$0].film && !prompts[$0].fixed }
        guard films.count == lacking.count else { return [:] }
        return Dictionary(uniqueKeysWithValues: zip(lacking, films.map { Cell(picture: $0) }))
    }

    // MARK: - 先后

    /// 原文里挨在一起的一串图，或者一串提示词
    private struct Run {
        var pictures: [Int] = [], prompts: [Int] = []
    }

    /// 一串图、一串提示词地隔开；不知道在哪一行的、截下来的字不算
    private var runs: [Run] {
        let shown = pictures.indices.filter { !pictures[$0].page }.compactMap { index in pictures[index].row.map { (row: $0, index: index, picture: true) } }
        let asked = prompts.indices.compactMap { index in prompts[index].row.map { (row: $0, index: index, picture: false) } }
        return (shown + asked).sorted { ($0.row, $0.index) < ($1.row, $1.index) }.reduce(into: []) { runs, one in
            if runs.last.map({ $0.prompts.isEmpty != one.picture }) ?? true { runs.append(Run()) }
            if one.picture { runs[runs.count - 1].pictures.append(one.index) } else { runs[runs.count - 1].prompts.append(one.index) }
        }
    }

    /// 每条提示词挨着哪几张：它那一串前后紧挨着的两串图。整篇只有一串图的不算，哪条都挨着
    private func near(_ runs: [Run]) -> [Set<Int>] {
        var near = [Set<Int>](repeating: [], count: prompts.count)
        guard runs.count(where: { !$0.pictures.isEmpty }) > 1 else { return near }
        for index in runs.indices {
            let beside = [index - 1, index + 1].filter(runs.indices.contains).flatMap { runs[$0].pictures }
            for prompt in runs[index].prompts { near[prompt] = Set(beside) }
        }
        return near
    }

    /// 数得清先后的，哪条对哪张。整篇一串图配一串提示词、串串一样多的全照先后；不然一串串地看：
    /// 一串提示词有几条，前面（没有再看后面）那串图正好几格，或者紧挨着它的那张拼图正好几格
    private func lined(_ runs: [Run]) -> [Int: Cell] {
        func tiles(_ index: Int) -> [Cell] {
            pictures[index].tiles > 1 ? (0..<pictures[index].tiles).map { Cell(picture: index, tile: $0) } : [Cell(picture: index)]
        }
        let cells = self.cells
        var given = Set(taken.map(first)), lined: [Int: Cell] = [:]
        /// 给过了的（重传了一遍的图）不再给后面的
        func give(_ asked: [Int], _ shown: [Cell]) -> Bool {
            var gone = given
            let pairs = zip(asked, shown.map(first)).filter { fits($0, $1) && gone.insert($1).inserted }
            guard asked.count == shown.count, !pairs.isEmpty, trusted(pairs, among: cells) else { return false }
            given = gone
            lined.merge(pairs) { was, _ in was }
            return true
        }
        let shown = runs.filter { !$0.pictures.isEmpty }.map { $0.pictures.flatMap(tiles) }, asked = runs.map(\.prompts).filter { !$0.isEmpty }
        if prompts.count > 1, shown.map(\.count) == asked.map(\.count), give(asked.flatMap { $0 }, shown.flatMap { $0 }) { return lined }
        for index in runs.indices where runs[index].prompts.count > 1 {
            let before = index > 0 ? runs[index - 1].pictures : [], after = index + 1 < runs.count ? runs[index + 1].pictures : []
            let ways = [before, Array(before.suffix(1)), after, Array(after.prefix(1))]
            _ = ways.contains { give(runs[index].prompts, $0.flatMap(tiles)) }
        }
        return lined
    }

    /// 照先后配出来的说不说得过去：和各挑最像的差不多一样像；没有看图模型时，和模型说的不打架
    private func trusted(_ pairs: [(Int, Cell)], among cells: [Cell]) -> Bool {
        guard likes != nil else { return pairs.allSatisfy { prompts[$0].said.isEmpty || prompts[$0].said.contains($1.picture) } }
        let short = pairs.compactMap { prompt, cell -> Float? in
            guard let like = like(prompt, cell) else { return nil }
            return (cells.filter { fits(prompt, $0) }.compactMap { self.like(prompt, $0) }.max() ?? like) - like
        }
        return short.isEmpty || short.reduce(0, +) / Float(short.count) <= Self.doubt
    }
}
