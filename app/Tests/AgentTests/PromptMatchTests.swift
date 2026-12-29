import Foundation
import Testing
@testable import Agent

/// 一篇里哪条提示词配哪张图（提示词第 12 张）：只看算得对不对，多像是编的数。从头走一遍的在 PromptPictureTests。
@Suite struct PromptMatchTests {
    typealias Match = PromptMatch
    typealias Prompt = PromptMatch.Prompt
    typealias Picture = PromptMatch.Picture
    typealias Cell = PromptMatch.Cell

    static func whole(_ picture: Int) -> Cell { Cell(picture: picture) }
    static func tile(_ picture: Int, _ tile: Int) -> Cell { Cell(picture: picture, tile: tile) }

    /// 每条和哪几张多像，没写的不像
    static func likes(_ list: [Cell: Float]..., none: Float = 0.1, in match: Match) -> [[Cell: Float]] {
        let all = match.pictures.indices.flatMap { index in [whole(index)] + (0..<match.pictures[index].tiles).map { tile(index, $0) } }
        return list.map { said in Dictionary(uniqueKeysWithValues: all.map { ($0, said[$0] ?? none) }) }
    }

    @Test("模型看不见图，说反了的照看着的换回来；看不清的还是照它说的") func seen() {
        var match = Match(prompts: [Prompt(said: [0]), Prompt(said: [1])], pictures: [Picture(), Picture()])
        match.likes = Self.likes([Self.whole(0): 0.3, Self.whole(1): 0.6], [Self.whole(0): 0.62, Self.whole(1): 0.31], in: match)
        #expect(match.chosen() == [[Self.whole(1)], [Self.whole(0)]], "防：两条的效果图正好配反")
        match.likes = Self.likes([Self.whole(0): 0.2, Self.whole(1): 0.25], [Self.whole(0): 0.25, Self.whole(1): 0.2], in: match)
        #expect(match.chosen() == [[Self.whole(0)], [Self.whole(1)]])
        match.likes = nil
        #expect(match.chosen() == [[Self.whole(0)], [Self.whole(1)]])
    }

