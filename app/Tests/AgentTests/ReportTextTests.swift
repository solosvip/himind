import Foundation
import Shared
import Testing
@testable import Agent

/// 报告的正文（助手第 06 张）：认成一块块、逐句核对、长的原文挑着带。只认字，不开后台；内容全是编的。
/// 防：对不上原文的话留在报告里、去掉一句把后面的带歪、表格被原话里的竖线切开、图摆到不相干的地方。
@Suite struct ReportTextTests {
    typealias Block = ReportText.Block
    typealias Check = ReportCheck

    private static let deep = "阳台种番茄，土要十五厘米深，浇水三天一回。侧芽长到五厘米就掰掉。", daily = "I never prune mine. Water it every day | rain or shine."

    private func check(_ topic: String = "番茄怎么种") -> Check {
        .init(sources: ["x/1": .init(full: Self.deep, given: Self.deep, asked: topic), "x/2": .init(full: Self.daily, given: Self.daily, asked: topic),
                        "n1": .init(full: nil, given: "番茄：一株结 40 个", asked: topic)])
    }

    @Test("认得出小标题、段落、一步步、几点、表格和图；写回去再认一遍一样") func reads() {
        let report = ReportText("""
            先说答案[[x/2|every day | rain or shine]]。
            ## **怎么种**[[x/1|编的]]
            1. 装土
            [图 x/1 图2] 装好的土
            [视频 x/1 视频1]
            2、浇水
            3.5 倍的水太多
            - 甲
            * 乙
            | 比什么 | 甲 | 乙 |
            |---|:--:|---|
            | 浇水 | 三天[[x/2|every day | rain or shine]] | 每天 |
            | 掰芽 | 掰 |

            [图 p12] 画出来的样子
            - [图 x/2 图1] 架子
            """)
        let figure = { (key: String, kind: ReportText.Figure.Kind, n: Int, text: String) in ReportText.Figure(key: key, kind: kind, n: n, text: text) }
        let good: [Block] = [
            .text("先说答案[[x/2|every day | rain or shine]]。"), .heading("怎么种"),
            .list([.init(text: "装土", figures: [figure("x/1", .image, 2, "装好的土"), figure("x/1", .video, 1, "")]), .init(text: "浇水")], ordered: true),
            .text("3.5 倍的水太多"), .list([.init(text: "甲"), .init(text: "乙")], ordered: false),
            .table(head: ["比什么", "甲", "乙"], rows: [["浇水", "三天[[x/2|every day | rain or shine]]", "每天"], ["掰芽", "掰", ""]]),
            .figures([figure("p12", .made, 0, "画出来的样子"), figure("x/2", .image, 1, "架子")]),
        ]
        #expect(report.blocks.count == good.count)
        for (one, wanted) in zip(report.blocks, good) { #expect(one == wanted, "\(one)") }
        #expect(ReportText(report.markdown) == report, "\(report.markdown)")
        #expect(report.keys == ["x/2", "x/1", "p12"], "\(report.keys)")
        #expect(ReportText.drafted("# 番茄怎么种\n先说答案。\n## 怎么", whole: false).blocks == [.text("先说答案。")], "题目不重写一遍，没写完的那块不给看")
        #expect(ReportText.drafted("1. 装土\n2. 浇", whole: false).blocks == [.list([.init(text: "装土")], ordered: true)], "写好的几步先给看")
        #expect(ReportText("1. 15 天浇一回\n\n2、3 天掰一回").blocks == [.list([.init(text: "15 天浇一回")], ordered: true), .text("2、3 天掰一回")],
                "点后面空了一格的是第几步，挨着数字的不是")
        #expect(ReportText.drafted("| | 甲 |\n|---|---|\n| 浇水 | 三天 |\n| 掰", whole: false).blocks == [.table(head: ["", "甲"], rows: [["浇水", "三天"]])])
        #expect(ReportText.drafted("```markdown\n先说答案。\n```", whole: true).blocks == [.text("先说答案。")])
    }

    @Test("拆句：接起来一字不差，记号里的标点不算，句号后面的记号归前一句") func sentences() {
        for text in ["一句。两句！[[x/1|他说。对！]]三句", "他说「好。」然后走了；又回来", "没有标点", "一[[x/1|甲。乙]]。 二", "", "价钱？！不知道\n下一行", "一（二。三", "（。）（", "一（二\n三）四", "一。[[x/1|甲]]，二。三"] {
            #expect(Check.sentences(text).joined() == text)
        }
        #expect(Check.sentences("一句。[[x/1|他说。对！]]二句。") == ["一句。[[x/1|他说。对！]]", "二句。"])
        #expect(Check.sentences("一句。[[x/1|他说]]，接着说。二句。") == ["一句。[[x/1|他说]]，接着说。", "二句。"])
        #expect(Check.sentences("他说「好。」然后走了。") == ["他说「好。」", "然后走了。"])
        #expect(Check.sentences("先浇水（一天一回；下雨不浇。）再施肥。") == ["先浇水（一天一回；下雨不浇。）", "再施肥。"], "括号里的不拆开")
    }

