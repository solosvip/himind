import Foundation
import Testing
@testable import Agent

// 主题页上有自己排法的几样字（知识库第 12、32 张）：结论、误解、几格、两栏、表、有争议的一件，和正文的一行一件事。后台认的和页上认的是同一套；写坏了的说得清差在哪；
// 少了空行、页上会并成一块的，存之前补上。内容全是编的。
@Suite struct PageFormTests {
    private struct Sample: Decodable {
        struct Cell: Decodable, Equatable {
            var big: String
            var says: Int
            var cited: [String]
        }

        struct Table: Decodable, Equatable {
            var columns: [String]
            var bar: Int?
            var rows: Int
            var cited: [String]
        }

        struct Clash: Decodable, Equatable {
            var title: String
            var tag: String
            var cited: [String]
            var sides: Int
            var reads: Int
        }

        struct Case: Decodable {
            var name: String
            var text: [String]
            var cells: [Cell]
            var pairs: [String]
            var tables: [Table]
            var clashes: [Clash]
        }

        /// 「结论」「常见误解」两节；rows 是 null 的认不出来
        struct Section<Row: Decodable>: Decodable {
            var name: String
            var text: [String]
            var rows: [Row]?
        }

        struct Choice: Decodable, Equatable {
            var when: [String]
            var pick: String
            var cost: String
            var cited: [String]
        }

        struct Myth: Decodable, Equatable {
            var said: String
            var cited: [String]
        }

        var cases: [Case]
        var verdicts: [Section<Choice>]
        var myths: [Section<Myth>]
    }

