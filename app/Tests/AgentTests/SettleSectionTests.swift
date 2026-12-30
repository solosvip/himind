import Foundation
import Testing
@testable import Agent

// 一页上不归哪个方面的两节（知识库第 12 张）：开头的「要点」K0、末尾的「有争议」V0。材料里怎么交代、写成什么样才收、变成哪几步、
// 用不上了怎么收掉，没写好的不耽误别的。内容全是编的。
@Suite struct SettleSectionTests {
    typealias Step = Knowledge.Settle.Step
    typealias Write = SettleWriteTests

    static let steep = WriteQuestion.Claim(id: "sE", text: "闷蒸要闷多久，写法不同", kind: .data, mark: .disputed, why: "从哪算起不一样",
                                           sources: [Write.source("小林", "闷一分钟"), Write.source("阿木", "闷半分钟", relation: .against, text: "半分钟就够")])
    /// 「水温」要写，「粗细」不动、里头有一句有争议的；两节都还没有
    static var page: WriteQuestion.Page {
        var page = Write.page
        page.facets[1].claims.append(steep)
        (page.points, page.clashes) = (.init(), .init())
        return page
    }

    static let points = "\n\nK0 要点\n- **92 度**｜浅烘的水温[^S1]\n- **磨细一格**｜两分钟就滴完的[^S3]"
    static let clashes = "\n\nV0\n**闷蒸要闷多久**（从哪算起不一样）[^S4]\n- **一分钟**｜小林｜2026-11-02\n- **半分钟**｜阿木｜2026-11-02\n两边差的是从哪算起，先照半分钟试。"
    static let both = Write.answer + points + clashes

    static func writes(_ steps: [Step]) -> [String?] { steps.filter { $0.op == .write || $0.op == .clear }.map { $0.text ?? "收掉 \($0.facet ?? "")" } }

    // MARK: - 材料