    @Test("对得上的留着、换成原文里的那一句；编的原话、没影的数、没出处的、没给过的编号都挑出来") func finds() {
        let (checked, faults) = check().run(ReportText("""
            土要 15 厘米深[[x/1|土要十五厘米深, 浇水三天一回]]。每天浇[[x/2|「water it every day」]]。一株结 40 个[[n1|随便写的]]。
            - 施肥要用八百克[[x/1|施肥八百克]]。
            - 侧芽长到 9 厘米掰掉[[x/1|侧芽长到五厘米就掰掉]]。
            - 这一点写了半天却没说是哪一条讲的。
            - 有人说要搭架子[[x/9|要搭架子]]。
            - 下面分开说：
            - 算下来一个月浇 10 回[[x/1|浇水三天一回]]。
            - 掰芽这件事两边说反了[[x/1]]。
            """))
        #expect(checked.blocks.first == .text("土要 15 厘米深[[x/1|土要十五厘米深，浇水三天一回]]。每天浇[[x/2|Water it every day]]。一株结 40 个[[n1]]。"), "\(checked.blocks[0])")
        #expect(faults.map(\.at) == [3, 4, 5, 6, 9], "\(faults)")
        #expect(faults.map { $0.why.joined() }.enumerated().allSatisfy { $1.contains(["找不到", "9 厘米", "没写凭哪一条", "没有给过", "没有照抄原话"][$0]) }, "\(faults.map(\.why))")
    }

