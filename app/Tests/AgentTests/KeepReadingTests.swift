import Foundation
import Shared
import Testing
@testable import Agent

/// 聊着整理时它回的怎么认（知识库第 42 张）：接着聊、去查、说的是别的、交来一页；一页怎么拆成一行一件事。不开后台，内容是编的。
/// 防：把写好的一页当成话摆出来、回话混进正文、出处的号认错、表和代码框拆散了。
@Suite struct KeepReadingTests {
    // MARK: - 聊天里记的那一句

    @Test("点的是哪几条、补进哪一页，从记下的那一句认得回来；题目里带着顿号、书名号的也分得开；题目太长的断在标点上；以前摆一屏交出去的那一句还看得到") func remembersItems() {
        let items = [("x/1", "番茄、黄瓜《一起种》"), ("web/a.example/番茄", "第二条")].map { (key: $0.0, title: $0.1) }
        let place = KeepWords.place(items, page: ("n0000000001", "阳台种番茄"))
        #expect(KeepWords.keys(in: place)?.items == ["x/1", "web/a.example/番茄"] && KeepWords.keys(in: place)?.topic == "n0000000001", "\(place)")
        #expect(KeepWords.title(in: place) == "番茄、黄瓜《一起种》 等 2 条")
        #expect(KeepWords.keys(in: KeepWords.place([items[1]], page: nil))?.topic == nil)
        #expect(KeepWords.keys(in: "随便说了一句") == nil && KeepWords.keys(in: nil) == nil)
        #expect(KeepWords.brief("种番茄最要紧的是盆够大，别的都好说，水和光照跟着天气走就行") == "种番茄最要紧的是盆够大，别的都好说…", "断在标点上")
        #expect(KeepWords.brief("短的不截") == "短的不截")
        #expect(KeepWords.chosen(in: "把摆出来的一屏点好交了：以后用在：阳台种菜") == "以后用在：阳台种菜" && KeepWords.chosen(in: place) == nil)
    }

    @Test("接着聊的时候，他正看着别的收藏、选中了字、点着一句的才告诉它；看着的就是这一条的不用说") func tellsPlace() {
        #expect(KeepWords.beside("正看着 x/1《番茄》", ["x/1"]) == nil && KeepWords.beside(nil, ["x/1"]) == nil)
        #expect(KeepWords.beside("正看着 x/2《黄瓜》", ["x/1"]) == "正看着 x/2《黄瓜》")
        #expect(KeepWords.beside("正看着 x/1《番茄》，\(PickedWords.lead)「盆要大」", ["x/1"]) != nil)
    }