    @Test("材料：两节排在各方面后面，写着要写、可以改还是可以写；有争议的列出是哪几句，别处没写全的在这儿写全") func material() {
        let material = WriteQuestion(Self.page, online: true, today: Write.today).material
        #expect(material.hasSuffix("""
            水走得太快，酸先出来[^S3]。

            # K0 要点［可以写］

            # V0 有争议［可以写］
            标着有争议的：S4
            上面提到的、别的方面的：
            S4 闷蒸要闷多久，写法不同［数据，有争议］从哪算起不一样
            　小林，2026-11-02，亲历：「闷一分钟」
            　阿木，2026-11-02，亲历（相反：半分钟就够）：「闷半分钟」
            """), "\(material)")

        var page = Self.page
        page.points = .init(id: "fK", state: .must, text: "- **磨细**｜两分钟就滴完的[^sC]\n- **温度计**｜先买一支[^sGone]")
        page.clashes = .init(id: "fV", state: .may, text: "**要闷多久**（没有定论）[^sE]")
        let again = WriteQuestion(page, online: true, today: Write.today)
        #expect(again.material.contains("""
            # K0 要点［要写］
            现在写的：
            - **磨细**｜两分钟就滴完的[^S3]
            - **温度计**｜先买一支[^删]
            上面提到的、别的方面的：
            S3 两分钟就滴完的，磨细一格［做法，单一来源］仅小林一处来源
            　小林，2026-11-02，亲历：「两分钟滴完，磨细一格就好了」

            # V0 有争议［可以改］
            现在写的：
            **要闷多久**（没有定论）[^S4]
            """), "\(again.material)")
        #expect(again.wanted == ["F1"] && !WriteQuestion(Write.page, online: true, today: Write.today).material.contains("K0"), "用户改过、删过的不列")
        page.facets[0].claims[1] = .init(id: "sB", text: "阿木觉得别超过 96 度", kind: .opinion, mark: .opinion, why: "阿木的个人观点")
        #expect(WriteQuestion(page, online: true, today: Write.today).material.contains("别超过 96 度［观点］阿木的个人观点"), "种类和记号一样的只写一遍")
    }

    @Test("讲到跑不跑得动的页，才告诉它用户的电脑什么样；上头的数算有来处") func machine() {
        var page = Self.page
        #expect(!WriteQuestion(page, online: true, today: Write.today, machine: "Apple M9，128 GB 内存").material.contains("M9"))
        page.facets[0].claims[1].text = "最小的一版要 16 GB 内存"
        let question = WriteQuestion(page, online: true, today: Write.today, machine: "Apple M9，128 GB 内存")
        #expect(question.material.hasPrefix("今天是 2026-12-23。\n用户的电脑：Apple M9，128 GB 内存。\n") && question.evidence.contains("128 GB"))
    }

    // MARK: - 收不收

    @Test("写得好的：两节各开一面，要点排在「从哪开始」上面；出处换回真的号") func good() {
        let read = Write.read(Self.both, Self.page)
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        let steps = Write.steps(Self.both + "\n\nF0 从哪开始\n**先备一支温度计。** 小林和阿木都是量着冲的[^S1]。", Self.page)
        #expect(steps.prefix(3) == [
            Step(op: .facet, topic: "nT", name: "从哪开始", ref: "$1", first: true), Step(op: .facet, topic: "nT", name: "要点", ref: "$2", first: true),
            Step(op: .facet, topic: "nT", name: "有争议", ref: "$3"),
        ])
        #expect(steps.contains(Step(op: .write, facet: "$2", text: "- **92 度**｜浅烘的水温[^sA]\n- **磨细一格**｜两分钟就滴完的[^sC]")))
        #expect(steps.contains(Step(op: .write, facet: "$3", text: "**闷蒸要闷多久**（从哪算起不一样）[^sE]\n- **一分钟**｜小林｜2026-11-02\n- **半分钟**｜阿木｜2026-11-02"
            + "\n\n两边差的是从哪算起，先照半分钟试。")), "\(steps)")
        #expect(!steps.contains { $0.op == .unused })
        let undated = Write.steps(Self.both.swapping("｜阿木｜2026-11-02", "｜阿木｜"), Self.page)
        #expect(undated.contains { $0.text?.contains("\n- **半分钟**｜阿木\n") == true }, "不知道哪天说的，后面不留一根空竖线：\(undated)")
    }

    @Test("页上已经有的换进原来那一面；没交的照旧；写了「没有」的收掉，说了为什么不写的那句也记上") func existing() {
        var page = Self.page
        page.points = .init(id: "fK", state: .may, text: "- **旧的**｜一条[^sA]\n- **旧的二**｜一条[^sB]")
        page.clashes = .init(id: "fV", state: .must, text: "**要闷多久**（没有定论）[^sE]")
        #expect(Self.writes(Write.steps(Self.both, page)).count == 3 && !Write.steps(Self.both, page).contains { $0.op == .facet })
        let gone = Write.answer + "\n\nV0\n没有。\n\n没写：S4｜说明书已经写清了"
        let read = Write.read(gone, page), steps = Write.steps(gone, page)
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        #expect(steps.contains(Step(op: .clear, facet: "fV")) && steps.contains(Step(op: .unused, claim: "sE", why: "说明书已经写清了")))
        #expect(!steps.contains { $0.facet == "fK" }, "可以改的没交，就照旧")
        #expect(Write.steps(Write.answer + "\n\nK0\n不变", page).allSatisfy { $0.facet != "fK" })
        #expect(!Write.steps(Write.answer + "\n\nK0\n没有", Self.page).contains { $0.op == .clear }, "本来就没有的，没得收")
    }

    @Test("收不了的说清差在哪", arguments: [
        (both.swapping("- **磨细一格**｜两分钟就滴完的[^S3]", ""), "K0", "只有一条"), (both.swapping("｜浅烘的水温[^S1]", "｜浅烘的水温[^S9]"), "K0", "标了 S9，材料里没有这个号"),
        (both.swapping("**92 度**", "**93.5 度**"), "K0", "材料里找不到这几样：93.5 度"), (both.swapping("- **半分钟**｜阿木｜2026-11-02\n", ""), "V0", "只写了 1 方"),
        (both.swapping("先照半分钟试", "先照 47 秒试"), "V0", "材料里找不到这几样：47 秒试"),
    ] as [(String, String, String)]) func refused(answer: String, part: String, said: String) {
        let read = Write.read(answer, Self.page)
        #expect(Array(read.must.keys) == [part] && read.must[part]?.contains { $0.contains(said) } == true, "\(read.must)")
        let steps = Write.steps(answer, Self.page), name = part == "K0" ? "要点" : "有争议"
        #expect(!steps.contains { $0.name == name } && steps.filter { $0.op == .write }.count == 2, "只有这一节不收，别的照收")
    }

    @Test("记着要重写的没交，也没说用不着了：退回去要；标着有争议、这一节又没写的，提一句") func missing() {
        var page = Self.page
        page.points = .init(id: "fK", state: .must, text: "- **旧的**｜一条[^sGone]")
        let read = Write.read(Write.answer, page)
        #expect(read.must == ["K0": ["没写：它讲的那几句变了，照现在的重写；用不着了，底下写「没有」"]], "\(read.must)")
        #expect(read.better == ["V0": ["S4 标着有争议，这一节里没有：写成一件，几方各说什么、怎么看"]], "\(read.better)")
        #expect(Write.read(Write.answer + "\n没写：S4｜说明书已经写清了", Self.page).better.isEmpty)
    }

    @Test("写在「有争议」里的算有着落，只写在「要点」里的不算：正文里没讲，读的人不知道是怎么回事") func placed() {
        let short = Write.answer.swapping("别再往上加太多：阿木有一回冲到 97 度，喝着是苦的[^S2]。", "")
        let point = short + Self.points.swapping("- **92 度**｜浅烘的水温[^S1]", "- **96 度**｜阿木说别超过它[^S2]") + Self.clashes
        #expect(Write.read(point, Self.page).better["F1"]?.contains { $0.contains("S2 没着落") } == true)
        let clash = short + Self.points + Self.clashes.swapping("[^S4]", "[^S4][^S2]").swapping("先照半分钟试", "先照半分钟试；阿木说别超过 96 度")
        #expect(Write.read(clash, Self.page).better.isEmpty, "\(Write.read(clash, Self.page).better)")
        #expect(!Write.steps(clash, Self.page).contains { $0.op == .unused })
    }

    @Test("「添」的一句只在这两节里用到：放进讲同一件的那句在的那一面，看不出的放头一面；一面都没写成的，不收") func added() {
        let plain = Write.answer.swapping("没有温度计，水烧开以后揭开盖子放一分钟，大约就是 92 度[^N1]。", ""), used = plain + Self.points.swapping("[^S1]", "[^N1]") + Self.clashes
        let steps = Write.steps(used, Self.page)
        #expect(steps.first { $0.op == .claim }.map { $0.facet == "fA" && $0.ref == "$3" } == true, "\(steps)")
        #expect(steps.contains { $0.text?.contains("浅烘的水温[^$3]") == true })

        var both = Self.page
        both.facets[1].writes = true
        let finer = "\n\nF2\n**还酸，就磨细一格。** 两分钟就滴完的，水走得太快[^S3]。"
        let clash = plain + finer + Self.points + Self.clashes.swapping("先照半分钟试", "先照半分钟试[^N1]")
        #expect(Write.steps(clash, both).first { $0.op == .claim }.map { $0.facet == "fB" } == true, "闷蒸那句在「粗细」里：\(Write.steps(clash, both))")
        let point = plain + finer + Self.points.swapping("滴完的[^S3]", "滴完的[^S3][^N1]") + Self.clashes
        #expect(Write.steps(point, both).first { $0.op == .claim }.map { $0.facet == "fB" } == true, "\(Write.steps(point, both))")

        var page = Self.page
        page.facets[0].writes = false
        page.facets[0].text = "旧的一段[^sA]。"
        let read = Write.read(used.swapping("F1\n", "F0\n").swapping("提到 92 度，酸味", "提到 93.5 度，酸味"), page)
        #expect(read.must["K0"]?.contains { $0.contains("「添」的一句没处放") } == true, "\(read.must)")
    }

    @Test("页上一段正文都没有：不开这两节，原来有的跟着收") func blank() {
        var page = Self.page
        page.facets.removeLast()
        let none = "一句话：先提水温\n没写：S1、S2｜用不上" + Self.points.swapping("[^S3]", "[^S2]")
        #expect(!Write.steps(none, page).contains { $0.op == .facet || $0.op == .write })
        page.points = .init(id: "fK", state: .must, text: "- **旧的**｜一条[^sA]\n- **旧的二**｜一条[^sB]")
        #expect(Self.writes(Write.steps(none, page)) == ["收掉 fK"])
    }

    @Test("表里的数不逐句问是谁说的；横条画多长算满是它自己定的，不当成编的数；表没标出处的提一句") func tables() {
        let table = "\n\n| 冲法 | 水温（横条，满 777 度） |\n| --- | --- |\n| **小林**[^S1] | 92 度 |\n| 再烫一点[^S2] | 97 度 |\n"
        let answer = Write.answer.swapping("别再往上加太多：阿木有一回冲到 97 度，喝着是苦的[^S2]。", table)
        let read = Write.read(answer, Write.page)
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        let bare = Write.read(answer.swapping("再烫一点[^S2]", "再烫一点").swapping("**小林**[^S1]", "**小林**") + "\n没写：S2｜用不上", Write.page)
        #expect(bare.better["F1"]?.contains { $0.contains("表里没标出处") } == true, "\(bare.better)")
    }

    @Test("整页的字连两节一起数，超出不到一成的不退，说法多的页放宽；一段的字不数表") func sizes() {
        var page = Self.page
        let clash = { (times: Int) in WriteQuestion.Section(id: "fV", state: .may, text: String(repeating: "两边都有道理。", count: times) + "[^sE]") }
        page.clashes = clash(150)
        #expect(Write.read(Write.answer, page).better["F1"] == nil, "多出几十个字，不值得再问一回")
        page.clashes = clash(200)
        let read = Write.read(Write.answer, page)
        #expect(read.better["F1"]?.contains { $0.contains("整页 1") && $0.contains("1100 个字以内") } == true, "\(read.better)")
        page.facets[1].claims += (0..<20).map { .init(id: "more\($0)", text: "编的第 \($0) 句", kind: .fact, mark: .confirmed) }
        #expect(page.longest == 1580 && Write.read(Write.answer, page).better["F1"] == nil, "二十来句的页放得下两张表")
    }

    // MARK: - 一问走完

    @Test("只退写坏了的那一节；退了两回还不行，可以写的就算了，记着要写的说得出没写成") func rounds() async throws {
        let bad = Self.both.swapping("- **半分钟**｜阿木｜2026-11-02\n", ""), again = "V0\n**闷蒸要闷多久**（没有定论）[^S4]\n- **一分钟**｜小林"
        let fixed = try await Write.write([bad, "V0" + Self.clashes.dropFirst(4)], Self.page)
        #expect(fixed.asked.count == 2 && fixed.asked[1].question.contains("只交这几段：V0") && fixed.asked[1].question.contains("- V0：「闷蒸要闷多久」只写了 1 方"))
        #expect(fixed.result.failed.isEmpty && Self.writes(fixed.result.steps).count == 3)

        let gaveUp = try await Write.write([bad, again, again], Self.page)
        #expect(gaveUp.asked.count == 3 && gaveUp.result.failed.isEmpty && !gaveUp.result.isBlank && gaveUp.result.troubles.first?.hasPrefix("V0：") == true)
        #expect(Self.writes(gaveUp.result.steps).count == 2)

        var page = Self.page
        page.facets[0].writes = false
        page.facets[0].text = "**先把水温提到 92 度。** 就这样[^sA]，再高就苦，阿木说的[^sB]。"
        page.clashes = .init(id: "fV", state: .must, text: "**要闷多久**（没有定论）[^sE]")
        let only = try await Write.write([again, again, again], page)
        #expect(only.result.failed == ["有争议"] && only.result.isBlank && Self.writes(only.result.steps).isEmpty)
        let done = try await Write.write(["一句话：先提水温\n\nV0\n没有\n没写：S4｜写清了"], page)
        #expect(done.asked.count == 1 && done.result.failed.isEmpty && !done.result.isBlank && Self.writes(done.result.steps) == ["收掉 fV"])
    }
}
