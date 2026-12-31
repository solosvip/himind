import Foundation
import Testing
@testable import Agent

// 读一份收藏，AI 交回来的怎么认、怎么核对（知识库第 15 张）。只有计算，不开后台。内容全是编的。
@Suite struct StudyCheckTests {
    static let text = "小林说，手冲水温提到 92 度就不酸了。滤纸先用热水冲一遍。"

    /// 库里有「手冲咖啡」一页一条（t1、c1）
    static let draft: StudyDraft = {
        var draft = StudyDraft()
        let old = KnowledgeStore.PastClaim(id: "s1", text: "水温 90 度就够", who: ["老周"], saved: "2026-01-01", pages: ["n1"])
        draft.show([.init(id: "n1", name: "手冲咖啡", aliases: ["手冲"], what: "一种咖啡", claims: [old], shelf: ["s1": "水温"])])
        return draft
    }()

    static func check(_ json: String, names: [String: [String]] = [PageNames.key("手冲咖啡"): ["n1"], PageNames.key("手冲"): ["n1"]],
                      _ round: StudyCheck.Round = .read) throws -> StudyCheck {
        StudyCheck(try #require(StudyAnswer(json)), draft: draft, finder: QuoteFinder(text), names: names, round: round)
    }

    @Test("读得出：外面包着话、代码块，数写成数、是写成字的都认；不是那个 JSON 的不认") func reads() throws {
        let answer = try #require(StudyAnswer("""
            整理好了：
            ```json
            {"说法":[{"id":1,"内容":" 冲之前先烫杯子 ","看法":"是","放在":["t1",{"页":"[T1]","节":"准备"}]}],"动旧的":[{"id":"c1","怎样":"随便"}]}
            ```
            """))
        #expect(answer.claims == [.init(id: "1", text: "冲之前先烫杯子", opinion: true, spots: [.init(page: "t1"), .init(page: "[T1]", section: "准备")])])
        #expect(answer.turned.first?.how == nil && answer.things.isEmpty)
        for bad in ["好的，我来看看。", "{\"结果\":[]}", "{\"说法\":\"没有\"}", "}{"] { #expect(StudyAnswer(bad) == nil, "\(bad)") }
    }

    @Test("编号、原话、「怎样」不对的各说一句，拿掉那一条，别的照收") func says() throws {
        let check = try Self.check("""
            {"说法":[{"id":"a1","内容":"水温提到 92 度就不酸","原话":"手冲水温提到 92 度就不酸了","放在":[{"页":"t1"}]},
                     {"id":"a2","内容":"编的","原话":"原文没有这句","放在":[{"页":"t1"}]},
                     {"id":"a3","内容":"放错了","原话":"滤纸先用热水冲一遍","放在":[{"页":"t9"}]}],
             "动旧的":[{"id":"c1","怎样":"改成","内容":"水温要到 92 度","凭":"a1"},{"id":"c7","怎样":"不算了"},{"id":"c1","怎样":"不算了"}]}
            """)
        #expect(check.kept.claims.map(\.id) == ["a1"] && check.kept.claims[0].spots == [.init(page: "t1", section: StudyDraft.basics)])
        #expect(check.kept.turned.map(\.id) == ["c1"] && check.kept.turned[0].how == .changed, "一条只动一回；凭这次新写的改，不用另交原话")
        #expect(check.troubles == ["说法 a2 的原话在这份里找不到，要一字不差地抄这份里连着的一小段", "说法 a3 放的页 t9 没有这个编号", "说法 a3 没写放在哪一页",
                                   "「动旧的」里的 c7 不在给你的那几条里"], "\(check.troubles)")
        #expect(check.dropped == ["「编的」：原话在原文中找不到", "「放错了」：没有写放在哪一页"])
    }

    @Test("页上写的几样太长、用了留着的节名：换掉，不退回去；日子写得不对的不要") func tidies() throws {
        let long = String(repeating: "很长的一句", count: 10)
        let check = try Self.check("""
            {"说法":[{"id":"a1","内容":"一句","原话":"滤纸先用热水冲一遍","从":"2026-13-01","到":"2026-07",
                      "放在":[{"页":"t1","节":"结论","小名字":"\(long)","短句":"\(long)","时间线":"换了滤纸"}]}]}
            """)
        #expect(check.troubles.isEmpty && check.kept.claims[0].since.isEmpty && check.kept.claims[0].until == "2026-07")
        #expect(check.kept.claims[0].spots == [.init(page: "t1", section: StudyDraft.basics, event: "换了滤纸")])
        #expect(["2026", "2026-07", "2026-07-30"].allSatisfy { StudyCheck.day($0) == $0 })
        #expect(["去年", "2026-7", "2026-07-32", "2026/07/01"].allSatisfy { StudyCheck.day($0).isEmpty })
    }

    @Test("重名：和库里的一页、这次开的另一样一样的，说得出是哪一页；名字后面补上括号，重名的别名不要") func names() throws {
        let check = try Self.check("""
            {"东西":[{"id":"新1","名":"手冲咖啡","别名":["手冲","细口壶冲"],"是什么":"一家店，在巷子里","归在哪下面":"新1"},
                     {"id":"新2","名":"滤纸","归在哪下面":"t1"},{"id":"新3","名":"滤纸","归在哪下面":"t1"},{"id":"新2","名":"重号的"},{"id":"新4","名":""}],
             "补别名":[{"id":"t1","别名":["滤纸","手冲法"]}]}
            """)
        #expect(check.kept.things.map(\.name) == ["手冲咖啡（一家店）", "滤纸", "滤纸（手冲咖啡）"], "\(check.kept.things)")
        #expect(check.kept.things[0].aliases == ["细口壶冲"] && check.kept.things[0].under.isEmpty)
        #expect(check.clashes.map(\.name) == ["手冲", "手冲咖啡"] && check.clashes.allSatisfy { $0.code == "t1" })
        #expect(check.kept.aliases == [.init(id: "t1", aliases: ["手冲法"])], "和别的一页重名的不添")
        #expect(check.troubles.count == 3, "\(check.troubles)")
    }

    @Test("再看一眼：只认合并和动旧的，不要原话；「一样」不算") func glances() throws {
        let check = try Self.check("""
            {"说法":[{"id":"a1","内容":"不该在这儿"}],"合并":[{"留":"t1","并进来":"t1"},{"留":"t1","并进来":"t8"}],"动旧的":[{"id":"c1","怎样":"不算了","凭":"c9"}]}
            """, .glance)
        #expect(check.kept.claims.isEmpty && check.kept.joins.isEmpty && check.kept.turned == [.init(id: "c1", how: .ended)])
        #expect(check.troubles == ["「合并」里的 t8 没有这个编号"], "\(check.troubles)")
        #expect(try Self.check(#"{"动旧的":[{"id":"c1","怎样":"一样"}]}"#, .glance).kept.turned.isEmpty)
    }

    @Test("跟着改：只认列给它的几条、几页；没有「说错了」；页头和原来一样的不算") func follows() throws {
        let round = StudyCheck.Round.follow(claims: [0], pages: [0])
        let check = try Self.check("""
            {"动旧的":[{"id":"c1","靠着":"水温 90 度","怎样":"改成","内容":"水温看豆子","凭":"c1","为什么":"壶换了"}],"页头":[{"id":"t1","是什么":"一种咖啡"},{"id":"t2","是什么":"别的"}],
             "合并":[{"留":"t1","并进来":"t2"}]}
            """, round)
        #expect(check.kept.turned.map(\.text) == ["水温看豆子"] && check.kept.heads.isEmpty && check.kept.joins.isEmpty)
        #expect(check.troubles == ["「页头」里的 t2 不在给你的那几页里"], "\(check.troubles)")
        #expect(try Self.check(#"{"动旧的":[{"id":"c1","怎样":"说错了"}]}"#, round).troubles == ["动 c1 的「怎样」只能是：不算了、改成、说不准"])
        #expect(try Self.check(#"{"动旧的":[{"id":"c1","怎样":"不算了"}]}"#, .follow(claims: [], pages: [])).troubles == ["「动旧的」里的 c1 不在给你的那几条里"])
        #expect(try Self.check(#"{"页头":[{"id":"t1","是什么":"一种冲法"}]}"#, round).kept.heads == [.init(id: "t1", what: "一种冲法")])
    }

    @Test("收下以后，它起的号接着编下去，下一问指得着；刚写的那条又改，就地改") func drafts() throws {
        var draft = Self.draft
        let finder = QuoteFinder(Self.text)
        let first = try Self.check("""
            {"东西":[{"id":"新1","名":"滤纸","归在哪下面":"t1"}],
             "说法":[{"id":"a1","内容":"先烫滤纸","原话":"滤纸先用热水冲一遍","放在":[{"页":"新1","节":"准备"},{"页":"t1"},{"页":"新1","节":"又写一遍"}]}],
             "动旧的":[{"id":"c1","怎样":"改成","内容":"水温要到 92 度","原话":"手冲水温提到 92 度就不酸了","从":"2026-11"}]}
            """)
        let taken = draft.take(first.kept, finder, saved: "2026-11-10")
        #expect(taken.pages == [1] && taken.claims == [1, 2] && draft.pages[1].under == "t1")
        let spots = draft.claims.map(\.spots)
        #expect(spots[1].map(\.page) == ["t2", "t1"] && spots[2] == [.init(page: "t1", section: "水温")], "\(spots)")
        #expect(draft.claims[0].how == .changed && draft.claims[0].became == "c3" && draft.claims[0].from == "2026-11")
        #expect(draft.claims[2].said.who.isEmpty, "改过以后是这一份说的，不再算老周说的")
        let page = draft.text(ofPage: 0)
        #expect(page.hasPrefix("## 手冲咖啡 [t1]　又叫：手冲\n是什么：一种咖啡\n节：") && page.contains("c3 水温要到 92 度") && !page.contains("90 度"), "\(page)")

        var again = StudyAnswer()
        again.turned = [.init(id: "c3", how: .changed, text: "水温要到 93 度")]
        #expect(draft.take(again, finder, saved: "2026-11-10").claims.isEmpty && draft.claims.count == 3)
        #expect(draft.claims[2].said.text == "水温要到 93 度" && draft.claims[2].said.since == "2026-11" && draft.claims[0].became == "c3")
    }

    @Test("是不是作者自己说的：没写、写「作者」、照他的名字或账号写的都算；括号里写的是他在哪说的") func speaks() {
        func author(_ who: String) -> Bool { Speaker.isAuthor(who, "小林", byline: "小林（@lin）") }
        #expect(["", "作者", "博主", "我", "小林", "小林（@lin）", "@lin", "lin", "小林（推文作者）"].allSatisfy(author))
        #expect(!["老周", "老周（小林转述）", "《冲煮手册》", "小林的朋友"].contains(where: author))
        #expect(Speaker.name("老周（评论里）") == "老周" && Speaker.name("（没有名字）") == "（没有名字）")
    }

    @Test("提示词原文换成一句话，前后的字不动；不在里面的不管") func prompts() {
        let body = "先看这段：\n画一只纸船，\n漂在茶杯里。\n画完再调色。"
        #expect(Library.without(["画一只纸船，漂在茶杯里", "没有的一段"], body) == "先看这段：\n\(Library.promptNote)。\n画完再调色。")
        #expect(Library.without([], body) == body)
    }
}
