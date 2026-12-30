import Foundation
import Testing
@testable import Agent

// 一页上不归哪个方面的三节（知识库第 12、32 张）：开头的「结论」J0、「常见误解」M0，末尾的「有争议」V0。材料里怎么交代、写成什么样才收、变成哪几步、
// 用不上了怎么收掉，没写好的不耽误别的。内容全是编的。
@Suite struct SettleSectionTests {
    typealias Step = Knowledge.Settle.Step
    typealias Write = SettleWriteTests

    static let steep = WriteQuestion.Claim(id: "sE", text: "闷蒸要闷多久，写法不同", kind: .data, mark: .disputed, why: "从哪算起不一样",
                                           sources: [Write.source("小林", "闷一分钟"), Write.source("阿木", "闷半分钟", relation: .against, text: "半分钟就够")])
    static let hotter = WriteQuestion.Claim(id: "sW", text: "水越烫越香", kind: .opinion, mark: .wrong, why: "烫过头只剩苦", sources: [Write.source("阿木", "越烫越香")])
    /// 「水温」要写，「粗细」不动、里头有一句有争议的；三节都还没有，「结论」一定要写
    static var page: WriteQuestion.Page {
        var page = Write.page
        page.facets[1].claims.append(steep)
        (page.verdict, page.myths, page.clashes) = (.init(state: .must), .init(), .init())
        return page
    }

    static let verdict = "\n\nJ0 结论\n| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 冲出来是酸的 | 水温提到 92 度[^S1] | 别过 96 度，会发苦 |\n"
        + "| 两分钟就滴完 | 磨细一格[^S3] | 只有一个人这么试过 |"
    static let myths = "\n\nM0\n- **温度越高越好**：冲到 97 度就是苦的[^S2]"
    static let clashes = "\n\nV0\n**闷蒸要闷多久**（从哪算起不一样）[^S4]\n- **一分钟**｜小林｜2026-11-02\n- **半分钟**｜阿木｜2026-11-02\n两边差的是从哪算起，先照半分钟试。"
    static let whole = Write.answer + verdict + myths + clashes

    static func writes(_ steps: [Step]) -> [String?] { steps.filter { $0.op == .write || $0.op == .clear }.map { $0.text ?? "收掉 \($0.facet ?? "")" } }

    // MARK: - 材料

