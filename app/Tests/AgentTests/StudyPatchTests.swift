import Foundation
import Testing
@testable import Agent

// 读收藏时有几条不对：只退这几条，换上去，别的一个字不动（知识库第 41 张）。只有计算，不开后台。内容全是编的。
/// 防：为一句抄错的原话把两三万字重写一遍；收下过的跟着变样；它又整份交了一遍，多出来的混进去；说了是同一样，放在它那里的几条没跟过去。
@Suite struct StudyPatchTests {
    static let whole = StudyAnswer("""
        {"东西":[{"id":"新1","名":"手冲咖啡","别名":["细口壶冲"],"是什么":"一种冲法"},{"id":"新2","名":"滤纸","归在哪下面":"新1"}],
         "说法":[{"id":"a1","内容":"先烫滤纸","原话":"滤纸先用热水冲一遍","放在":[{"页":"新1","节":"准备"},{"页":"新2"}]},
                 {"id":"a2","内容":"编的","原话":"没有这句","放在":[{"页":"新2","短句":"编的短句"}]},
                 {"id":"a3","内容":"水温要到 92 度","原话":"手冲水温提到 92 度","看法":true,"放在":[{"页":"新1"}]}],
         "动旧的":[{"id":"c7","怎样":"不算了"}]}
        """)!

