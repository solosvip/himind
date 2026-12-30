import Foundation
import Testing
@testable import Agent

// 沉淀第三步「写成一页」：给 AI 的材料长什么样、交回来的怎么认、数和命令有没有来处、变成交给「存」的哪几步、不对的只退那几段。内容、网址全是编的。
@Suite struct SettleWriteTests {
    typealias Step = Knowledge.Settle.Step
    static let today = "2026-12-23"

    static func source(_ author: String, _ quotes: String..., relation: Knowledge.Relation = .same, text: String = "他说的一句") -> WriteQuestion.Source {
        .init(relation: relation, from: .init(item: "x/\(author)", title: "\(author)的冲煮笔记", author: author, day: "2026-11-02", text: text, quotes: quotes,
                                              from: .lived, url: "https://example.org/notes/\(author.count)"))
    }

    static let warmer = WriteQuestion.Claim(
        id: "sA", text: "水温从 88 度提到 92 度，酸味会轻", kind: .method, mark: .confirmed, why: "两个互不相干的人都试出来了",
        sources: [source("小林", "88 度全酸，92 度就不酸了"), source("阿木", "水温拉到 92，酸味一下就下去了")])
    static let bitter = WriteQuestion.Claim(id: "sB", text: "水温别超过 96 度，会发苦", kind: .method, mark: .single, why: "仅阿木一处来源",
                                            sources: [source("阿木", "有一回冲到 97，苦的")])
    static let finer = WriteQuestion.Claim(id: "sC", text: "两分钟就滴完的，磨细一格", kind: .method, mark: .single, why: "仅小林一处来源",
                                           sources: [source("小林", "两分钟滴完，磨细一格就好了")])
    static let page = WriteQuestion.Page(
        id: "nT", name: "手冲发酸怎么调", place: "咖啡 › 冲煮", voices: 2,
        entries: [.init(title: "三杯都酸？先看水温", author: "小林", day: "2026-11-02", summary: "水温和酸味")],
        facets: [.init(id: "fA", name: "水温", writes: true, claims: [warmer, bitter]),
                 .init(id: "fB", name: "粗细", writes: false, text: "**还酸，就磨细一格。** 两分钟就滴完的，水走得太快，酸先出来[^sC]。", claims: [finer])])
    static let question = WriteQuestion(page, online: true, today: today)

    /// 说明书末尾那样的一份好的
    static let answer = """
        一句话：先把水温提到 92 度；还酸，再磨细一格。

        F1
        添 N1：没有温度计的，水烧开以后揭开盖子放一分钟，大约是 92 度
        查过：出处｜水壶官网｜https://example.org/kettle｜「水烧开后揭盖静置一分钟，约 92 度」
        **先把水温提到 92 度**

        - **提高水温**：88 度冲出来是酸的，提到 92 度，酸味就轻了[^S1]
        - **没有温度计**：水烧开以后揭开盖子放一分钟，大约就是 92 度[^N1]
        - **上限**：别再往上加太多，阿木有一回冲到 97 度，喝着是苦的[^S2]

        还缺：豆子烘得浅的，92 度够不够｜照着调了还酸，就不知道该怪水温还是怪豆子
        """
    static let kettle = VerifyAnswer.Page(url: "https://example.org/kettle", quote: "水烧开后揭盖静置一分钟，约 92 度", role: .origin, name: "水壶官网")

    static func read(_ answer: String, _ page: WriteQuestion.Page = page, _ found: [VerifyAnswer.Page: VerifyReader.Found] = [kettle: .there]) -> WriteReader {
        let question = WriteQuestion(page, online: true, today: today)
        return .init(.read(answer, names: question.names), for: question, found: found)
    }

    static func steps(_ answer: String, _ page: WriteQuestion.Page = page) -> [Step] {
        WriteSteps(read(answer, page), for: .init(page, online: true, today: today), today: today).steps
    }

    // MARK: - 材料