    @Test("材料：三节排在各方面后面，写着要写、可以改还是可以写；有误的、有争议的列出是哪几句，别处没写全的在这儿写全") func material() {
        let material = WriteQuestion(Self.page, online: true, today: Write.today).material
        #expect(material.hasSuffix("""
            水走得太快，酸先出来[^S3]。

            # J0 结论［要写］

            # M0 常见误解［可以写］

            # V0 有争议［可以写］
            标着有争议的：S4
            上面提到的、别的方面的：
            S4 闷蒸要闷多久，写法不同［数据，有争议］从哪算起不一样
            　小林，2026-11-02，亲历：「闷一分钟」
            　阿木，2026-11-02，亲历（相反：半分钟就够）：「闷半分钟」
            """), "\(material)")

        var page = Self.page
        page.facets[1].claims.append(Self.hotter)
        page.verdict = .init(id: "fJ", state: .must, text: "| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 滴得太快 | 磨细[^sC] | 要试 |\n| 没有温度计 | 买一支[^sGone] | 要花钱 |")
        page.clashes = .init(id: "fV", state: .may, text: "**要闷多久**（没有定论）[^sE]")
        let again = WriteQuestion(page, online: true, today: Write.today)
        #expect(again.material.contains("""
            # J0 结论［要写］
            现在写的：
            | 情况 | 选择 | 代价 |
            | --- | --- | --- |
            | 滴得太快 | 磨细[^S3] | 要试 |
            | 没有温度计 | 买一支[^删] | 要花钱 |
            上面提到的、别的方面的：
            S3 两分钟就滴完的，磨细一格［做法，单一来源］仅小林一处来源
            　小林，2026-11-02，亲历：「两分钟滴完，磨细一格就好了」

            # M0 常见误解［可以写］
            标着有误的：S5
            上面提到的、别的方面的：
            S5 水越烫越香［观点，有误］烫过头只剩苦
            　阿木，2026-11-02，亲历：「越烫越香」

            # V0 有争议［可以改］
            现在写的：
            **要闷多久**（没有定论）[^S4]
            """), "\(again.material)")
        #expect(again.wanted == ["F1"] && !WriteQuestion(Write.page, online: true, today: Write.today).material.contains("J0"), "用户改过、删过的不列")
        page.facets[0].claims[1] = .init(id: "sB", text: "阿木觉得别超过 96 度", kind: .opinion, mark: .opinion, why: "阿木的个人观点")
        #expect(WriteQuestion(page, online: true, today: Write.today).material.contains("别超过 96 度［观点］阿木的个人观点"), "种类和记号一样的只写一遍")
    }

    // MARK: - 收不收

    @Test("写得好的：三节各开一面，结论在最上面，误解在它下面，都在「从哪开始」前头；出处换回真的号") func good() {
        let read = Write.read(Self.whole, Self.page)
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        let steps = Write.steps(Self.whole + "\n\nF0 从哪开始\n**先备一支温度计**\n- **温度计**：小林和阿木都是量着冲的[^S1]", Self.page)
        // 都是放到最前头，后开的在上
        #expect(steps.prefix(4) == [
            Step(op: .facet, topic: "nT", name: "从哪开始", ref: "$1", first: true), Step(op: .facet, topic: "nT", name: "有争议", ref: "$2"),
            Step(op: .facet, topic: "nT", name: "常见误解", ref: "$3", first: true), Step(op: .facet, topic: "nT", name: "结论", ref: "$4", first: true),
        ])
        #expect(steps.contains(Step(op: .write, facet: "$3", text: "- **温度越高越好**：冲到 97 度就是苦的[^sB]")))
        let table = steps.first { $0.op == .write && $0.facet == "$4" }?.text
        #expect(table?.hasPrefix("| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 冲出来是酸的 | 水温提到 92 度[^sA] |") == true)
        #expect(steps.contains(Step(op: .write, facet: "$2", text: "**闷蒸要闷多久**（从哪算起不一样）[^sE]\n- **一分钟**｜小林｜2026-11-02\n- **半分钟**｜阿木｜2026-11-02"
            + "\n\n两边差的是从哪算起，先照半分钟试。")), "\(steps)")
        #expect(!steps.contains { $0.op == .unused })
        let undated = Write.steps(Self.whole.swapping("｜阿木｜2026-11-02", "｜阿木｜"), Self.page)
        #expect(undated.contains { $0.text?.contains("\n- **半分钟**｜阿木\n") == true }, "不知道哪天说的，后面不留一根空竖线：\(undated)")
    }

    /// 「结论」写过一版、这回可以不动的一页
    static var settled: WriteQuestion.Page {
        var page = page
        page.verdict = .init(id: "fJ", state: .may, text: "| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 酸 | 旧的[^sA] | 要试 |")
        return page
    }

    @Test("从没定过结论的一页，没什么可选的：照样开一面空的，下回不再整页重写，页上也照它认出一行一件事；写坏了没收下的也开") func empty() {
        let none = Write.answer + "\n\nJ0\n没有，这一页只讲一个道理。" + Self.clashes, read = Write.read(none, Self.page), steps = Write.steps(none, Self.page)
        #expect(read.must.isEmpty && read.better.isEmpty && read.opensVerdict, "\(read.must) \(read.better)")
        let made = steps.first { $0.name == "结论" }
        #expect(made?.first == true && !steps.contains { $0.op != .facet && $0.facet == made?.ref }, "\(steps)")
        let bad = Write.steps(Self.whole.swapping("| 情况 | 选择 | 代价 |", "| 情况 | 选择 |"), Self.page)
        #expect(bad.contains { $0.name == "结论" } && bad.filter { $0.op == .write }.count == 3)
        #expect(!Write.read(Self.whole, Self.page).opensVerdict && !Write.read(Write.answer).opensVerdict)
        #expect(!Write.read(Write.answer, Self.settled).opensVerdict)
    }

    @Test("早先写的「要点」，这一回收掉") func old() {
        var page = Self.page
        page.old = "fK"
        #expect(Write.steps(Self.whole, page).filter { $0.op == .clear } == [Step(op: .clear, facet: "fK")])
        #expect(!Write.steps(Self.whole, Self.page).contains { $0.op == .clear })
    }

    @Test("页上已经有的换进原来那一面；没交的照旧；写了「没有」的收掉，说了为什么不写的那句也记上") func existing() {
        var page = Self.settled
        page.myths = .init(id: "fM", state: .may, text: "- **旧的**：不是这样[^sB]")
        page.clashes = .init(id: "fV", state: .must, text: "**要闷多久**（没有定论）[^sE]")
        #expect(Self.writes(Write.steps(Self.whole, page)).count == 4 && !Write.steps(Self.whole, page).contains { $0.op == .facet })
        let gone = Write.answer + "\n\nV0\n没有。\n\n没写：S4｜说明书已经写清了"
        let read = Write.read(gone, page), steps = Write.steps(gone, page)
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        #expect(steps.contains(Step(op: .clear, facet: "fV")) && steps.contains(Step(op: .unused, topic: "nT", claim: "sE", why: "说明书已经写清了")))
        #expect(!steps.contains { ["fJ", "fM"].contains($0.facet) }, "可以改的没交，就照旧")
        #expect(Write.steps(Write.answer + "\n\nJ0\n不变", page).allSatisfy { $0.facet != "fJ" })
        #expect(!Write.steps(Write.answer + "\n\nM0\n没有", Self.page).contains { $0.op == .clear }, "本来就没有的，没得收")
    }

    @Test("收不了的说清差在哪", arguments: [
        (whole.swapping("水温提到 92 度[^S1]", "水温提到 92 度"), "J0", "「水温提到 92 度」没标出处"), (whole.swapping("水温提到 92 度[^S1]", "提温[^S9]"), "J0", "标了 S9，材料里没有这个号"),
        (whole.swapping("别过 96 度", "别过 95.5 度"), "J0", "材料里找不到这几样：95.5 度"), (whole.swapping("一个人这么试过 |", "一个人这么试过 |\n\n先调水温。"), "J0", "只有一张三栏的表"),
        (whole.swapping("- **温度越高越好**：", "- 温度越高越好，"), "M0", "没照样子写"), (whole.swapping("就是苦的[^S2]", "就是苦的"), "M0", "「温度越高越好」没标出处"),
        (whole.swapping("- **半分钟**｜阿木｜2026-11-02\n", ""), "V0", "只写了 1 方"), (whole.swapping("先照半分钟试", "先照 47 秒试"), "V0", "材料里找不到这几样：47 秒试"),
    ] as [(String, String, String)]) func refused(answer: String, part: String, said: String) {
        let read = Write.read(answer, Self.page)
        #expect(Array(read.must.keys) == [part] && read.must[part]?.contains { $0.contains(said) } == true, "\(read.must)")
        let steps = Write.steps(answer, Self.page), names = ["J0": "结论", "M0": "常见误解", "V0": "有争议"]
        #expect(steps.contains { $0.name == names[part] } == (part == "J0") && steps.filter { $0.op == .write }.count == 3, "只有这一节不收，别的照收")
    }

    @Test("标着有误的：不能拿来定选哪个；「常见误解」里讲到、说了为什么不写的算有交代，都没有的提一句") func wrong() {
        var page = Self.page
        page.facets[1].claims.append(Self.hotter)
        let read = Write.read(Self.whole.swapping("磨细一格[^S3]", "磨细一格[^S3][^S5]"), page)
        #expect(read.must == ["J0": ["S5 标着有误，不能拿来定选哪个"]], "\(read.must)")
        #expect(read.better["M0"]?.first?.hasPrefix("S5 标着有误，这一节里没有") == true, "\(read.better)")
        let told = Self.whole.swapping("- **温度越高越好**：", "- **温度越高越好**[^S5]：")
        for good in [told, Self.whole + "\n没写：S5｜没几个人信"] {
            let read = Write.read(good, page)
            #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        }
    }

    @Test("记着要重写的没交，也没说用不着了：退回去要；标着有争议、这一节又没写的，提一句") func missing() {
        #expect(Write.read(Write.answer, Self.page).must.mapValues { $0.map { String($0.prefix(10)) } } == ["J0": ["没写：什么情况选什么"]], "从没写过的说清要写什么")
        var page = Self.page
        page.verdict = .init(id: "fJ", state: .must, text: "| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 酸 | 旧的[^sGone] | 要试 |")
        let read = Write.read(Write.answer, page)
        #expect(read.must == ["J0": ["没写：它讲的那几句变了，照现在的重写；用不着了，底下写「没有」"]], "\(read.must)")
        #expect(read.better == ["V0": ["S4 标着有争议，这一节里没有：写成一件，几方各说什么、怎么看"]], "\(read.better)")
        #expect(Write.read(Write.answer + "\n没写：S4｜说明书已经写清了", Self.settled).better.isEmpty)
    }

    @Test("写在「常见误解」「有争议」里的算有着落，只写在「结论」里的不算：下面没讲凭什么，点开也不知道是怎么回事") func placed() {
        let short = Write.answer.swapping("\n- **上限**：别再往上加太多，阿木有一回冲到 97 度，喝着是苦的[^S2]", "")
        let verdict = short + Self.verdict.swapping("92 度[^S1]", "92 度[^S1][^S2]") + Self.clashes
        #expect(Write.read(verdict, Self.page).better["F1"]?.contains { $0.contains("S2 没着落") } == true)
        let myth = short + Self.verdict + Self.myths + Self.clashes
        let clash = short + Self.verdict + Self.clashes.swapping("[^S4]", "[^S4][^S2]").swapping("先照半分钟试", "先照半分钟试；阿木说别超过 96 度")
        for good in [myth, clash] {
            #expect(Write.read(good, Self.page).better.isEmpty, "\(Write.read(good, Self.page).better)")
            #expect(!Write.steps(good, Self.page).contains { $0.op == .unused })
        }
    }

    @Test("「添」的一句只在这三节里用到：放进讲同一件的那句在的那一面，看不出的放头一面；一面都没写成的，不收") func added() {
        let plain = Write.answer.swapping("\n- **没有温度计**：水烧开以后揭开盖子放一分钟，大约就是 92 度[^N1]", "")
        let used = plain + Self.verdict.swapping("[^S1]", "[^N1]") + Self.clashes
        let steps = Write.steps(used, Self.page)
        #expect(steps.first { $0.op == .claim }.map { $0.facet == "fA" && $0.ref == "$3" } == true, "\(steps)")
        #expect(steps.contains { $0.text?.contains("水温提到 92 度[^$3]") == true })

        var both = Self.page
        both.facets[1].writes = true
        let finer = "\n\nF2\n**还酸，就磨细一格**\n- **滴得太快**：两分钟就滴完的，水走得太快[^S3]"
        let clash = plain + finer + Self.verdict + Self.clashes.swapping("先照半分钟试", "先照半分钟试[^N1]")
        #expect(Write.steps(clash, both).first { $0.op == .claim }.map { $0.facet == "fB" } == true, "闷蒸那句在「粗细」里：\(Write.steps(clash, both))")
        let verdict = plain + finer + Self.verdict.swapping("磨细一格[^S3]", "磨细一格[^S3][^N1]") + Self.clashes
        #expect(Write.steps(verdict, both).first { $0.op == .claim }.map { $0.facet == "fB" } == true, "\(Write.steps(verdict, both))")

        var page = Self.page
        page.facets[0].writes = false
        page.facets[0].text = "旧的一段[^sA]。"
        let read = Write.read(used.swapping("F1\n", "F0\n").swapping("提到 92 度，酸味", "提到 93.5 度，酸味"), page)
        #expect(read.must["J0"]?.contains { $0.contains("「添」的一句没处放") } == true, "\(read.must)")
    }

    @Test("页上一段正文都没有：不开这几节，原来有的跟着收") func blank() {
        var page = Self.page
        page.facets.removeLast()
        let none = "一句话：先提水温\n没写：S1、S2｜用不上" + Self.verdict.swapping("[^S3]", "[^S2]")
        #expect(!Write.steps(none, page).contains { $0.op == .facet || $0.op == .write })
        page.verdict = Self.settled.verdict
        #expect(Self.writes(Write.steps(none, page)) == ["收掉 fJ"])
    }

    @Test("表里的数不逐句问是谁说的；横条画多长算满是它自己定的，不当成编的数；表没标出处的提一句") func tables() {
        let table = "\n\n| 冲法 | 水温（横条，满 777 度） |\n| --- | --- |\n| **小林**[^S1] | 92 度 |\n| 再烫一点[^S2] | 97 度 |\n"
        let answer = Write.answer.swapping("\n- **上限**：别再往上加太多，阿木有一回冲到 97 度，喝着是苦的[^S2]", table)
        let read = Write.read(answer, Write.page)
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        let bare = Write.read(answer.swapping("再烫一点[^S2]", "再烫一点").swapping("**小林**[^S1]", "**小林**") + "\n没写：S2｜用不上", Write.page)
        #expect(bare.better["F1"]?.contains { $0.contains("表里没标出处") } == true, "\(bare.better)")
    }

    @Test("整页的字连三节一起数，超出不到一成的不退，说法多的页放宽；只补几句的一回照它现在有多长，最多宽四分之一（防：每来一条收藏就瘦一圈）") func sizes() {
        var page = Self.settled
        let clash = { (times: Int) in WriteQuestion.Section(id: "fV", state: .may, text: String(repeating: "两边都有道理。", count: times) + "[^sE]") }
        page.clashes = clash(80)
        #expect(Write.read(Write.answer, page).better["F1"] == nil, "多出几十个字，不值得再问一回")
        page.facets[0].text = String(repeating: "原来写的一句话。", count: 6)
        page.clashes = clash(110)
        #expect(Write.read(Write.answer, page).better["F1"] == nil, "本来就有这么长，补一句不叫它收")
        page.clashes = clash(160)
        #expect(Write.read(Write.answer, page).better["F1"]?.contains { $0.contains("最多 \(700 * 5 / 4) 个") } == true, "可也不能一回回涨上去")
        page.clashes = clash(120)
        page.facets[1].writes = true
        let read = Write.read(Write.answer, page)
        #expect(read.better["F1"]?.contains { $0.contains("整页 9") && $0.contains("最多 700 个") } == true && read.better["V0"] == nil, "\(read.better)")
        page.facets[1].claims += (0..<30).map { .init(id: "more\($0)", text: "编的第 \($0) 句", kind: .fact, mark: .confirmed) }
        #expect(page.longest == 980 && Write.read(Write.answer, page).better["F1"] == nil, "三十来句的页放得下两张表")
    }

    @Test("各节一起重写、整页太长：叫最长的几节各去掉三分之一，去到够为止（防：嫌整页长，却叫「结论」去收）", arguments: [
        ([20, 4, 16, 12, 5], ["F1", "F3", "F4"]), ([20, 2, 18, 3, 3], ["F1", "F3"]), ([9, 9, 9, 3, 3], []),
    ] as [([Int], Set<String>)]) func shorter(rows: [Int], told: Set<String>) {
        var page = Self.page
        page.facets = (1...5).map { number in
            var facet = WriteQuestion.Facet(id: "f\(number)", name: "第\(number)面", writes: true)
            facet.text = String(repeating: "原来写的一大段话。", count: 60)
            facet.claims = [.init(id: "c\(number)", text: "编的第 \(number) 句", kind: .fact, mark: .confirmed)]
            return facet
        }
        let bodies = zip(1..., rows).map { number, count in
            "F\(number)\n**这一节的结论**\n" + Array(repeating: "- **这一样**：写得再清楚一点也就是这么一句话[^S\(number)]", count: count).joined(separator: "\n")
        }
        let read = Write.read("一句话：编的一页\n\nJ0\n没有\n\n" + bodies.joined(separator: "\n\n"), page)
        #expect(read.must.isEmpty && Set(read.better.keys) == told, "\(read.must) \(read.better)")
        #expect(read.better.values.joined().allSatisfy { $0.contains("去掉三分之一") }, "\(read.better)")
    }

    // MARK: - 一问走完

    @Test("只退写坏了的那一节；退了两回还不行，可以写的就算了，记着要写的说得出没写成") func rounds() async throws {
        let bad = Self.whole.swapping("- **半分钟**｜阿木｜2026-11-02\n", ""), again = "V0\n**闷蒸要闷多久**（没有定论）[^S4]\n- **一分钟**｜小林"
        let fixed = try await Write.write([bad, "V0" + Self.clashes.dropFirst(4)], Self.page)
        #expect(fixed.asked.count == 2 && fixed.asked[1].question.contains("只交这几段：V0") && fixed.asked[1].question.contains("- V0：「闷蒸要闷多久」只写了 1 方"))
        #expect(fixed.result.failed.isEmpty && Self.writes(fixed.result.steps).count == 4)

        let gaveUp = try await Write.write([bad, again, again], Self.page)
        #expect(gaveUp.asked.count == 3 && gaveUp.result.failed.isEmpty && !gaveUp.result.isBlank && gaveUp.result.troubles.first?.hasPrefix("V0：") == true)
        #expect(Self.writes(gaveUp.result.steps).count == 3)

        var page = Self.settled
        page.facets[0].writes = false
        page.facets[0].text = "**先把水温提到 92 度。** 就这样[^sA]，再高就苦，阿木说的[^sB]。"
        page.clashes = .init(id: "fV", state: .must, text: "**要闷多久**（没有定论）[^sE]")
        let only = try await Write.write([again, again, again], page)
        #expect(only.result.failed == ["有争议"] && only.result.isBlank && Self.writes(only.result.steps).isEmpty)
        let done = try await Write.write(["一句话：先提水温\n\nV0\n没有\n没写：S4｜写清了"], page)
        #expect(done.asked.count == 1 && done.result.failed.isEmpty && !done.result.isBlank && Self.writes(done.result.steps) == ["收掉 fV"])
    }
}
