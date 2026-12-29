import Foundation
import Testing
@testable import Agent

// 主题页上有自己排法的几样字（知识库第 12 张）：几格、两栏、表、有争议的一件。后台认的和页上认的是同一套；写坏了的说得清差在哪；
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

        var cases: [Case]
    }

    @Test("后台认出来的几格、两栏、表、争议，和两边对着的样例一样（防：后台说写对了，页上散成一堆字）") func sample() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/knowledge/page-forms.json")
        let cases = try JSONDecoder().decode(Sample.self, from: Data(contentsOf: file)).cases
        #expect(cases.count > 6)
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

    private static let points = "- **350 亿**｜参数，每次用 30 亿[^S1]\n- **64 GB**｜内存至少这么多[^S2]"
    private static let clash = "**最少要多大内存**（算的不是同一样）[^S3]\n- **3.5 GB**｜小林｜2026-12-11\n- **8 GB**｜阿木｜2026-12-27\n\n三个数都对。"

    @Test("要点写坏了的说清差在哪：夹着别的话、太多、只有一条、没标出处、说明太长", arguments: [
        (points, nil), (points + "\n还有别的。", "「还有别的。」没照样子写"), (points + "\n" + points + "\n- **五**｜条[^S1]", "写了 5 条，最多 4 条"),
        ("- **350 亿**｜参数[^S1]", "只有一条"), (points.swapping("[^S2]", ""), "「64 GB」没标出处"),
        (points.swapping("内存至少这么多", "内存至少要有这么多才跑得起来，再小就得挪到硬盘上"), "「64 GB」后面那句太长"),
        (points.swapping("**350 亿**｜参数", "**一共有三百五十亿个参数**｜参数"), "没照样子写"),
    ] as [(String, String?)]) func badPoints(text: String, said: String?) {
        let wrong = WriteForms.points(text)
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

    @Test("说明书里给的几份样子，自己过得了自己的查（防：照着例子写也被退回来）") func guide() throws {
        let names = ["F1": "怎么选", "F2": "怎么用", "F0": "从哪开始", "K0": "要点", "V0": "有争议"], guide = SettleGuides.write
        let last = try #require(guide.components(separatedBy: "## 好的一份：讲一样东西").last?.components(separatedBy: "交回：").last)
        let answer = WriteAnswer.read(last, names: names)
        #expect(answer.bodies.keys.sorted() == ["F1", "F2", "K0", "V0"] && answer.unused == ["S9": "和水温没关系，说的是杯子颜色"])
        #expect(WriteForms.points(answer.bodies["K0"] ?? "") == [] && WriteForms.clashes(answer.bodies["V0"] ?? "") == [])
        #expect(PageForm.tables(in: answer.bodies["F1"] ?? "").count == 1 && WriteForms.tables(answer.bodies["F1"] ?? "") == [])
        #expect((answer.bodies["F2"] ?? "").split(separator: "\n").compactMap { PageForm.pair($0)?.name } == ["浅烘", "深烘"])
        #expect(PageForm.size(answer.line ?? "") <= 80)
        // 讲这两节怎么写的那一段里也各有一份
        let part = guide.components(separatedBy: "## 要点、有争议").last?.components(separatedBy: "\n## ").first
        let rules = try #require(part).split(separator: "\n").map(String.init)
        #expect(rules.compactMap { PageForm.cell($0)?.big } == ["350 亿", "3.5 GB", "8 GB"] && rules.contains { PageForm.isTitle($0) })
    }
}