    @Test("拼图切开，一条只拿自己那一格、整张跟在后面；单独放着的那张先给；一张只归一条，谁都不像的空着") func tiles() {
        var match = Match(prompts: [Prompt(said: [0]), Prompt(), Prompt(), Prompt()], pictures: [Picture(tiles: 6), Picture()])
        match.likes = Self.likes([Self.tile(0, 3): 0.6, Self.whole(0): 0.66], [Self.tile(0, 5): 0.5, Self.tile(0, 3): 0.55],
                                 [Self.whole(1): 0.7, Self.tile(0, 1): 0.72], [Self.whole(1): 0.45, Self.tile(0, 0): 0.35], in: match)
        #expect(match.chosen() == [[Self.tile(0, 3), Self.whole(0)], [Self.tile(0, 5), Self.whole(0)], [Self.whole(1)], []],
                "防：几条都拿整张六宫格；一张图给了好几条；不像的也硬配")
    }

    @Test("很像的一张可以两条共用；和别人共用一张的，不够像就空着") func shared() {
        var match = Match(prompts: [Prompt(), Prompt()], pictures: [Picture()])
        match.likes = Self.likes([Self.whole(0): 0.7], [Self.whole(0): 0.6], in: match)
        #expect(match.chosen() == [[Self.whole(0)], [Self.whole(0)]])
        match.likes = Self.likes([Self.whole(0): 0.7], [Self.whole(0): 0.5], in: match)
        #expect(match.chosen() == [[Self.whole(0)], []])
    }

    @Test("同一张图放了两回的只归一条，拼图里那一格就是单独那张的，拿单独那张") func twins() {
        var match = Match(prompts: [Prompt(), Prompt()], pictures: [Picture(), Picture(tiles: 2)])
        match.twins = [Self.tile(1, 0): Self.whole(0)]
        #expect(match.cells == [Self.whole(0), Self.tile(1, 1)])
        match.likes = Self.likes([Self.whole(0): 0.6], [Self.whole(0): 0.5, Self.tile(1, 1): 0.42], in: match)
        #expect(match.chosen() == [[Self.whole(0)], [Self.tile(1, 1), Self.whole(1)]])
        // 没有看图模型：照先后给了第一条，模型说第二条也是这张的，照它说的放着
        var told = Match(prompts: [Prompt(row: 3, said: [0]), Prompt(row: 4, said: [1])], pictures: [Picture(row: 1), Picture(row: 2)])
        told.twins = [Self.whole(1): Self.whole(0)]
        #expect(told.chosen() == [[Self.whole(0)], [Self.whole(1)]], "防：同一张图放了两回，第二条就空着")
    }

    /// 一篇长文：开头一张图；每段一张四格的拼图，后面四条提示词；最后一段的图是上一段那张又传了一回
    static func article() -> Match {
        let rows = [10, 11, 12, 13, 21, 22, 23, 24, 31, 32, 33, 34]
        var match = Match(prompts: rows.map { Prompt(row: $0) }, pictures: [
            Picture(row: 1), Picture(row: 5, tiles: 4), Picture(row: 20, tiles: 4), Picture(row: 30, tiles: 4),
        ])
        match.twins = Dictionary(uniqueKeysWithValues: (0..<4).map { (tile(3, $0), tile(2, $0)) } + [(whole(3), whole(2))])
        return match
    }

    static let ordered: [[Cell]] = (0..<8).map { [tile(1 + $0 / 4, $0 % 4), whole(1 + $0 / 4)] } + [[], [], [], []]

    @Test("数得清先后的照先后：一张拼图四格、后面跟着四条；重传的那张不再给后面的四条；没有看图模型也一样") func order() {
        var match = Self.article()
        #expect(match.chosen() == Self.ordered)
        // 第三条自己那格看着不太像，别处的反而像一点，照样归它
        let mine = (0..<12).map { index in index < 8 ? [Self.tile(1 + index / 4, index % 4): Float(index == 2 ? 0.2 : 0.6)] : [:] }
        var likes = mine.map { Self.likes($0, in: match)[0] }
        likes[2][Self.tile(2, 0)] = 0.35
        match.likes = likes
        #expect(match.chosen() == Self.ordered, "防：一百条的长文里总有几条看不清，墙上就只剩字")
    }

    @Test("作者没照先后摆的，看着的说了算；没有看图模型时，和模型说的打架就不照先后") func shuffled() {
        var match = Match(prompts: (0..<4).map { Prompt(row: 10 + $0) }, pictures: [Picture(row: 5, tiles: 4)])
        match.likes = (0..<4).map { Self.likes([Self.tile(0, 3 - $0): 0.6], in: match)[0] }
        #expect(match.chosen().map(\.first) == (0..<4).map { Self.tile(0, 3 - $0) })
        var two = Match(prompts: [Prompt(row: 10, said: [1]), Prompt(row: 11)], pictures: [Picture(row: 1), Picture(row: 2)])
        #expect(two.chosen() == [[Self.whole(1)], []])
        two.prompts[0].said = []
        #expect(two.chosen() == [[Self.whole(0)], [Self.whole(1)]])
    }

    @Test("一段图、一段提示词隔着来的，串串一样多就照先后；提示词在前、图在后的也算") func runs() {
        let apart = Match(prompts: [Prompt(row: 2), Prompt(row: 4), Prompt(row: 6)], pictures: [Picture(row: 1), Picture(row: 3), Picture(row: 5)])
        #expect(apart.chosen() == (0..<3).map { [Self.whole($0)] })
        let after = Match(prompts: [Prompt(row: 1), Prompt(row: 2)], pictures: [Picture(row: 3, tiles: 2), Picture(row: 4)])
        #expect(after.chosen() == [[Self.tile(0, 0), Self.whole(0)], [Self.tile(0, 1), Self.whole(0)]])
        // 数不清的不猜
        #expect(Match(prompts: [Prompt(row: 1), Prompt(row: 2)], pictures: [Picture(row: 3), Picture(row: 4), Picture(row: 5)]).chosen() == [[], []])
        #expect(Match(prompts: [Prompt(), Prompt(row: 2)], pictures: [Picture(row: 3), Picture(row: 4)]).chosen() == [[], []])
    }

    @Test("本来就要画拼图、分镜的拿整张；说了不要的、只是提到格子的还是拿一格") func sheets() {
        for text in ["做一张九宫格，九个镜头", "A 3x3 grid of portraits", "Comic page with bold ink", "人物三视图，白底", "a six-panel storyboard", "生成 2×3 宫格拼图"] {
            #expect(Prompt.wantsSheet(text), "\(text)")
        }
        for text in ["一只猫，不要拼图，不要分镜", "A single photo, no collage, no grid of 4", "窗格里的光", "solar panels on a roof", "a plaid grid pattern",
                     "四分之三视图，看向镜头", "双手托着一块巨大的拼图块"] {
            #expect(!Prompt.wantsSheet(text), "\(text)")
        }
        var match = Match(prompts: [Prompt(sheet: true), Prompt()], pictures: [Picture(tiles: 4), Picture(tiles: 4)])
        match.likes = Self.likes([Self.whole(0): 0.6, Self.tile(0, 1): 0.62], [Self.tile(0, 1): 0.5, Self.tile(1, 2): 0.45], in: match)
        #expect(match.chosen() == [[Self.whole(0)], [Self.tile(1, 2), Self.whole(1)]], "整张给了一条，里面的格子就不是别人的")
        // 「九宫格火锅」：写着九宫格，可有一格比整张像得多，是作者自己拼的
        match.likes = Self.likes([Self.whole(0): 0.4, Self.tile(0, 3): 0.6], [Self.tile(0, 1): 0.5], in: match)
        #expect(match.chosen() == [[Self.tile(0, 3), Self.whole(0)], [Self.tile(0, 1), Self.whole(0)]], "防：字里带着九宫格三个字，就拿走整张拼图")
        #expect(Match(prompts: [Prompt(sheet: true), Prompt(sheet: true)], pictures: [Picture(tiles: 2)]).cells.count == 3, "整张和一格都要量，才知道拿哪个")
    }

    @Test("喂给 AI 的参考图、截下来的一页字不当效果图；用户自己挑过图的不动，它那张不再给别人") func left() {
        var match = Match(prompts: [Prompt(inputs: [0]), Prompt(), Prompt(fixed: true)], pictures: [Picture(), Picture(page: true), Picture(), Picture()])
        match.taken = [Self.whole(2)]
        match.likes = Self.likes([Self.whole(0): 0.9, Self.whole(3): 0.5], [Self.whole(1): 0.9, Self.whole(2): 0.8], [:], in: match)
        #expect(match.chosen() == [[Self.whole(3)], [], []])
        // 模型说就是那一页字的，算它的
        match.prompts[1].said = [1]
        #expect(match.chosen()[1] == [Self.whole(1)])
    }

    @Test("没人要的视频和还缺视频的一样多，照先后；多一段少一段的不猜，看封面像不像；图片提示词不拿视频") func films() {
        var match = Match(prompts: [Prompt(film: true), Prompt(film: true), Prompt()], pictures: [Picture(film: true), Picture(film: true)])
        #expect(match.chosen() == [[Self.whole(0)], [Self.whole(1)], []])
        match.pictures.append(Picture(film: true))
        #expect(match.chosen() == [[], [], []])
        match.likes = Self.likes([Self.whole(2): 0.6], [Self.whole(0): 0.36], [Self.whole(1): 0.9], in: match)
        #expect(match.chosen() == [[Self.whole(2)], [], []])
    }

    @Test("整篇只有一条的，模型说的几张都是它的；好几条的，说是它的、看着明显不像的几张不跟着") func said() {
        var match = Match(prompts: [Prompt(said: [0, 1, 2])], pictures: [Picture(), Picture(), Picture(tiles: 4)])
        match.likes = Self.likes([Self.whole(1): 0.6, Self.whole(0): 0.12], in: match)
        #expect(match.chosen() == [[Self.whole(0), Self.whole(1), Self.whole(2)]], "防：只有一条、作者给了几张的，少了几张")
        match = Match(prompts: [Prompt(said: [0, 1, 2]), Prompt(said: [2])], pictures: [Picture(), Picture(), Picture()])
        match.likes = Self.likes([Self.whole(1): 0.6, Self.whole(0): 0.4], [Self.whole(2): 0.5], in: match)
        #expect(match.chosen() == [[Self.whole(0), Self.whole(1)], [Self.whole(2)]])
    }

    @Test("模型说是那张六宫格、其实有自己单独一张的，不带着整张六宫格；六宫格里没有一格像它的，空着") func sheetOfOthers() {
        var match = Match(prompts: [Prompt(said: [0]), Prompt(said: [0]), Prompt(said: [0])], pictures: [Picture(tiles: 6), Picture()])
        #expect(match.chosen() == [[Self.whole(0)], [Self.whole(0)], [Self.whole(0)]], "没看过图，只能照它说的")
        match.likes = Self.likes([Self.whole(1): 0.6], [Self.tile(0, 2): 0.6], [Self.tile(0, 4): 0.2], in: match)
        #expect(match.chosen() == [[Self.whole(1)], [Self.tile(0, 2), Self.whole(0)], []])
    }

    // MARK: - 在原文第几行

    @Test("头一行在哪：几段圈的、开头一样的几条都找得到；原文里没有的不猜。图照它写着的那一行") func heads() throws {
        func words(_ text: String) -> PromptText.Row { .words(.init(text: text)) }
        let long = "一只纸船漂在清晨的水道上，薄雾，柔光，画面干净，两岸是矮矮的石墙和刚亮起来的灯"
        let text = PromptText(rows: [
            .note("〔图 1〕"), words("首帧图提示词：\(long)。动态提示词：让首帧里的纸船慢慢往前漂"), .blank, .note("〔图 10〕"),
            words("A paper boat, morning, red sail"), words("A paper boat, morning, blue sail"),
        ], media: [1, 10].map { .init(kind: .image, n: $0, file: .init(url: "u\($0)", path: nil)) })
        #expect(text.heads(of: ["\(long)。\n\n让首帧里的纸船慢慢往前漂", "A paper boat, morning, red sail", "A paper boat, morning, blue sail", "没有写过的一条，谁也不认得它"])
                == [1, 4, 5, nil], "防：先给首帧、再让它动的，认不出在哪一行，照先后就对不上")
        #expect(text.media.map { text.row(of: $0) } == [0, 3], "防：〔图 1〕认成〔图 10〕")
    }
}