    @Test("听得出他要存进知识库：换着说法都算；问有没有、问怎么用、说自动存的不算；单子上的编号要带来源，一回最多这么多条") func hearsKeeping() {
        for one in ["番茄那几条存到知识库", "把这条放进知识库里", "整理到知识库", "这篇沉淀进我的知识库吧"] { #expect(AssistantOrder.asksKeeping(one), "\(one)") }
        for one in ["知识库里有讲番茄的吗", "存到知识库以后怎么用？", "以后新收的自动读进知识库", "这条讲了什么"] { #expect(!AssistantOrder.asksKeeping(one), "\(one)") }
        #expect(AssistantOrder(#"{"do":[{"keep":["x/9901","x/9901"],"into":" 阳台种番茄 "}]}"#) == .keep(.init(keys: ["x/9901"], into: "阳台种番茄")))
        let many = (0...AssistantKeepAPI.mostItems).map { #""x/\#($0)""# }.joined(separator: ",")
        for (order, why) in [(#""第一条""#, "编号"), (many, "最多整理")] {
            let read = AssistantOrder(#"{"do":[{"keep":[\#(order)]}]}"#)
            if case .broken(let told) = read { #expect(told.contains(why), "\(told)") } else { Issue.record("\(read)") }
        }
    }

    // MARK: - 一问带什么

    private static func material(_ id: String, _ text: String) -> ReportMaterial {
        .init(source: .init(key: "x/\(id)", kind: .item, title: text, author: "阿禾"), page: text, full: text)
    }

    @Test("每一问都把要带的带全：号跟着收藏走，没转成文字的视频说看不到；说得太多时头一句看法留着，离现在近的留着，中间的不带") func asks() {
        var ask = KeepAsk(heads: [Self.material("1", "盆要大")], near: [Self.material("2", "侧枝早点打")], unheard: ["x/1": 2], wish: "只要做法")
        for key in ["x/1", "x/2"] { ask.numbers.add(key) }
        let first = ask.text(in: 1000)
        #expect(first.contains("他说：「只要做法」。") && first.contains("[1]\n盆要大") && first.contains("2 个视频还没有转成文字") && first.contains("[2]\n侧枝早点打"), "\(first)")
        #expect(first.contains("他的知识体系里还没有讲这件事的。") && !first.contains("先看他这句回的是什么"), "\(first)")
        #expect(ask.seen.map(\.key) == ["x/1", "x/2"])
        ask.talk = [.init(said: "", answer: "看法[[x/1]]")] + (1...3).map { .init(said: "第\($0)句", answer: String(repeating: "长", count: 5000)) }
        ask.now = "写吧"
        let next = ask.text(in: 1000)
        #expect(next.contains("看法[1]"), "防：把头一句看法丢了")
        #expect(!next.contains("第1句") && next.contains("第2句") && next.contains("第3句") && next.contains("----- 他回 -----\n写吧"))
    }

    @Test("它说的 [1] 换成点得开的小数字，没有这一号的、写着 [补] 的去掉；再交给它时换回号") func numbers() {
        var numbers = KeepNumbers()
        #expect(numbers.add("x/1") == 1 && numbers.add("x/2") == 2 && numbers.add("x/1") == 1, "同一条只有一个号")
        #expect(numbers.shown("盆要大[1]，早点打[1，2][9]，朝南[补]。") == "盆要大[[x/1]]，早点打[[x/1]][[x/2]]，朝南。", "\(numbers.shown("盆要大[1]，早点打[1，2][9]，朝南[补]。"))")
        #expect(numbers.told("盆要大[[x/1]]，早点打[[x/2]]。") == "盆要大[1]，早点打[2]。" && numbers[3] == nil && numbers.mark("x/9").isEmpty)
    }

    // MARK: - 他回了一句，它怎么接

    @Test("去查、别的、接着聊、交来一页分得清；末尾连着的几行才是回话，正文里引的不算；一页包在代码框里、前面带了一句的也认") func replies() {
        #expect(KeepReply("去查") == .look && KeepReply("「去查」。\n") == .look && KeepReply("别的") == .other)
        #expect(KeepReply("他说过：\n> 盆要大\n我看是对的。\n\n> 写成一页\n> 「先看看」\n> 「盆」那句去掉") == .said("他说过：\n> 盆要大\n我看是对的。", replies: ["写成一页", "先看看", "「盆」那句去掉"]))
        #expect(KeepReply("别的我再想想") == .said("别的我再想想", replies: []), "防：开头有这两个字就当成别的事")
        let text = KeepModel.page([KeepModel.pot]), page = KeepPage(reading: text)
        #expect(page.title == "阳台种番茄" && page.sections.first?.rows == [.init(label: "花盆", text: "口径 30 厘米起", cites: [1])], "\(page)")
        let boxed = KeepReply("好，写好了：\n\n```markdown\n\(text)\n```")
        #expect(KeepReply(text) == .page(page) && boxed == .page(page), "\(boxed)")
        #expect(KeepReply("# 只有一个标题") == .said("# 只有一个标题", replies: []))
        #expect(KeepReply(text + "\n\n> 再补一行\n> 先这样") == .page(page), "防：末尾那几句回话写进了页里")
        #expect(KeepPage(reading: "# 浇水\n\n一句话：土面干了再浇\n\n## 怎么浇\n- 一次浇透").line == "土面干了再浇")
    }

    @Test("正写着的时候：写的是一页只说在写哪一页，末尾的回话、「去查」两个字都不露") func live() {
        #expect(KeepReply.live("") == .nothing && KeepReply.live("去") == .nothing && KeepReply.live("别的\n") == .nothing)
        #expect(KeepReply.live("去年也有人说") == .said("去年也有人说") && KeepReply.live("盆要大\n\n> 写") == .said("盆要大"))
        #expect(KeepReply.live("# 阳台") == .page("") && KeepReply.live("# 阳台种番茄\n\n盆") == .page("阳台种番茄"))
    }

    // MARK: - 一页怎么拆

    @Test("一行一件事：小名字、加粗、几处出处、列表的几种写法都认；题目里带着一句话的拆开；同名的两节并成一节，占了页上另有用处的名字的换掉") func rows() {
        let page = KeepPage(reading: """
            # 种番茄：盆要大

            ## 浇水
            - **什么时候**：早上浇[1][2]
            2. 一回浇透 [1, 2]
            ## 有争议
            * 侧枝：看天 [补]
            ## 浇水
            - 雨天：不浇
            ## 出处
            - [1] 阿禾
            """)
        #expect(page.title == "种番茄" && page.line == "盆要大" && page.sections.map(\.name) == ["浇水", "基本情况"], "\(page)")
        #expect(page.sections[0].rows == [.init(label: "什么时候", text: "早上浇", cites: [1, 2]), .init(text: "一回浇透", cites: [1, 2]), .init(label: "雨天", text: "不浇")],
                "\(page.sections[0].rows)")
        #expect(page.sections[1].rows == [.init(label: "侧枝", text: "看天")])
        #expect(KeepPage.Row(text: "删").isGone && !KeepPage.Row(text: "删掉侧枝").isGone)
    }

    @Test("表一格一格记着，写在表外面的出处算那一行的；代码框原样留着，一整节都是它的连说明一起收进「拿去用」") func tablesAndCode() {
        let page = KeepPage(reading: """
            # 浇水
            看天浇。
            ## 看天
            | 天气 | 浇几回 | |
            |---|---|---|
            | 晴天 | 一回 | [1] |
            | 阴天 | 不浇 [2] |
            ## 每天看一眼
            用法：照着勾
            ```
            # 今天
            - 土面干了没有
            ```
            ## 怎么做
            - 先看土[1]
            - 再浇[1]
            - 记下来：抄这一段
            ```
            日期
            ```
            """)
        let table = page.sections[0]
        #expect(table.head == ["天气", "浇几回"] && table.rows.map(\.cells) == [["晴天", "一回"], ["阴天", "不浇"]] && table.rows.map(\.cites) == [[1], [2]], "\(table)")
        #expect(page.handy == [.init(title: "每天看一眼", note: "照着勾", text: "# 今天\n- 土面干了没有"), .init(title: "记下来", note: "", text: "日期")], "\(page.handy)")
        #expect(page.sections.last?.rows.map(\.whole) == ["先看土", "再浇", "记下来：抄这一段"], "\(page.sections)")
        #expect(KeepPage.cells("| 甲 | | 乙 |") == ["甲", "", "乙"])
    }

    // MARK: - 一格一格取

    @Test("一格一格取：数当字、一个东西当一串都认；太长的截短；照抄的格子一字不动") func readsFields() throws {
        let one = try #require(KeepFields(reply: #"好的：{"话":"说\n得对","数":3,"号":"第 2 行","行":{"号":1},"图":["[1]",2],"长":"一二三四五六"} 完"#))
        #expect(one.text("话") == "说 得对" && one.whole("话") == "说\n得对" && one.text("数") == "3" && one.number("号") == 2)
        #expect(one.rows("行").map { $0.number("号") } == [1] && one.numbers("图") == [1, 2])
        #expect(one.text("长", most: 4) == "一二三…")
        #expect(KeepFields(reply: "我写不出来") == nil)
    }
}
