import Foundation
import Shared
import Testing
@testable import Agent

/// 模型报回来的一样样核对（提示词第 01 张，PromptAnswer）：字照原文抄，对不上的整条不要，小处不对的拿掉那一样、说清哪里不对。内容全是编的。
@Suite struct PromptAnswerTests {
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    static let categories: [PromptAsk.Category] = [
        .init(kind: .image, name: "插画", note: nil), .init(kind: .video, name: "剧情", note: nil), .init(kind: .web, name: "三维", note: nil),
        .init(kind: .text, name: "写作", note: nil),
    ]
    static let film = """
        0-3s: A tiny boat drifts past the [desk lamp].
        3-8s: The boat meets a paper whale 🐳 near the [desk lamp].

        Negative: text, watermark
        """
    static let post = """
        今天的三条，前两条画图，后一条做视频，用的 seedance2.5
        一只纸船漂在木桌上，水彩，[颜色]色调
        一只纸船停在窗台上，水彩，暖色调
        \(film)
        换成你自己的灯就行
        """

    /// 一条推文：上面那段字，两张图、一段视频
    static func text(_ words: String = post) throws -> PromptText {
        let media = [ListFixtures.photo("https://example.com/1.jpg", width: 1, height: 1), ListFixtures.photo("https://example.com/2.jpg", width: 1, height: 1),
                     ListFixtures.video(poster: "https://example.com/p.jpg", variants: [("https://example.com/v.mp4", 900)])]
        return try PromptTextTests.tweets([ListFixtures.tweet("100", media: media).setting(["legacy", "full_text"], .string(words))])
    }

    static func read(_ picks: [Pick], of text: PromptText) throws -> PromptAnswer {
        try read(Model.answer(picks, in: PromptTextTests.shown(text)), of: text)
    }

    static func read(_ reply: String, of text: PromptText) throws -> PromptAnswer {
        try PromptAnswer.read(reply, of: text, in: text.rows.indices, categories: categories)
    }

    static func part(_ text: String, _ span: PromptAPI.Span) -> String {
        String(decoding: Array(text.utf16)[span.at..<(span.at + span.length)], as: UTF16.self)
    }