    private static func merged(_ rows: Set<StudyAnswer.Row>, clashes: Set<String> = [], _ json: String) throws -> StudyAnswer {
        StudyPatch(answer: whole, rows: rows, clashes: clashes).merged(try #require(StudyAnswer(json)))
    }

    @Test("退回去的只带不对的几条，说清只交这几条；没有重名的不提重名") func asks() {
        let again = StudyPatch(answer: Self.whole, rows: [.claim("a2"), .turned("c7")]).again(["说法 a2 的原话在这份里找不到"])
        #expect(again.answer.contains(#"{"id":"a2","内容":"编的","原话":"没有这句","放在":[{"短句":"编的短句","页":"新2"}]}"#), "\(again.answer)")
        #expect(again.answer.contains(#""动旧的":[{"id":"c7","怎样":"不算了"}]"#) && again.answer.contains("新1 手冲咖啡、新2 滤纸"))
        #expect(!again.answer.contains("先烫滤纸") && !again.answer.contains("92 度"), "收下了的不带")
        #expect(again.ask.contains("- 说法 a2 的原话在这份里找不到") && again.ask.contains("收下的不要再交一遍") && !again.ask.contains("合并"))
        let clash = StudyPatch(answer: Self.whole, rows: [.thing("新1")], clashes: ["新1"]).again(["甲"])
        #expect(clash.answer.contains("a3 水温要到 92 度　放在：新1") && clash.ask.contains("「合并」"), "要拿新写的去比旧的，给它看写了哪几条")
    }

    @Test("写给它看的，读回来和原来一样") func written() {
        var old = Self.whole
        old.turned = [.init(id: "c1", how: .changed, text: "改好的", why: "换了壶", spots: [.init(page: "t1", label: "壶")], sameDays: true, leans: "旧壶")]
        old.turned[0].from = "照旧"
        old.aliases = [.init(id: "t1", aliases: ["冲咖啡"])]
        old.joins = [.init(keep: "t1", gone: "t2", why: "一回事")]
        old.heads = [.init(id: "t1", what: "一种\"冲法\"")]
        #expect(StudyAnswer(old.json) == old, "\(old.json)")
    }

    @Test("点了名的换掉，先后照旧；没点名的它又交了一遍也不要，多出来的不要；没重写的留着原来那条") func swaps() throws {
        let made = try Self.merged([.claim("a2"), .turned("c7")], """
            {"东西":[{"id":"新2","名":"改了名的滤纸"},{"id":"新9","名":"没人用的一样"}],
             "说法":[{"id":"a1","内容":"收下过的，换了个说法"},{"id":"a2","内容":"改好了","原话":"滤纸先用热水冲一遍","放在":[{"页":"新8"}]},{"id":"a8","内容":"多出来的"}],
             "动旧的":[{"id":"c1","怎样":"不算了"}]}
            """)
        #expect(made.claims.map(\.text) == ["先烫滤纸", "改好了", "水温要到 92 度"] && made.claims[0] == Self.whole.claims[0] && made.claims[2] == Self.whole.claims[2])
        #expect(made.things == Self.whole.things, "\(made.things)")
        #expect(made.turned.map(\.id) == ["c7", "c1"], "旧的那几条，编号写错了的换个号交回来")
        let added = try Self.merged([.claim("a2")], #"{"东西":[{"id":"新3","名":"滤杯"}],"说法":[{"id":"a2","内容":"改好了","放在":[{"页":"新3"}]}]}"#)
        #expect(added.things.map(\.name) == ["手冲咖啡", "滤纸", "滤杯"], "改了以后用得着的一样，补上")
        #expect(try Self.merged([.claim("a2")], #"{"说法":[]}"#) == Self.whole)
    }

    @Test("重名的说是同一样：只回一格「合并」，放在它那里的几条、挂在它下面的都挪过去，它的叫法添成别名；写反了也认", arguments: [
        #"{"合并":[{"留":"t1","并进来":"新1"}],"动旧的":[{"id":"c1","怎样":"一样"}]}"#, #"{"合并":[{"留":"新1","并进来":"[T1]"}],"动旧的":[{"id":"c1","怎样":"一样"}]}"#,
    ]) func joins(_ json: String) throws {
        let made = try Self.merged([.thing("新1")], clashes: ["新1"], json)
        #expect(made.things.map(\.id) == ["新2"] && made.things[0].under == "t1", "\(made.things)")
        #expect(made.aliases == [.init(id: "t1", aliases: ["手冲咖啡", "细口壶冲"])] && made.joins.isEmpty)
        #expect(made.claims.map { $0.spots.map(\.page) } == [["t1", "新2"], ["新2"], ["t1"]] && made.claims.map(\.text) == Self.whole.claims.map(\.text))
        #expect(made.turned.map(\.id) == ["c7", "c1"], "库里那一页的旧说法，跟着动的也收")
    }

    @Test("重名的：不是同一样，只换名字；没写「合并」、直接把几条改到库里那一页的，也算同一样") func renames() throws {
        let other = try Self.merged([.thing("新1")], clashes: ["新1"], #"{"东西":[{"id":"新1","名":"手冲咖啡（一家店）"}]}"#)
        #expect(other.things.map(\.name) == ["手冲咖啡（一家店）", "滤纸"] && other.claims == Self.whole.claims)
        let moved = try Self.merged([.thing("新1")], clashes: ["新1"], """
            {"说法":[{"id":"a1","内容":"先烫滤纸","放在":[{"页":"t1"},{"页":"新2"}]},{"id":"a3","内容":"水温要到 92 度","放在":[{"页":"t1"}]}]}
            """)
        #expect(moved.things.map(\.id) == ["新2"] && moved.things[0].under == "t1" && moved.aliases.first?.id == "t1", "\(moved)")
    }

    @Test("没编号的、两条编成一个号的，另编一个号：退回去说得清是哪一条") func numbers() {
        let read = StudyAnswer(#"{"说法":[{"id":"a1","内容":"甲"},{"id":"a1","内容":"乙"},{"内容":"丙"},{"id":"a2","内容":"丁"}]}"#)
        #expect(read?.claims.map(\.id) == ["a1", "a3", "a4", "a2"], "\(read?.claims.map(\.id) ?? [])")
    }

    @Test("JSON 只坏了标点的自己补上，不为一个引号重写一遍；好的一个字不动；真读不出来的照旧认不得") func mends() {
        let bad = """
            {"说法":[{"id":"a1","内容":"他说"好", 然后走了","原话":"第一行
            第二行","放在":[{"页":"t1","短句":"叫"灯塔""},]},{"id":"a2","内容":"放在 C:\\杯子 里"}],}
            """
        let read = StudyAnswer(bad)
        #expect(read?.claims.map(\.text) == [#"他说"好", 然后走了"#, #"放在 C:\杯子 里"#], "\(MendedJSON.mended(bad))")
        #expect(read?.claims.first?.quote == "第一行\n第二行" && read?.claims.first?.spots.first?.short == #"叫"灯塔""#)
        for good in [#"{"a":[]}"#, #"{"a":"x\"y\\","b":[1, 2],"c":{"d":true}}"#] { #expect(MendedJSON.mended(good) == good) }
        #expect(StudyAnswer(#"{"说法":[{"id":"a1","内容":"写到一半"#) == nil)
    }
}