    @Test("后台认出来的结论、误解、几格、两栏、表、争议，和两边对着的样例一样（防：后台说写对了，页上散成一堆字）") func sample() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/knowledge/page-forms.json")
        let sample = try JSONDecoder().decode(Sample.self, from: Data(contentsOf: file)), cases = sample.cases
        #expect(cases.count > 6 && sample.verdicts.count > 2 && sample.myths.count > 3)
        for one in sample.verdicts {
            let found = PageForm.choices(in: one.text.joined(separator: "\n"))
            #expect(found?.map { Sample.Choice(when: $0.when, pick: $0.pick, cost: $0.cost, cited: $0.cited) } == one.rows, "\(one.name)")
        }
        for one in sample.myths {
            let found = one.text.map { PageForm.myth($0) }
            #expect(found.contains { $0 == nil } == (one.rows == nil), "\(one.name)")
            if let rows = one.rows { #expect(found.compactMap { $0.map { Sample.Myth(said: $0.said, cited: $0.cited) } } == rows, "\(one.name)") }
        }
        for one in cases {
            let text = one.text.joined(separator: "\n"), lines = PageForm.lines(text).filter { $0.kind == .item }.map(\.line)
            #expect(lines.compactMap { PageForm.cell($0) }.map { Sample.Cell(big: $0.big, says: $0.says.count, cited: $0.cited) } == one.cells, "\(one.name)")
            #expect(lines.compactMap { PageForm.pair($0)?.name } == one.pairs, "\(one.name)")
            #expect(PageForm.tables(in: text).map { table in
                Sample.Table(columns: table.head.map { head in
                    let bare = head.replacing(/\[\^[^\]]+\]/, with: "")
                    return PageForm.bar(bare)?.name ?? bare
                }, bar: table.head.firstIndex { PageForm.bar($0) != nil }, rows: table.rows.count, cited: table.cited.sorted())
            } == one.tables, "\(one.name)")
            #expect(PageForm.clashes(in: text).found.map {
                Sample.Clash(title: $0.title, tag: $0.tag, cited: $0.cited, sides: $0.sides.count, reads: $0.reads.count)
            } == one.clashes, "\(one.name)")
        }
    }

    private static let verdict = "| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 一个人喝，桌子小 | 小号滤杯[^S1] | 来了客人要冲两回 |\n| 三个人喝 | 大号滤杯[^S2] | 只有一个人量过 |"
    private static let myths = "- **滤纸不用先冲水**[^S3]：不冲喝得出纸味[^S4]\n- **水越烫越香**：92 度就够[^S5]"
    private static let rows = "**一个人喝，买小号**\n\n- **杯底**：平底的更匀，要多等半分钟[^S1]\n- **滤纸**：小号配 01 号[^S2]"
    private static let clash = "**最少要多大内存**（算的不是同一样）[^S3]\n- **3.5 GB**｜小林｜2026-12-11\n- **8 GB**｜阿木｜2026-12-27\n\n三个数都对。"

    /// 哪一档里写着差什么；said 是 nil 的，两档都该是空的
    private static func says(_ wrong: (must: [String], better: [String]), _ said: String?, must: Bool) -> Bool {
        guard let said else { return wrong.must.isEmpty && wrong.better.isEmpty }
        return (must ? wrong.must : wrong.better).contains { $0.contains(said) } && (must || wrong.must.isEmpty)
    }

    @Test("结论写坏了的说清差在哪：页上排不出来的不收（不是那张表、空着一格、没标出处），太多、太长的只提一句", arguments: [
        (verdict, nil, true), ("**一个人喝，买小号。**[^S1]", "只有一张三栏的表", true), (verdict + "\n\n先看几个人喝。", "只有一张三栏的表", true),
        (verdict.swapping("来了客人要冲两回", ""), "1 行有空着的格", true), (verdict.swapping("[^S2]", ""), "「大号滤杯」没标出处", true),
        (verdict + String(repeating: "\n| 五个人喝 | 两个大号[^S2] | 要花两份钱 |", count: 5), "写了 7 行，最多 6 行", false),
        (verdict.swapping("一个人喝，桌子小", "一个人喝，桌子小，赶时间，不想洗"), "这几格情况太长", false),
        (verdict.swapping("三个人喝", "家里常来客人每次都有三四个人一起喝"), "「家里常来客人每次都有三四个人一起喝」这几格情况太长", false),
        (verdict.swapping("大号滤杯", "说明书上写着能出七百二十毫升的那个大号滤杯"), "太长：选什么，十六个字以内", false),
        (verdict.swapping("只有一个人量过", String(repeating: "只有一个人量过，", count: 6)), "「大号滤杯」后面的代价太长", false),
    ] as [(String, String?, Bool)]) func badVerdict(text: String, said: String?, must: Bool) {
        let wrong = WriteForms.verdict(text)
        #expect(Self.says(wrong, said, must: must), "\(wrong)")
    }

    @Test("常见误解写坏了的说清差在哪", arguments: [
        (myths, nil, true), (myths + "\n还有别的。", "「还有别的。」没照样子写", true), (myths.swapping("[^S5]", ""), "「水越烫越香」没标出处", true),
        (myths.swapping("水越烫越香", "只要买最贵的那一种滤杯冲出来的咖啡就一定比便宜的好喝得多"), "没照样子写", true),
        (myths + "\n" + myths + "\n- **越细越好**：太细会苦[^S6]", "写了 5 行，最多 4 行", false),
        (myths.swapping("92 度就够", String(repeating: "九十二度就够了，", count: 9)), "「水越烫越香」后面那句太长", false),
    ] as [(String, String?, Bool)]) func badMyths(text: String, said: String?, must: Bool) {
        let wrong = WriteForms.myths(text)
        #expect(Self.says(wrong, said, must: must), "\(wrong)")
    }

    @Test("正文一行一件事：写成一段话的、没标出处的、太长的退回去；表和它的说明、步骤、照抄的命令和提示词整份放着", arguments: [
        (rows, nil), (rows + "\n\n" + table + "\n\n数是官网标的，别的没写。\n\n- **杯壁**：越深水走得越快[^S3]", nil),
        (rows + "\n\n1. 先冲湿滤纸\n2. 再放粉[^S3]\n\n照着敲：\n```\nbrew install kettle\n```\n[^S4]\n\n> 你是一个咖啡师[^S5]", nil),
        (rows + "\n- **省纸**：冲之前先敲：\n```\nkettle --rinse\n```\n[^S4]", nil),
        (rows + "\n- **省纸**：冲之前先敲：\n```\nkettle --rinse\n```", "「省纸」这几行没标出处"),
        (rows.swapping("**一个人喝，买小号**", "**一个人喝，买小号。** 三个尺寸只差一次能出多少[^S1]。"), "头一行只写一句加粗的结论"),
        (rows.swapping("一个人喝，买小号", String(repeating: "一个人喝就买小号，", count: 4)), "头一句太长"),
        (rows + "\n\n三个尺寸只差一次能出多少[^S1]。", "「三个尺寸只差一次能出多少[^S1]。」没照样子写"), (rows + "\n- 杯壁越深越快[^S3]", "「- 杯壁越深越快[^S3]」没照样子写"),
        (rows.swapping("- **滤纸**", "- **小号和中号各自配的滤纸**"), "没照样子写"), (rows.swapping("[^S2]", ""), "「滤纸」这几行没标出处"),
        (rows.swapping("小号配 01 号", String(repeating: "小号配零一号的，", count: 8)), "「滤纸」这几行太长"),
        (rows.swapping("小号配 01 号", "[官网的说明](https://example.org/" + String(repeating: "a", count: 200) + ")"), nil),
    ] as [(String, String?)]) func badRows(text: String, said: String?) {
        let wrong = WriteForms.rows(text)
        #expect(said.map { said in wrong.contains { $0.contains(said) } } ?? wrong.isEmpty, "\(wrong)")
    }

    @Test("有争议写坏了的说清差在哪：没有题目、只有一方、没写怎么看、没标出处、夹着别的样子", arguments: [
        (clash, nil), (clash + "\n\n" + clash, nil), ("两边说法不同[^S3]。", "每件事开头一行"), (clash.swapping("- **8 GB**｜阿木｜2026-12-27\n", ""), "只写了 1 方"),
        (clash.swapping("\n\n三个数都对。", ""), "没写怎么看"), (clash.swapping("[^S3]", ""), "没标出处"),
        (clash.swapping("- **8 GB**｜阿木｜2026-12-27", "- 阿木说 8 GB\n- **8 GB**｜阿木"), "「- 阿木说 8 GB」没照样子写"),
        (clash.swapping("- **8 GB**｜阿木｜2026-12-27", "- **甲**｜甲\n- **乙**｜乙\n- **丙**｜丙\n- **丁**｜丁"), "写了 5 方"),
    ] as [(String, String?)]) func badClashes(text: String, said: String?) {
        let wrong = WriteForms.clashes(text)
        #expect(said.map { said in wrong.contains { $0.contains(said) } } ?? wrong.isEmpty, "\(wrong)")
    }

    private static let table = "| 名字 | 内存（横条，满 64 GB） |\n| --- | --- |\n| **甲**[^S1] | 3.5 GB |\n| 乙[^S2] | 8 GB |"

    @Test("表写坏了的说清差在哪：没标出处、横条写在名字那一栏、画了两栏、太大", arguments: [
        (table, nil), (table.swapping("[^S1]", "").swapping("[^S2]", ""), "表里没标出处"), (table.swapping("[^S1]", "").swapping("[^S2]", "") + "\n\n[^S1]", nil),
        (table.swapping("| 名字 |", "| 名字（横条） |").swapping("（横条，满 64 GB）", ""), "横条写在比大小的那一栏"),
        (table.swapping("横条，满 64 GB", "满 64 GB，横条"), "写成「内存（横条，满 64 GB）」"),
        (table.swapping("名字 |", "名字 | 硬盘（横条） |").swapping("| --- |", "| --- | --- |").swapping("| 3.5", "| 2 GB | 3.5")
            .swapping("| 8 GB", "| 2 GB | 8 GB"), "只画一栏"),
        (table + String(repeating: "\n| 丙[^S2] | 8 GB |", count: 11), "太大"),
    ] as [(String, String?)]) func badTables(text: String, said: String?) {
        let wrong = WriteForms.tables(text)
        #expect(said.map { said in wrong.contains { $0.contains(said) } } ?? wrong.isEmpty, "\(wrong)")
    }

    @Test("数字数：只数一段段的话时，表、两栏、几格、代码块不算；整页数的时候算上，排版用的符号不算") func sizes() {
        let text = "**先看多大。** 三个尺寸。\n\n" + Self.table + "\n\n- **专家**：放硬盘[^S1]\n- **两样**：都行\n\n```\nbrew install x\n```"
        #expect(PageForm.size(text, prose: true) == 10)
        // 表头 14、两行各 5；两栏「专家：放硬盘」6、「两样：都行」5
        #expect(PageForm.size(text) == 10 + 14 + 5 + 5 + 6 + 5, "\(PageForm.size(text))")
        #expect(PageForm.talk(text).contains("专家") && !PageForm.talk(text).contains("内存") && !PageForm.talk(text).contains("brew"))
    }

    @Test("存之前补上空行：清单后面顶格的一段、表的前后、单独一行记号后面的一段、第二件争议的题目；本来就连着的不拆", arguments: [
        ("- **3.5 GB**｜小林\n- **8 GB**｜阿木\n三个数都对。", "- **3.5 GB**｜小林\n- **8 GB**｜阿木\n\n三个数都对。"),
        ("先看表。\n| 甲 | 乙 |\n| --- | --- |\n| 一 | 二 |\n数是官网的。", "先看表。\n\n| 甲 | 乙 |\n| --- | --- |\n| 一 | 二 |\n\n数是官网的。"),
        ("```\nls\n```\n[^S1]\n再等一会儿。", "```\nls\n```\n[^S1]\n\n再等一会儿。"), ("先这样。\n**要闷多久**（没有定论）\n- **一**｜甲", "先这样。\n\n**要闷多久**（没有定论）\n- **一**｜甲"),
        ("- 先磨细\n  再提水温\n- 尝一口\n[^S1]", "- 先磨细\n  再提水温\n- 尝一口\n[^S1]"), ("照着敲：\n- 甲\n\n下一段\n接着说", "照着敲：\n- 甲\n\n下一段\n接着说"),
    ]) func spaced(text: String, tidied: String) {
        #expect(WriteTidy.tidy(text) == tidied)
        #expect(WriteTidy.tidy(tidied) == tidied, "理过一遍的再理还是它")
    }

    @Test("说明书里给的几份样子，自己过得了自己的查（防：照着例子写也被退回来）", arguments: [true, false]) func guide(online: Bool) throws {
        let names = ["F1": "怎么选", "F2": "怎么用", "F0": "从哪开始", "J0": "结论", "M0": "常见误解", "V0": "有争议"], guide = SettleGuides.write(online: online)
        #expect(guide.contains("添 N1") == online && guide.contains("## 从哪开始") == online && !guide.contains("\n\n\n\n"))
        let good = guide.components(separatedBy: "## 好的一份：").dropFirst().compactMap { $0.components(separatedBy: "交回：").last }
            .map { WriteAnswer.read($0.components(separatedBy: "\n## ")[0], names: names) }
        #expect(good.map { $0.bodies.keys.sorted() } == [["F1", "F2", "J0"], ["F1", "F2", "J0", "M0", "V0"]])
        #expect(good.map { $0.unused.keys.sorted() } == [["S4"], ["S10", "S11"]] && good.allSatisfy { $0.gaps.count == 1 && $0.gaps[0].why.isEmpty == false })
        for one in good {
            let verdict = WriteForms.verdict(one.bodies["J0"] ?? ""), myths = one.bodies["M0"].map(WriteForms.myths)
            #expect(verdict.must + verdict.better + (myths.map { $0.must + $0.better } ?? []) == [])
            #expect(one.bodies["V0"].map(WriteForms.clashes) ?? [] == [])
            for body in [one.bodies["F1"], one.bodies["F2"]].compactMap({ $0 }) { #expect(WriteForms.rows(body) + WriteForms.tables(body) == [], "\(body)") }
            #expect(PageForm.size(one.line ?? "") <= 50, "\(PageForm.size(one.line ?? ""))")
        }
        #expect(PageForm.tables(in: good[1].bodies["F1"] ?? "").count == 1)
        // 讲这几节怎么写的那几段里也各有一份
        func part(_ title: String) throws -> String {
            try #require(guide.components(separatedBy: "\n## \(title)\n").last?.components(separatedBy: "\n## ").first)
        }
        let table = try part("J0 结论").split(separator: "\n").filter { $0.hasPrefix("|") }.joined(separator: "\n")
        #expect(WriteForms.verdict(table).must.isEmpty && WriteForms.verdict(table).better.isEmpty)
        #expect(try part("M0 常见误解").split(separator: "\n").compactMap { PageForm.myth($0)?.said } == ["滤纸不用先冲水"])
        let clash = try part("V0 有争议").split(separator: "\n")
        #expect(clash.compactMap { PageForm.cell($0)?.big } == ["3.5 GB", "8 GB"] && clash.contains { PageForm.isTitle($0) })
    }
}