    @Test("重写一回还对不上的整句去掉：一步没了就没那一步，格子写「没写到」，空了的一节连小标题一起去掉；开头的答话没写出处也留着") func settles() {
        let check = check()
        let (first, faults) = check.run(ReportText("""
            两种种法都有人用，看你有没有空。
            ## 怎么种
            1. 土要 15 厘米深[[x/1|土要十五厘米深]]；施肥八百克[[x/1|施肥八百克]]。
            2. 施肥一共 800 克[[x/1|施肥]]。
            3. 三天浇一回[[x/1|浇水三天一回]]。
            | | 甲 | 乙 |
            | 浇水 | 三天[[x/1|三天一回]] | 每天[[x/2|every single day]] |
            | 花多少 | 30 元 | 50 元 |
            ## 花多少钱
            一共要花 90 元，不算贵也不算便宜。
            ## 没弄清的
            多久结果，这几条都没有写清楚。
            """))
        #expect(faults.count == 6, "\(faults)")
        let redone = Check.redone(first, ReportScript.redone("""
            【3】每天[[x/2|Water it every day]]
            【6】这句是我概括的，去掉这句。
            """, faults))
        #expect(redone.blocks[2] == first.blocks[2], "没提到的先不动")
        let (second, left) = check.run(redone)
        let settled = Check.settled(second, without: left)
        #expect(settled.blocks == [
            .text("两种种法都有人用，看你有没有空。"), .heading("怎么种"),
            .list([.init(text: "土要 15 厘米深[[x/1|土要十五厘米深]]。"), .init(text: "三天浇一回[[x/1|浇水三天一回]]。")], ordered: true),
            .table(head: ["", "甲", "乙"], rows: [["浇水", "三天[[x/1|三天一回]]", "每天[[x/2|Water it every day]]"]]),
            .heading("没弄清的"), .text("多久结果，这几条都没有写清楚。"),
        ], "\(settled.markdown)")
        #expect(check.run(settled).faults.isEmpty, "\(check.run(settled).faults)")
    }

    @Test("叫它改一句，它把整段又写了一遍：有过的那几句不再要，只换上改的；剩一半的加粗星号去掉") func redoesOnce() {
        let first = ReportText("土要十五厘米深[[x/1|土要十五厘米深]]。每天浇很多水[[x/1|很多水]]。侧芽要掰[[x/1|掰掉]]。\n\n别的一段。")
        let whole = Check.redone(first, [1: "土要十五厘米深[[x/1|土要十五厘米深]]。三天浇一回[[x/1|浇水三天一回]]。侧芽要掰。"])
        #expect(whole.blocks == [.text("土要十五厘米深[[x/1|土要十五厘米深]]。三天浇一回[[x/1|浇水三天一回]]。侧芽要掰[[x/1|掰掉]]。"), .text("别的一段。")], "\(whole.blocks)")
        #expect(Check.redone(first, [1: "土要十五厘米深。", 2: "**侧芽要早掰。"]).blocks[0] == .text("土要十五厘米深[[x/1|土要十五厘米深]]。侧芽要早掰。"))
    }

    @Test("写着「算下来」的数，程序照原文里的几个数再算一遍：算错的、没来处的都挑出来，汉字写的也算") func reckons() {
        let bill = "种一季番茄的账：六个盆九十，土一百二，苗三十，架子四十五，肥二十。收了十一斤。浇水三天一回。"
        let check = Check(sources: ["x/1": .init(full: bill, given: bill, asked: "")])
        let faults = check.run(ReportText(["算下来一共一百二十七块", "算下来一共三百零五块", "算下来 305 块收 11 斤，一斤 27.7 块", "算下来一共 300 块左右", "一共三百零五块",
                                           "算下来一个月浇 10 回", "算下来一共 315 块", "六个盆花了九十", "二十多斤没有，十一斤是有的",
                                           "算下来共二百八十七，除以十一，约二十六块一斤", "算下来共三百零五，除以十一，约二十八块一斤"]
            .map { "- \($0)[[x/1|浇水三天一回]]。" }.joined(separator: "\n"))).faults
        #expect(faults.map(\.at) == [0, 4, 6, 9], "\(faults)")
        #expect(faults.first?.why.first?.contains("算不出来") == true, "\(faults)")
        let shares = ReportSums(["从 80 涨到 120", "一天写 300 字"])
        for (said, number, isRight) in [("算下来涨了 50%", "50%", true), ("算下来涨了 60%", "60%", false), ("算下来一年 109500 字", "109500 字", true),
                                        ("算下来一年大约 11 万字", "11 万字", true), ("算下来一年 13 万字", "13 万字", false)] {
            #expect(shares.wrong([number], in: said).isEmpty == isRight, "\(said)")
        }
        for (written, digits) in ["一百零五斤": "105斤", "三万五": "35000", "十二点五": "12.5", "三四十天": "三四十天", "二十几个": "二十几个", "万一下雨": "万一下雨", "六个": "六个"] {
            #expect(ReportSums.arabic(written) == digits, "\(written)")
        }
    }

    @Test("记号当话用了的，把照抄的原话写出来；原话是外文的先让它用中文写，写不好再照抄。读得通的一个字不动") func speaks() {
        let (checked, faults) = check().run(ReportText("""
            先说答案。
            - 甲（x/1）说[[x/1|浇水三天一回]]。
            - 掰侧芽：[[x/1|侧芽长到五厘米就掰掉]]
            - [[x/1|土要十五厘米深]]这条没说为什么。
            - 乙说[[x/2|Water it every day]]（意思是天天浇；下雨也浇。）别的没说。
            - 浇水三天一回[[x/1|浇水三天一回]]，[[x/1|侧芽长到五厘米就掰掉]]，看天。
            """))
        guard case .list(let items, _) = checked.blocks[1] else { return #expect(Bool(false), "\(checked.blocks)") }
        #expect(items.map(\.text) == [
            "甲说「浇水三天一回」[[x/1|浇水三天一回]]。", "掰侧芽：「侧芽长到五厘米就掰掉」[[x/1|侧芽长到五厘米就掰掉]]",
            "「土要十五厘米深」[[x/1|土要十五厘米深]]这条没说为什么。", "乙说[[x/2|Water it every day]]（意思是天天浇；下雨也浇。）别的没说。",
            "浇水三天一回[[x/1|浇水三天一回]][[x/1|侧芽长到五厘米就掰掉]]，看天。",
        ])
        #expect(faults.map(\.sentence) == ["乙说[[x/2|Water it every day]]（意思是天天浇；下雨也浇。）"], "\(faults)")
        let settled = Check.settled(checked, without: faults).markdown
        #expect(settled.contains("乙说「Water it every day」[[x/2|Water it every day]]（意思是天天浇；下雨也浇。）别的没说。"), "\(settled)")
    }

    @Test("话说到一半就写记号的：先让它说全，说不全再照抄原话，重了的几个字换掉；说全了的、格子里的不动") func halves() {
        let text = "土要十五厘米深，浇水三天一回。矮生番茄占阳台种植的六成，1990年，南山镇首先在露台上试种。"
        let check = Check(sources: ["x/1": .init(full: text, given: text, asked: "")])
        let (checked, faults) = check.run(ReportText("""
            先说答案。
            - 半高的架子[[x/1|浇水三天一回]]。
            - 番茄里，矮生番茄[[x/1|矮生番茄占阳台种植的六成]]。
            - 南山镇[[x/1|1990年，南山镇首先在露台上试种]]和别处都种。
            - 浇水有讲究。[[x/1|土要十五厘米深]]，别的不管。
            - 浇水三天一回。[[x/1|浇水三天一回]]。
            - 土要十五厘米深[[x/1|土要十五厘米深，浇水三天一回]]。
            - 天天浇会烂根[[x/1|浇水三天一回]]。
            - 土深点[[x/1|浇水三天一回]][[x/1|土要十五厘米深]]。
            | 比什么 | 甲 |
            | 架子 | 半高[[x/1|浇水三天一回]] |
            """))
        #expect(faults.map(\.at) == [1, 2, 3] && faults.allSatisfy(\.isRough), "\(faults)")
        #expect(faults.first?.why.first?.contains("「半高的架子。」") == true, "说清他看到的是什么")
        guard case .list(let items, _) = Check.settled(checked, without: faults).blocks[1] else { return #expect(Bool(false), "\(checked.blocks)") }
        #expect(items.map { AssistantCites.bare($0.text) } == [
            "半高的架子「浇水三天一回」。", "番茄里，「矮生番茄占阳台种植的六成」。", "「1990年，南山镇首先在露台上试种」和别处都种。",
            "浇水有讲究。「土要十五厘米深」，别的不管。", "浇水三天一回。", "土要十五厘米深。", "天天浇会烂根。", "土深点。",
        ])
    }

    @Test("原文页眉上的日子不当成别的数的来处：10 月不是 10 周；说日子的照旧认") func days() {
        let check = Check(sources: ["x/1": .init(full: Self.deep, given: "发布 2026-10-22 08:00\n" + Self.deep, asked: "")])
        let faults = check.run(ReportText(["种下去 70 天能收", "这是 2026 年 10 月 22 日写的", "是 10 月写的", "是 9 月写的"]
            .map { $0 + "[[x/1|浇水三天一回]]。" }.joined(separator: "\n"))).faults
        #expect(faults.map(\.at) == [0, 3], "\(faults)")
    }

    @Test("小标题里编的数也不留；摆得了的图才留") func headings() {
        let check = check(), report = ReportText("三天浇一回[[x/1|浇水三天一回]]。\n## 一共 75 元\n每天浇[[x/2|Water it every day]]。\n[图 x/1 图9] 没有这张")
        let (first, faults) = check.run(report)
        #expect(faults.map(\.sentence) == ["一共 75 元"], "\(faults)")
        let settled = Check.settled(first, without: faults).keeping { $0.n < 9 }
        #expect(settled.blocks == [.text("三天浇一回[[x/1|浇水三天一回]]。"), .text("每天浇[[x/2|Water it every day]]。")], "\(settled.blocks)")
    }

    @Test("材料带不下：短的整条带，长的留开头和最像的几段，写明省略了多少字") func fits() {
        #expect(ReportReading.shares([100, 5000, 3000], room: 4100) == [100, 2000, 2000])
        #expect(ReportReading.shares([100, 200], room: 4000) == [100, 200])
        let filler = (1...12).map { "第\($0)段说的是别的事。" + String(repeating: "闲", count: 590) }
        let text = (["编的一篇，作者某某。"] + filler[..<6] + ["侧芽长到五厘米就掰掉，用手一掐就断。" + String(repeating: "啊", count: 580)] + filler[6...]).joined(separator: "\n")
        let byWords = ReportReading.trimmed(text, to: 1400, topic: "番茄侧芽", close: [])
        #expect(byWords.hasPrefix("编的一篇，作者某某。") && byWords.contains("用手一掐就断") && byWords.count < 1500, "\(byWords.count)")
        #expect(byWords.contains(/（中间省略 [0-9]+ 字）/) && byWords.contains(/（后面省略 [0-9]+ 字）$/))
        let byMeaning = ReportReading.trimmed(text, to: 1400, topic: "没有一个字对得上 zq", close: ["第9段说的是别的事。" + String(repeating: "闲", count: 40)])
        #expect(byMeaning.contains("第9段说的是") && !byMeaning.contains("用手一掐"), "\(byMeaning.prefix(40))")
        #expect(ReportReading.trimmed(text, to: 9000, topic: "", close: []) == text)
    }

    @Test("写报告的单子：题目和编号，重复的只算一回；和别的一起写的只看它；缺了题目、编号的说写坏了") func orders() {
        typealias Order = AssistantOrder
        #expect(Order(#"{"do":[{"search":"番茄"},{"report":"番茄\n怎么种 ","use":["x/1"," x/1","n2"]}]}"#) == .report("番茄 怎么种", use: ["x/1", "n2"]))
        #expect(Order(#"{"report":"番茄怎么种","use":["x/1"]}"#) == .report("番茄怎么种", use: ["x/1"]))
        for text in [#"{"do":[{"report":"番茄"}]}"#, #"{"do":[{"report":" ","use":["x/1"]}]}"#, #"{"do":[{"report":"番茄","use":[]}]}"#] {
            guard case .broken = Order(text) else { Issue.record("该说写坏了：\(text)"); continue }
        }
        #expect(Order.shown("我来写。{\"report\"") == "我来写。")
    }
}