    @Test("三条各是各的：字照原文抄，图、视频、可替换处、时间段都对；表情后面的位置也数得准；模型写明了的才记") func reads() throws {
        let text = try Self.text()
        let answer = try Self.read([
            Pick("一只纸船漂在木桌上，水彩，[颜色]色调", category: "插画", title: "纸船漂过木桌", more: ["images": Model.numbers(1), "slots": Model.words("[颜色]"), "refs": .int(-1)]),
            Pick("一只纸船停在窗台上，水彩，暖色调", category: "插画", title: "窗台上的纸船", more: ["images": Model.numbers(1, 2), "references": Model.numbers(2)]),
            Pick(Self.film, kind: "video", category: "剧情", title: "纸船遇见纸鲸", more: [
                "videos": Model.numbers(1), "model": .string("Seedance 2.5"), "said": .string("seedance2.5"), "slots": Model.words("[desk lamp]"),
                "segments": Model.segments((0, 3, "0-3s: A tiny"), (3, 8, "3-8s: The boat")),
            ]),
        ], of: text)
        #expect(answer.troubles.isEmpty && answer.missed == 0, "\(answer.troubles)")
        try #require(answer.found.count == 3)
        let (first, second, film) = (answer.found[0], answer.found[1], answer.found[2])
        #expect(first.text == "一只纸船漂在木桌上，水彩，[颜色]色调" && first.images == [1] && first.references == -1 && first.model == nil)
        #expect(first.slots.map { Self.part(first.text, $0) } == ["[颜色]"])
        #expect(second.images == [1] && second.inputs == [2] && second.references == 1, "参考图不算照它做出来的")
        #expect(film.text == Self.film && film.kind == .video && film.category == "剧情" && film.videos == [1] && film.model == "Seedance 2.5")
        #expect(film.slots.map { Self.part(film.text, $0) } == ["[desk lamp]", "[desk lamp]"], "同一处出现几次标几次")
        #expect(film.segments.map { [$0.start, $0.end] } == [[0, 3], [3, 8]])
        #expect(film.segments.map { Self.part(film.text, .init(at: $0.at, length: $0.length)) }
            == ["0-3s: A tiny boat drifts past the [desk lamp].", "3-8s: The boat meets a paper whale 🐳 near the [desk lamp]."], "整条都管的要求不算最后一段的")
    }

    @Test("断成两截的接起来，中间空一行；另一种文字的那份存成译文；同一段字报两遍只留一条；包在代码框里回的也认") func joins() throws {
        let text = try Self.text("第一截：雨停以后，\n中间说句闲话\n第二截：屋檐还在滴水\nAfter the rain, the [eaves] still drip")
        let other = JSONValue.array([Model.mark(4, "After the ra", 4, " still drip")])
        let answer = try Self.read([
            Pick("第一截：雨停以后，", "第二截：屋檐还在滴水", kind: "text", category: "写作", more: ["other": other, "slots": Model.words("[eaves]")]),
            Pick("第一截：雨停以后，", "第二截：屋檐还在滴水", kind: "text", category: "写作"),
        ], of: text)
        #expect(answer.found.map(\.text) == ["第一截：雨停以后，\n\n第二截：屋檐还在滴水"] && answer.troubles.isEmpty, "\(answer)")
        #expect(answer.found.first?.translation == "After the rain, the [eaves] still drip" && answer.found.first?.slots == [], "只在另一份里有的可替换处不算错，不为它再问")
        let fenced = "好的：\n```json\n" + Model.answer([Pick("After the rain, the [eaves] still drip")], in: PromptTextTests.shown(text)) + "\n```"
        #expect(try Self.read(fenced, of: text).found.count == 1)
    }

    @Test("分几步给的，一口气从第一个代码框圈到了最后一个框：照框断开，作者讲给读者听的不进来，小标题留着；一个框里的、框外面起头的照原样") func apart() throws {
        let post = """
            先让它数清楚，再动笔。

            ### 第一步：数灯笼

            一行一盏，别让它写感想。

            ```text
            数一数码头上有几盏灯笼，一行一盏。
            只写看得见的，不猜。
            ```

            ### 第二步：排成一圈

            ```text
            按亮度把灯笼排成一圈。

            最亮的放在最前面。
            ```

            后半句是我第二年才加上的。

            有一盏还真是歪的。

            ```text
            最后挑出歪着的那盏，说说怎么扶正。
            ```
            """
        let text = try Self.text(post)
        /// 从第几行的哪几个字，一截圈到第几行的哪几个字
        func texts(_ from: Int, _ start: String, _ to: Int, _ end: String) throws -> [String] {
            let whole = Pick("先让它数清楚，再动笔。", kind: "text", category: "写作", more: ["parts": .array([Model.mark(from, start, to, end)])])
            let answer = try Self.read([whole], of: text)
            #expect(answer.troubles.isEmpty, "\(answer.troubles)")
            return answer.found.map(\.text)
        }
        let first = "数一数码头上有几盏灯笼，一行一盏。\n只写看得见的，不猜。", second = "按亮度把灯笼排成一圈。\n\n最亮的放在最前面。"
        #expect(try texts(4, "数一数码头上有几盏灯笼", 11, "说说怎么扶正。") == [[first, "### 第二步：排成一圈\n\n" + second, "最后挑出歪着的那盏，说说怎么扶正。"].joined(separator: "\n\n")])
        #expect(try texts(7, "按亮度把灯笼", 8, "放在最前面。") == [second], "框里空着一行的还是一截")
        #expect(try texts(6, "### 第二步：排成一圈", 8, "放在最前面。") == ["### 第二步：排成一圈\n\n" + second])
        #expect(try texts(10, "有一盏还真是歪的。", 11, "说说怎么扶正。") == ["有一盏还真是歪的。\n\n最后挑出歪着的那盏，说说怎么扶正。"], "框外面起头的说不准是谁的话，不动")
    }

    @Test("开头结尾对不上的整条不要，说清是哪一条、哪几个字；对得上的照留") func misses() throws {
        let text = try Self.text()
        func reply(_ parts: JSONValue) -> String {
            Model.json(["prompts": .array([.object(["kind": .string("image"), "category": .string("插画"), "title": .string("纸船"), "parts": .array([parts])])])])
        }
        func trouble(_ parts: JSONValue) throws -> String {
            let answer = try Self.read(reply(parts), of: text)
            #expect(answer.found.isEmpty && answer.missed == 1)
            return answer.troubles.first ?? ""
        }
        #expect(try trouble(Model.mark(2, "一只木船漂在", 2, "[颜色]色调")) == "第 1 条「纸船」：第 2 行里找不到「一只木船漂在」，要照抄那一行里的字")
        #expect(try trouble(Model.mark(1, "条", 1, "seedance2.5")) == "第 1 条「纸船」：第 1 行里「条」出现了 3 次，分不出是哪一处，多抄几个字")
        #expect(try trouble(Model.mark(3, "一只纸船停在", 2, "[颜色]色调")).contains("结尾跑到开头前面去了"))
        #expect(try trouble(Model.mark(99, "没有的字", 99, "没有的字")).contains("第 99 行里找不到"))
        #expect(try trouble(.object(["start": .string("一只纸船")])) == "第 1 条「纸船」：没写从第几行起")
        let mixed = try Self.read([Pick("一只纸船停在窗台上，水彩，暖色调", category: "插画")], of: text)
        #expect(mixed.found.count == 1 && mixed.missed == 0)
    }

    @Test("小处不对：分类归「其他」、图号拿掉、可替换处拿掉，这条照留，哪里不对都说清；没写明的模型不记、也不为它再问") func troubles() throws {
        let text = try Self.text()
        let answer = try Self.read([
            Pick(Self.film, kind: "video", category: "插画", title: "这个题目写得实在是太长太长太长太长了吧", more: [
                "images": Model.numbers(7), "videos": Model.numbers(1), "slots": Model.words("[desk lamp]", "[花瓶]"),
                "model": .string("Kling 3"), "said": .string("kling"),
            ]),
            Pick("一只纸船停在窗台上，水彩，暖色调", kind: "text", category: "写作", more: ["line": .string("替你画一只纸船"), "title": .string("")]),
        ], of: text)
        try #require(answer.found.count == 2 && answer.missed == 0)
        let (film, words) = (answer.found[0], answer.found[1])
        #expect(film.category == "其他" && film.images.isEmpty && film.videos == [1] && film.slots.count == 2 && film.model == nil)
        #expect(answer.troubles == [
            "第 1 条「这个题目写得实在是太长太长太长太长了吧」：分类表里 video 底下没有「插画」",
            "第 1 条「这个题目写得实在是太长太长太长太长了吧」：images 里的 7 不对，原文里没有〔图 7〕",
            "第 1 条「这个题目写得实在是太长太长太长太长了吧」：slots 里的「[花瓶]」在圈出来的字里找不到",
            "第 2 条：没写 title",
        ], "\(answer.troubles)")
        #expect(words.line == "替你画一只纸船。" && words.title.hasPrefix("一只纸船停在窗台上") && words.segments.isEmpty, "\(words)")
    }

    @Test("前端的：那句说明短一些，长了、没写的说一声；时间段只有视频要") func web() throws {
        let words = "用 Three.js 做一座能拖着转的灯塔\n0-3s: 灯亮\n3-8s: 灯灭", text = try Self.text(words)
        func read(_ line: String) throws -> (one: PromptFinding, troubles: [String]) {
            let answer = try Self.read([Pick(words, kind: "web", category: "三维", title: "夜空灯塔", more: ["line": .string(line)])], of: text)
            return (try #require(answer.found.first), answer.troubles)
        }
        let good = try read("能拖着转、滚轮缩放的夜空灯塔")
        #expect(good.one.kind == .web && good.one.category == "三维" && good.one.segments.isEmpty && good.troubles.isEmpty, "\(good.troubles)")
        #expect(good.one.line == "能拖着转、滚轮缩放的夜空灯塔。")
        #expect(try read(String(repeating: "长", count: 25)).troubles == ["第 1 条「夜空灯塔」：line 有 25 个字，最多 24 个"])
        #expect(try read("").troubles == ["第 1 条「夜空灯塔」：没写 line"])
    }

    @Test("每一段在演什么：一段对一段，多一段少一段的照第几秒起对，两头的标点去掉；没写、太长、一段都没标的再问一回") func lines() throws {
        let words = "0-3s: 纸船出港\n3-6s: 遇见纸鲸\n6-9s: 靠岸", text = try Self.text(words)
        func told(_ list: [(Double, Double, String, String?)]) throws -> (lines: [String?], troubles: [String]) {
            let segments = JSONValue.array(list.map { from, to, start, line in
                var one: [String: JSONValue] = ["from": .double(from), "to": .double(to), "start": .string(start)]
                one["line"] = line.map(JSONValue.string)
                return .object(one)
            })
            let answer = try Self.read([Pick(words, kind: "video", category: "剧情", title: "纸船", more: ["segments": segments])], of: text)
            return (try #require(answer.found.first).segments.map(\.line), answer.troubles)
        }
        let all = try told([(0, 3, "0-3s: 纸船", "纸船漂出港口。"), (3, 6, "3-6s: 遇见", "遇见 1头纸鲸"), (6, 9, "6-9s: 靠岸", "纸船靠岸")])
        #expect(all.lines == ["纸船漂出港口", "遇见 1 头纸鲸", "纸船靠岸"] && all.troubles.isEmpty, "\(all)")
        // 有一段抄错了，时间段照字里的来；它写的那几句照第几秒起对上
        let fewer = try told([(0, 3, "没有的字", "纸船漂出港口"), (6, 9, "6-9s: 靠岸", "纸船靠岸")])
        #expect(fewer.lines == ["纸船漂出港口", nil, "纸船靠岸"] && fewer.troubles.isEmpty, "\(fewer)")
        let bare = try told([(0, 3, "0-3s: 纸船", "纸船漂出港口"), (3, 6, "3-6s: 遇见", nil), (6, 9, "6-9s: 靠岸", String(repeating: "长", count: 21))])
        #expect(bare.lines[1] == nil && bare.troubles.count == 2 && bare.troubles[0].hasSuffix("segments 里有 1 段没写 line"), "\(bare)")
        let none = try told([])
        #expect(none.lines == [nil, nil, nil] && none.troubles == ["第 1 条「纸船」：圈出来的字里分了 3 段，segments 是空的，每段都要写上"], "\(none)")
    }

    @Test("先用哪几条画图：说的是第几条，换成那条在哪；没圈准的、说成自己的不算，续集不把上一集收成前一步") func uses() throws {
        let text = try Self.text()
        let answer = try Self.read([
            Pick("一只纸船漂在木桌上，水彩，[颜色]色调"), Pick("今天的三条", more: ["parts": .array([Model.mark(99, "没有的字", 99, "没有的字")])]),
            Pick("一只纸船停在窗台上，水彩，暖色调"), Pick(Self.film, kind: "video", category: "剧情", more: ["uses": Model.numbers(3, 2, 1, 4, 9)]),
        ], of: text)
        #expect(answer.found.count == 3 && answer.missed == 1)
        #expect(answer.found.map { $0.uses?.count ?? 0 } == [0, 0, 2])
        #expect(PromptFinding.steps(answer.found) == [[], [], [1, 0]], "照它说的先后")
        let sequel = try Self.read([Pick("一只纸船漂在木桌上，水彩，[颜色]色调", kind: "video"),
                                    Pick(Self.film, kind: "video", category: "剧情", more: ["uses": Model.numbers(1)])], of: text)
        #expect(sequel.found.map(\.uses) == [nil, nil])
    }

    @Test("题目、那句说明里汉字和字母、数字之间空一格；本来就空着的、隔着标点的不动，圈出来的字一个不改") func spaced() throws {
        let words = "帮我把README翻成3种文字", text = try Self.text(words)
        let one = try #require(try Self.read([
            Pick(words, kind: "text", category: "写作", title: "把README翻成3种文字", more: ["line": .string("把 README（含图注）翻成中文、English和日文，共3份")]),
        ], of: text).found.first)
        #expect([one.title, one.line, one.text] == ["把 README 翻成 3 种文字", "把 README（含图注）翻成中文、English 和日文，共 3 份。", words])
    }

    @Test("模型的版本号照原文：报错了改回来，丢了点的不算错；写了几个都能用的当没写明") func versions() throws {
        let text = try Self.text("用 GPT Image 2.5 画的，动起来用 seedance25，换成 Kling 3 / Veo 3.1 也行\n一只纸船漂在木桌上，水彩")
        func model(_ name: String, _ said: String) throws -> String? {
            try Self.read([Pick("一只纸船漂在木桌上，水彩", more: ["model": .string(name), "said": .string(said)])], of: text).found.first?.model
        }
        #expect(try model("GPT Image 2", "GPT Image 2.5") == "GPT Image 2.5")
        #expect(try model("Seedance 2.5", "seedance25") == "Seedance 2.5")
        #expect(try model("Kling 3 / Veo 3.1", "Kling 3 / Veo 3.1") == nil)
        #expect(try model("Veo 3.1", "Kling 3 / Veo 3.1") == "Veo 3.1", "照抄的字里有两个数字，分不出是哪个，不动")
        #expect(try model("GPT Image 2", "gpt 生图") == nil, "照抄的字找不着，原文里的 2.5 又是另一版")
        #expect(try model("GPT Image 2.5", "") == "GPT Image 2.5")
    }

    @Test("一条都没有的写着为什么；回的不是那个对象，整份不用；再问那回只报了改过的几条，上一回对上的补回来") func none() throws {
        let text = try Self.text()
        #expect(try Self.read(Model.json(["prompts": .array([]), "none": .string("只讲了思路")]), of: text) == .init(none: "只讲了思路"))
        #expect(throws: PromptAnswer.Unfit.self) { try Self.read("这里面有三条提示词。", of: text) }
        #expect(throws: PromptAnswer.Unfit.self) { try Self.read("{\"answer\": 1}", of: text) }
        let first = try Self.read([Pick("一只纸船漂在木桌上，水彩，[颜色]色调"), Pick("一只纸船停在窗台上，水彩，暖色调")], of: text)
        let second = try Self.read([Pick("一只纸船漂在木桌上，水彩，[颜色]色调", title: "改过的题目")], of: text)
        #expect(second.filled(from: first).found.map(\.title) == ["改过的题目", "编的一条"])
        var worse = second
        worse.missed = 2
        #expect(worse.filled(from: first).missed == 1, "再问时抄错了一条、上一回是对的：补回来了就不算没对上")
    }

    @Test("说明书里写着分类、行号怎么报；长的说清是哪一块；再问那一回带上哪里不对") func asks() throws {
        let text = try Self.text()
        let messages = PromptAsk.messages(text, 0..<2, head: "来源：X\n作者：编的", categories: Self.categories, complaints: ["第 1 条：没写 title"])
        #expect(messages.count == 3 && messages[0].role == "system" && messages[0].content.contains("\"parts\""))
        #expect(messages[1].content.hasPrefix("来源：X\n作者：编的\n\n# 分类\nimage：插画\nvideo：剧情\nweb：三维\ntext：写作\n\n# 原文（太长，先给前面一块"))
        #expect(messages[1].content.contains("1｜今天的三条") && !messages[1].content.contains("窗台"))
        #expect(messages[2].content.contains("- 第 1 条：没写 title"))
        let whole = PromptAsk.messages(text, text.rows.indices, head: "", categories: Self.categories)
        #expect(whole.count == 2 && whole[1].content.contains("# 原文\n1｜") && !whole[1].content.contains("# 最前面几行"))
        // 后面的几块：最前面几行不带行号，也给它看
        let later = PromptAsk.messages(text, 2..<text.rows.count, head: "", categories: Self.categories)[1].content
        #expect(later.contains("不用圈）\n今天的三条，") && later.contains("seedance2.5\n一只纸船漂在木桌上") && !later.contains("1｜今天的三条"), "\(later)")
        #expect(text.opening(before: 3, characters: 5) == "今天的三条")
    }
}