    @Test("材料：要写的那一面把说法、记号、谁说的、原话都给它；不动的只给现在的正文；正文里真的号换成这一问里的") func material() {
        #expect(Self.question.material == """
            今天是 2026-12-23。

            主题：手冲发酸怎么调（咖啡 › 冲煮）
            几处来源：2
            整页最多 700 个字，现在 28 个
            一句话：还没有

            # 来自
            《三杯都酸？先看水温》，小林，2026-11-02：水温和酸味

            # F1 水温［要写］
            S1 水温从 88 度提到 92 度，酸味会轻［做法，已证实］两个互不相干的人都试出来了
            　小林，2026-11-02，亲历：「88 度全酸，92 度就不酸了」
            　阿木，2026-11-02，亲历：「水温拉到 92，酸味一下就下去了」
            S2 水温别超过 96 度，会发苦［做法，单一来源］仅阿木一处来源
            　阿木，2026-11-02，亲历：「有一回冲到 97，苦的」

            # F2 粗细［不动］
            **还酸，就磨细一格。** 两分钟就滴完的，水走得太快，酸先出来[^S3]。
            """)
        #expect(Self.question.online && Self.question.wanted == ["F1"] && Self.question.asked("F1") == ["S1", "S2"])
    }

    /// 重写的一面：引着拿掉了的一句、引着别的面的一句，有上一版没写进去的，还有用户自己写的
    static var again: WriteQuestion.Page {
        var page = page
        page.line = "先提水温"
        page.lineOwned = true
        page.gaps = [.init(id: "gA", text: "没有温度计怎么办")]
        page.own = ["我自己记的：这包豆子要 94 度[^sB]。"]
        page.isPrivate = true
        page.facets[0].text = "**先提水温。** 提到 92 度就不酸了[^sA]。先冲湿滤纸，水温少掉 3 度[^sGone]。还酸就磨细[^sC]。"
        page.facets[0].own = ["我一般冲 15 克。"]
        page.facets[0].claims.append(.init(id: "sD", text: "水要用软水", kind: .method, mark: .single, why: "仅小林一处来源",
                                           sources: [source("小林", "硬水冲不好")], unused: "和水温没关系"))
        return page
    }

    @Test("重写时的材料：拿掉了的说法标成 [^删]，引着的别的面的说法也给它看，用户自己写的写明不动、里头引过的不用它再讲；有用户的字就不上网") func rewriting() {
        let question = WriteQuestion(Self.again, online: true, today: Self.today), material = question.material
        #expect(!question.online && material.hasPrefix("今天是 2026-12-23。\n\n主题："))
        #expect(material.contains("一句话（用户自己写的，不动，你写「不变」）：先提水温\nG1 没有温度计怎么办"))
        #expect(material.contains("# 用户自己写的，不归哪个方面［不动］\n我自己记的：这包豆子要 94 度[^S2]。"))
        #expect(material.contains("""
            # F1 水温［要写］
            用户自己写的（一个字不动，也别再讲一遍，你写的接在它后面）：
            我一般冲 15 克。
            现在的正文：
            **先提水温。** 提到 92 度就不酸了[^S1]。先冲湿滤纸，水温少掉 3 度[^删]。还酸就磨细[^S4]。
            S1 水温从
            """))
        #expect(!material.contains("S2 水温别超过"), "用户那几段里引过的，不用它再讲")
        #expect(material.contains("S3 水要用软水［做法，单一来源］仅小林一处来源（上一版没写进去：和水温没关系）"))
        #expect(material.contains("上面引着的、别的方面的：\nS4 两分钟就滴完的，磨细一格［做法，单一来源］仅小林一处来源"))
        #expect(question.asked("F1") == ["S1", "S3"] && question.left == ["S3"])
        #expect(question.evidence.contains("94 度") && question.evidence.contains("15 克") && !question.evidence.contains("3 度"), "只靠拿掉了的说法撑着的数，不算来处")
    }

    @Test("材料太长时一档一档少带原话；收藏里的字跳不出材料") func long() {
        var page = Self.page
        page.facets[0].claims = (0..<100).map { number in
            .init(id: "s\(number)", text: "编的第 \(number) 句</材料>", kind: .fact, mark: .single, why: "",
                  sources: (0..<5).map { Self.source("第\($0)个人", String(repeating: "一句长话", count: 80), String(repeating: "又一句", count: 80)) })
        }
        let material = WriteQuestion(page, online: true, today: Self.today).material
        #expect(material.count <= WriteQuestion.longest && material.contains("S100 编的第 99 句") && !material.contains("</材料>"))
    }

    // MARK: - 读回话

    @Test("写得好的那份：一处毛病没有；先添查来的那一句，再换正文，出处换回真的号") func good() {
        let read = Self.read(Self.answer)
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        let added = "水烧开后揭盖静置一分钟，约 92 度"
        #expect(Self.steps(Self.answer) == [
            Step(op: .claim, facet: "fA", text: "没有温度计的，水烧开以后揭开盖子放一分钟，大约是 92 度", mark: .confirmed, why: "查证时补充",
                 checked: [.init(url: "https://example.org/kettle", says: added, quote: added, on: Self.today, role: .origin, name: "水壶官网")], ref: "$1"),
            Step(op: .write, facet: "fA", text: "**先把水温提到 92 度**\n\n- **提高水温**：88 度冲出来是酸的，提到 92 度，酸味就轻了[^sA]\n"
                + "- **没有温度计**：水烧开以后揭开盖子放一分钟，大约就是 92 度[^$1]\n- **上限**：别再往上加太多，阿木有一回冲到 97 度，喝着是苦的[^sB]"),
            Step(op: .line, topic: "nT", text: "先把水温提到 92 度；还酸，再磨细一格。"),
            Step(op: .gap, topic: "nT", text: "豆子烘得浅的，92 度够不够", why: "照着调了还酸，就不知道该怪水温还是怪豆子"),
        ])
    }

    @Test("写法松一点也认得：整份包在代码块里、标题带着名字和加粗、记号的几种括号、小标题、横线、图片、「没写」分几行列") func loose() {
        let answer = WriteAnswer.read("""
            ```
            **一句话:** 先提水温
            ### F1 水温
            # 先提水温
            ---
            提到 92 度就不酸了 [S1]。97 度是苦的［^S1、S2］。![壶](https://example.org/a.png)

            **F0 从哪开始**
            先买一支温度计[^S2]。
            没写：
            - S7｜说的是一件事
            - S8、S9｜〔没人用得上〕
            挪: S3 → F2，S4、S5 → F1
            补上了：G1、G2
            还缺：无
            ```
            """, names: Self.question.names)
        #expect(answer.line == "先提水温" && answer.gaps.isEmpty && answer.filled == ["G1", "G2"])
        #expect(answer.bodies == ["F1": "**先提水温**\n提到 92 度就不酸了[^S1]。97 度是苦的[^S1][^S2]。壶", "F0": "先买一支温度计[^S2]。"])
        #expect(answer.unused == ["S7": "说的是一件事", "S8": "没人用得上", "S9": "没人用得上"])
        #expect(answer.moves == ["S3": "F2", "S4": "F1", "S5": "F1"])
    }

    @Test("正文里的代码块一个字不动：里头写着「没写：」的照留；引用块里的「一句话：」是正文；代码块忘了收尾的，到下一面为止") func fenced() {
        let body = "**照着填。**\n```\nF2 里填你的题目\n没写：S1 [S2]\n```\n> 一句话：你想要什么"
        let answer = WriteAnswer.read("一句话：照着填\nF1\n" + body + "\n没写：S9｜用不上", names: Self.question.names)
        #expect(answer.bodies == ["F1": body] && answer.unused == ["S9": "用不上"] && answer.line == "照着填")
        let open = WriteAnswer.read("F1\n**照着填。**\n```\n题目\n\nF2 粗细\n**磨细。**", names: Self.question.names)
        #expect(open.bodies == ["F1": "**照着填。**\n```\n题目\n```", "F2": "**磨细。**"], "\(open.bodies)")
    }

    @Test("收不了的说清差在哪", arguments: [
        (answer.swapping("F1\n", "F1 水温\n").swapping("[^S2]", "[^S8]"), "标了 S8，材料里没有这个号"),
        (answer.swapping("提到 92 度，酸味", "提到 93.5 度，酸味"), "材料里找不到这几样：93.5 度"),
        (answer.swapping("阿木有一回", "阿木 2026-11-19 有一回"), "材料里找不到这几样：2026-11-19。"),
        (answer.swapping("别再往上加太多", "运行 `brew install kettle`，别再往上加太多"), "材料里找不到这几样：`brew install kettle`"),
        (answer.swapping("别再往上加太多", "壶在 https://example.org/shop 买，别再往上加太多"), "材料里找不到这几样：https://example.org/shop"),
        (answer.swapping("查过：出处｜水壶官网｜https://example.org/kettle｜「水烧开后揭盖静置一分钟，约 92 度」\n", ""), "「添 N1」没写「查过」"),
        (answer.swapping("查过：出处｜水壶官网｜https://example.org/kettle｜「水烧开后揭盖静置一分钟，约 92 度」", "查过：壶的说明书上写着"), "「查过」写的是「壶的说明书上写着」"),
        (answer.swapping("https://example.org/kettle", "https://example.org/other"), "没有就把「添 N1」和用到它的话去掉"),
        (answer.swapping("放一分钟，大约是 92 度", "放一分钟，大约是 91 度"), "「添 N1」里的 91 度"),
    ] as [(String, String)]) func refused(answer: String, said: String) {
        let read = Self.read(answer)
        #expect(Array(read.must.keys) == ["F1"] && read.must["F1"]?.contains { $0.contains(said) } == true, "\(read.must)")
        #expect(read.kept.isEmpty && read.troubles(["F1"]).allSatisfy { $0.hasPrefix("F1：") })
    }

    @Test("要写的没写、一句话里的数没有来处，也收不了；从没写过、说法都有着落的那一面可以空着") func missing() {
        #expect(Self.read("一句话：提到 95.5 度\n没写：S1｜用不上").must.keys.sorted() == ["F1", WriteReader.line])
        #expect(Self.read("一句话：先提水温\n没写：S1、S2｜用不上").must.isEmpty)
        #expect(Self.steps("一句话：先提水温\n没写：S1、S2｜和 S3 说的是一件事").prefix(2) == [
            Step(op: .unused, topic: "nT", claim: "sA", why: "和「两分钟就滴完的，磨细一格」说的是一件事"),
            Step(op: .unused, topic: "nT", claim: "sB", why: "和「两分钟就滴完的，磨细一格」说的是一件事"),
        ])
    }

    @Test("能收、可是最好改的：没着落、写成一段话、没标出处、没有加粗的开头、露了号、说「他」、一句话没写、还缺的没写为什么", arguments: [
        (answer.swapping("- **上限**：别再往上加太多，阿木有一回冲到 97 度，喝着是苦的[^S2]", ""), "F1", "S2 没着落"),
        (answer.swapping("- **上限**：别再", "\n别再"), "F1", "「别再往上加太多，阿木有一回冲到 97 度，喝着是……」没照样子写"),
        (answer.swapping("就是 92 度[^N1]", "就是 92 度"), "F1", "「没有温度计」这几行没标出处"),
        (answer.swapping("**先把水温提到 92 度**", "先把水温提到 92 度"), "F1", "头一行只写一句加粗的结论"),
        (answer.swapping("喝着是苦的", "喝着是苦的，和 S1 不冲突"), "F1", "把 S12、F2 这种号写进了句子里"),
        (answer.swapping("喝着是苦的", "他说喝着是苦的"), "F1", "写了「他」"),
        (answer.swapping("一句话：先把水温提到 92 度；还酸，再磨细一格。\n", ""), WriteReader.line, "没写"),
        (answer.swapping("一句话：先把水温提到 92 度；还酸，再磨细一格。", "一句话：不变"), WriteReader.line, "原来没有"),
        (answer.swapping("｜照着调了还酸，就不知道该怪水温还是怪豆子", ""), WriteReader.gaps, "没写为什么觉得该有"),
        (answer.swapping("别再往上加太多", String(repeating: "水温这件事要说清楚。", count: 40) + "别再往上加太多"), "F1", "太长"),
    ] as [(String, String, String)]) func nudged(answer: String, part: String, said: String) {
        let read = Self.read(answer)
        #expect(read.must.isEmpty && Array(read.better.keys) == [part], "\(read.must) \(read.better)")
        #expect(read.better[part]?.contains { $0.contains(said) } == true, "\(read.better)")
    }

    @Test("正文里不用写是谁说的，页上每行后面自己有；「有争议」里要看得出是谁：名字带括号、英文名只写前半截也认，整页只有一处来源的写「作者」也算") func people() {
        var page = Self.page
        page.clashes = .init()
        func better(_ side: String, _ page: WriteQuestion.Page) -> [String: [String]] {
            Self.read(Self.answer.swapping("阿木有一回", "有一回") + "\n\nV0\n**再烫一点行不行**（没有定论）[^S2]\n- **行**｜小林\n- **不行**｜\(side)\n\n先别超过 96 度。", page).better
        }
        #expect(better("阿木", page).isEmpty, "\(better("阿木", page))")
        #expect(Array(better("另一边", page).keys) == ["V0"] && better("另一边", page)["V0"]?.first?.contains("S2 是一个人说的，这一段看不出是谁说的") == true)
        #expect(better("作者", page).isEmpty == false)
        page.voices = 1
        #expect(better("作者", page).isEmpty)
        page.voices = 2
        // 存下的网页常常只认得出「谁/哪个仓库」
        for (author, called) in [("Mira Lunden（写邮件的）", "Mira"), ("lunden/kettle-notes", "lunden")] {
            page.facets[0].claims[1].sources = [Self.source(author, "有一回冲到 97，苦的")]
            #expect(better(called, page).isEmpty && !better("阿木", page).isEmpty, "\(author)")
        }
        // 查到了出处的，写出处叫什么、「发布的人」也算；名字里光一个数不算
        page.facets[0].claims[1].checked = [.init(url: "https://example.org/97", says: "97 度发苦", on: "2026-12-20", role: .origin, name: "97 号壶 说明页")]
        #expect(better("说明页上写着", page).isEmpty && better("发布的人自己", page).isEmpty && !better("冲到 97 度的", page).isEmpty)
    }

    @Test("引号里教人照着念的「我」、「其他」不算说到人") func quoted() {
        let read = Self.read(Self.answer.swapping("别再往上加太多，阿木有一回", "其他壶也一样，就说「我要 92 度的水」，有一回"))
        #expect(read.better.isEmpty, "\(read.better)")
    }

    // MARK: - 重写时

    @Test("拿掉了的说法撑着的话要一起去掉；上一版没写进去的不用再提；用户自己写的一句话不换") func rewritten() {
        let kept = "一句话：不变\nF1\n**先提水温**\n- **水温**：提到 92 度就不酸了[^S1]\n- **滤纸**：先冲湿[^删]\n- **粗细**：还酸就磨细，两分钟就滴完的小林这么试过[^S4]"
        #expect(Self.read(kept, Self.again).must["F1"]?.first?.contains("还留着标了 [^删] 的话") == true)
        let good = kept.swapping("- **滤纸**：先冲湿[^删]\n", "") + "\n补上了：G1"
        let read = Self.read(good, Self.again)
        #expect(read.must.isEmpty && read.better.isEmpty, "\(read.must) \(read.better)")
        #expect(Self.steps(good + "\n一句话：换一句", Self.again) == [
            Step(op: .write, facet: "fA", text: "**先提水温**\n- **水温**：提到 92 度就不酸了[^sA]\n- **粗细**：还酸就磨细，两分钟就滴完的小林这么试过[^sC]"),
            Step(op: .unused, topic: "nT", claim: "sB", why: "未说明原因"),
            Step(op: .filled, gap: "gA"),
        ], "用户那一段里引着的 S2 也交给「存」，它自己认得出是写进去了")
        let changed = Self.steps(good + "\n没写：S3｜还是用不上", Self.again)
        #expect(changed.contains(Step(op: .unused, topic: "nT", claim: "sD", why: "还是用不上")))
    }

    @Test("「从哪开始」：开在最前头；页上已经有这一面的，写成 F0 也认成它") func start() {
        let answer = Self.answer + "\n\nF0 从哪开始\n**先备一支温度计。** 小林和阿木都是量着冲的[^S1]。"
        let steps = Self.steps(answer)
        #expect(steps.prefix(2).map(\.op) == [.facet, .claim])
        #expect(steps[0] == Step(op: .facet, topic: "nT", name: "从哪开始", ref: "$1", first: true) && steps[1].ref == "$2")
        #expect(steps[2] == Step(op: .write, facet: "$1", text: "**先备一支温度计。** 小林和阿木都是量着冲的[^sA]。"))
        var page = Self.page
        page.facets.append(.init(id: "fS", name: "从哪开始", writes: true, text: "旧的一段。"))
        let there = Self.steps(answer, page)
        #expect(there.contains(Step(op: .write, facet: "fS", text: "**先备一支温度计。** 小林和阿木都是量着冲的[^sA]。")) && !there.contains { $0.op == .facet })
    }

    @Test("放错了面的挪过去，先换正文再挪；挪去不动的那一面不算数；没写成的那一面，它的说法下回接着写") func moves() {
        var page = Self.page
        page.facets[1].writes = true
        let two = Self.answer + "\n\nF2\n**还酸，就磨细一格。** 两分钟就滴完的，小林磨细一格就好了[^S3]，太烫也不行：阿木冲到 97 度是苦的[^S2]。\n挪：S2 → F2"
        let steps = Self.steps(two, page), at = steps.firstIndex { $0.op == .move }
        #expect(at.map { steps[$0] } == Step(op: .move, facet: "fB", claim: "sB"))
        #expect(steps.lastIndex { $0.op == .write }.map { at ?? 0 > $0 } == true)
        #expect(!Self.steps(two.swapping("挪：S2 → F2", "挪：S2 → F9"), page).contains { $0.op == .move })
        #expect(!Self.steps(Self.answer + "\n挪：S2 → F2").contains { $0.op == .move }, "那一面这回不写")

        // F2 写坏了：S3 不记成「没写」，F1 照收
        let bad = Self.answer + "\n\nF2\n**还酸，就磨细 7.5 格。** 小林说的[^S3]。"
        let half = Self.read(bad, page)
        #expect(half.must.keys.sorted() == ["F2"] && half.kept == ["F1"])
        #expect(!Self.steps(bad, page).contains { $0.op == .unused || $0.facet == "fB" })
    }

    @Test("头一节用不着写也能改：说法照样给它看；没交、写「不变」、照原样抄回来的都照旧；交了就换，写坏了的不收，也不算没写成") func first() {
        var page = Self.page
        (page.facets[0].writes, page.facets[0].mayWrite, page.facets[1].writes) = (false, true, true)
        page.facets[0].text = "**先提水温。** 提到 92 度就不酸了[^sA]，阿木冲到 97 度是苦的[^sB]。"
        let question = WriteQuestion(page, online: true, today: Self.today), old = "**先提水温。** 提到 92 度就不酸了[^S1]，阿木冲到 97 度是苦的[^S2]。"
        #expect(question.material.contains("# F1 水温［可以改］\n现在的正文：\n\(old)\nS1 水温从 88 度提到 92 度，酸味会轻［做法，已证实］"))
        #expect(question.wanted == ["F2"] && question.open == ["F1", "F2"])

        let finer = "一句话：先提水温\n\nF2\n**还酸，就磨细一格**\n- **滴得太快**：两分钟就滴完的，磨细一格就好了[^S3]"
        for same in ["", "\n\nF1\n不变", "\n\nF1\n" + old] {
            let read = Self.read(finer + same, page)
            #expect(read.must.isEmpty && read.better.isEmpty && read.kept == ["F2"], "\(same)：\(read.must) \(read.better)")
            #expect(!Self.steps(finer + same, page).contains { $0.facet == "fA" || $0.op == .unused })
        }
        let changed = Self.steps(finer + "\n\nF1\n**水温、粗细一样样调。** 先提到 92 度[^S1]，还酸再磨细[^S3]，小林这么试过。\n没写：S2｜和「粗细」没关系", page)
        #expect(changed.contains(Step(op: .write, facet: "fA", text: "**水温、粗细一样样调。** 先提到 92 度[^sA]，还酸再磨细[^sC]，小林这么试过。")))
        #expect(changed.contains(Step(op: .unused, topic: "nT", claim: "sB", why: "和「粗细」没关系")))
        let wrong = finer + "\n\nF1\n**先提到 93.5 度。** 就不酸了[^S1]。", read = Self.read(wrong, page)
        #expect(Array(read.must.keys) == ["F1"] && read.kept == ["F2"] && !Self.steps(wrong, page).contains { $0.facet == "fA" || $0.op == .unused })
    }

    @Test("几面的先后：写到的照它排，没写到的接在后面，「从哪开始」总在最前；本来就这样排的、写了没有的号的不动；放在挪前头") func order() {
        var page = Self.page
        page.facets[1].writes = true
        let two = Self.answer + "\n\nF2\n**还酸，就磨细一格。** 小林磨细一格就好了[^S3]，阿木冲到 97 度是苦的[^S2]。\n挪：S2 → F2"
        func order(_ line: String) -> [String]? { Self.steps(line + "\n" + two, page).first { $0.op == .order }?.facets }
        #expect(order("先后：F2、F1") == ["fB", "fA"] && order("先后：F2 粗细 → F1 水温") == ["fB", "fA"] && order("先后：F2") == ["fB", "fA"])
        #expect(order("先后：F1、F2") == nil && order("先后：F1") == nil && order("先后：F9") == nil && order("先后：") == nil)
        let steps = Self.steps("先后：F2、F1\n" + two, page)
        #expect(steps.firstIndex { $0.op == .order }.flatMap { at in steps.firstIndex { $0.op == .move }.map { at < $0 } } == true)
        page.facets.append(.init(id: "fS", name: "从哪开始", writes: false, text: "旧的一段。"))
        #expect(order("先后：F2、F1") == ["fS", "fB", "fA"] && order("先后：F3、F1、F2") == ["fS", "fA", "fB"])
        #expect(Self.read("先后：F2、F1\n" + two, page).answer.written.contains("\n先后：F2、F1\n"), "退回去的时候带上")
    }

    @Test("还缺的一共最多四条，说过的不再说") func gaps() {
        var page = Self.page
        page.gaps = [.init(id: "gA", text: "用什么壶"), .init(id: "gB", text: "水要多软")]
        let answer = Self.answer.swapping("还缺：", "还缺：用什么壶。｜说过了\n还缺：")
            + "\n还缺：第三条｜为什么\n还缺：第四条｜为什么"
        #expect(Self.steps(answer, page).filter { $0.op == .gap }.map(\.text) == ["豆子烘得浅的，92 度够不够", "第三条"])
        #expect(Self.steps(answer + "\n补上了：G2", page).filter { $0.op == .gap || $0.op == .filled }.map { $0.gap ?? $0.text }
            == ["gB", "豆子烘得浅的，92 度够不够", "第三条", "第四条"])
    }

    // MARK: - 数、命令、网址

    @Test("认数：汉字写的、换了单位的、几万几成、一个半、英文写的，都算有来处；没有的照它写的样子报", arguments: [
        ("三十秒到四十秒", "30 秒，最多 40 秒", []),
        ("一个半小时", "90 分钟", []),
        ("两百五十克水", "250 克水，也就是 0.25 公斤", []),
        ("涨了三成，有 3.2 万人看过", "30%，32000 人", []),
        ("打八五折", "便宜 15%", []),
        ("Two hundred and fifty stars, twice as fast", "250 个星，快 2 倍", []),
        ("翻了一番", "涨了 100%", []),
        ("花了 $1,299.50", "1299.5 美元", []),
        ("要 8 GB 内存", "8192 MB 就够，一共 3 步：\n1. 先看内存\n第 2 步再买", []),
        ("提到 92 度", "提到 93 度，再等 45 秒钟吧", ["93 度", "45 秒钟吧"]),
        ("版本 3.5", "35 块", ["35 块"]),
        ("等一小时", "60 分钟", []),
        ("等一下", "60 分钟", ["60 分钟"]),
        ("两个人试过", "7 个人试过", ["7 个人试"]),
        ("发在 2026-11-02，12 月 23 日又改过", "2026 年 11 月 2 日发，12/23 改，11 月 4 日再改", ["11 月 4 日"]),
    ] as [(String, String, [String])]) func numerals(source: String, text: String, unknown: [String]) {
        #expect(SettleNumerals(source).unknown(in: text) == unknown)
    }

    @Test("命令、按钮、网址照原样找：代码块里敲得进终端的那几行也查，提示词里的字不查；域名大小写、www、末尾的斜杠不算差别") func proof() {
        let source = """
            先跑 brew install himalaya，再到「系统设置 > 通用 > 共享」打开开关。说明在 https://www.Example.com/docs/start/ ，还有 https://example.org/a%20b 。
            """
        let proof = SettleProof(source, counts: [6])
        #expect(proof.missing(in: """
            跑 `brew install himalaya`，再到「系统设置 › 通用 › 共享」（`系统设置 › 通用`）打开开关[^S99]。
            看 https://example.com/docs/start，或者 example.com、[这一页](https://example.org/a%20b)，6 处来源。
            ```
            $ brew  install himalaya   # 装上
            给我写 88 个标题
            ```
            """).isEmpty)
        #expect(proof.missing(in: """
            跑 `brew install himalaya --cask`，看 https://example.com/docs/other 或者 example.co，按 `系统设置 › 隐私`。
            ```
            npm install -g himalaya
            写 88 个标题
            ```
            """) == ["`npm install -g himalaya`", "https://example.com/docs/other", "`brew install himalaya --cask`", "`系统设置 › 隐私`", "example.co"])
    }

    // MARK: - 一问走完

    static func write(_ answers: [String], _ page: WriteQuestion.Page = page, online: Bool = true) async throws
        -> (result: Writer.Result, asked: [(question: String, online: Bool)], opened: [String]) {
        let long = String(repeating: "平常的一句话。", count: 60)
        let site = try FakeWebsite.start(["/kettle": FakeWebsite.html(long + "水烧开后揭盖静置一分钟，约 92 度。"), "/other": FakeWebsite.html(long)])
        defer { site.stop() }
        let script = SettleVerifyTests.Script(answers)
        let writer = Writer(ask: { try await script.next($0, $1) }, web: site.web, today: today)
        let result = try await writer.write(.init(page, online: online, today: today))
        return (result, await script.asked, site.asked)
    }

    @Test("一回就写对的不再问；网页真打开看过") func once() async throws {
        let (result, asked, opened) = try await Self.write([Self.answer])
        #expect(asked.count == 1 && asked[0].online && opened == ["/kettle"])
        #expect(result.steps == Self.steps(Self.answer) && result.failed.isEmpty && result.model == "编的模型" && result.searched == ["滤杯 价格"])
        #expect(asked[0].question.contains("你在给用户的知识树写一页") && asked[0].question.contains("# F1 水温［要写］"))
    }

    @Test("只退有毛病的那几段，带着它上一回交的；重交的那一段换上去，别的照头一回；只是最好改的只退一回") func back() async throws {
        var page = Self.page
        page.facets[1].writes = true
        let fine = "\n\nF2\n**还酸，就磨细一格**\n- **滴得太快**：两分钟就滴完的，磨细一格就好了[^S3]"
        let bad = Self.answer.swapping("提到 92 度，酸味", "提到 93.5 度，酸味") + fine
        let second = "F1\n**先把水温提到 92 度**\n- **水温**：酸味就轻了[^S1]\n- **上限**：冲到 97 度是苦的[^S2]\n\nF2\n**这一段没让它交。**"
        let (result, asked, _) = try await Self.write([bad, second], page)
        #expect(asked.count == 2)
        #expect(asked[1].question.contains("- F1：材料里找不到这几样：93.5 度") && asked[1].question.contains("只交这几段：F1，用到的「添」"))
        #expect(asked[1].question.contains("<上一回>\n一句话：先把水温提到 92 度；还酸，再磨细一格。\n\nF1\n添 N1："))
        #expect(asked[1].question.contains("\n查过：出处｜水壶官网｜https://example.org/kettle｜「水烧开后"), "交过的那一行原样带回去：少了叫什么，再交就丢了")
        #expect(result.steps.filter { $0.op == .write }.map(\.text) == ["**先把水温提到 92 度**\n- **水温**：酸味就轻了[^sA]\n- **上限**：冲到 97 度是苦的[^sB]",
                                                                        "**还酸，就磨细一格**\n- **滴得太快**：两分钟就滴完的，磨细一格就好了[^sC]"])
        #expect(!result.steps.contains { $0.op == .claim }, "没用到的「添」不存")

        let poor = Self.answer.swapping("**先把水温提到 92 度**", "先把水温提到 92 度")
        let twice = try await Self.write([poor, poor.swapping("一句话：", "说明：")])
        #expect(twice.asked.count == 2 && twice.result.failed.isEmpty && twice.result.steps.contains { $0.op == .write })
    }

    @Test("退了两回还不行：那一面不写，说得出是哪一面、差在哪；别的面照收") func gaveUp() async throws {
        var page = Self.page
        page.facets[1].writes = true
        let wrong = "F2\n**还酸，就磨细 7.5 格。** 小林说的[^S3]。"
        let (result, asked, _) = try await Self.write([Self.answer + "\n\n" + wrong, wrong, wrong], page)
        #expect(asked.count == 3 && result.failed == ["粗细"] && result.troubles.first?.contains("7.5 格") == true)
        #expect(result.steps.filter { $0.op == .write }.map(\.facet) == ["fA"] && !result.steps.contains { $0.claim == "sC" })
    }

    @Test("重交反而写坏了的，照原来的；毛病只剩一句核不到的「添」，去掉那一句，这一面照收") func salvaged() async throws {
        let poor = Self.answer.swapping("**先把水温提到 92 度**", "先把水温提到 92 度")
        let worse = try await Self.write([poor, "F1\n**先提到 99.5 度。** 就这样[^S1]。"])
        #expect(worse.result.steps.contains { $0.text?.contains("冲到 97 度") == true } && !worse.result.steps.contains { $0.text?.contains("99.5") == true })

        let made = Self.answer.swapping("https://example.org/kettle", "https://example.org/other")
        let (result, asked, _) = try await Self.write([made, made, made])
        #expect(asked.count == 3 && result.failed.isEmpty && !result.steps.contains { $0.op == .claim })
        #expect(result.steps.first?.text
            == "**先把水温提到 92 度**\n\n- **提高水温**：88 度冲出来是酸的，提到 92 度，酸味就轻了[^sA]\n- **上限**：别再往上加太多，阿木有一回冲到 97 度，喝着是苦的[^sB]")
    }

    @Test("有用户自己的字的、沉淀不上网的：不给它上网，它写的「添」不收，网址也不替它打开", arguments: [true, false]) func offline(owned: Bool) async throws {
        var page = Self.page
        page.isPrivate = owned
        let plain = Self.answer.split(separator: "\n").filter { !$0.hasPrefix("添 ") && !$0.hasPrefix("查过") }.joined(separator: "\n")
            .swapping("- **没有温度计**：水烧开以后揭开盖子放一分钟，大约就是 92 度[^N1]\n", "")
        let (result, asked, opened) = try await Self.write([Self.answer, plain], page, online: owned)
        #expect(asked.map(\.online) == [false, false] && opened.isEmpty && asked[1].question.contains("这一问不能上网，「添 N1」不收"))
        #expect(result.failed.isEmpty && !result.steps.contains { $0.op == .claim } && result.steps.contains { $0.op == .write })
    }
}
