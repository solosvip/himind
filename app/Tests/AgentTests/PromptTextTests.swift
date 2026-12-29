import Foundation
import Shared
import Testing
@testable import Agent

/// 给圈提示词的模型看的原文，和照它抄字（提示词第 01 张，PromptText）：各来源的 内容.md 读成一行行，himind 自己加的行不编号，
/// 抄出来的和作者写的一个字不差。内容全是编的。
@Suite struct PromptTextTests {
    typealias T = FakeTweets

    static let prompt = """
        A paper boat drifting across a wooden desk, *soft* light.

        Style: [watercolor], 35mm
        --ar 16:9
        """

    static func read(_ raw: JSONValue, _ source: Source, unwritten: [PromptText.Unwritten] = [], transcripts: Transcripts = .none,
                     seen: [String: String] = [:]) throws -> PromptText {
        let contents = try source.adapter.contents(raw, saved: TestAgent.now, timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        return PromptText(contents, source: source, unwritten: unwritten, transcripts: transcripts, seen: seen)
    }

    /// 照插件发来的收件请求收成一条，再读
    static func collected(_ body: JSONValue, _ source: Source) throws -> PromptText {
        try read(source.adapter.capture(CollectRequest(body: body)).rawData([]), source)
    }

    static func tweets(_ tweets: [JSONValue], transcripts: Transcripts = .none, seen: [String: String] = [:]) throws -> PromptText {
        try read(T.capture(T.collect(root: "100", tweets)).rawData([]), .x, transcripts: transcripts, seen: seen)
    }

    /// 拖进来的一份字
    static func file(_ name: String, _ text: String) throws -> PromptText {
        try read(LocalFileRecord(source: "file", id: "a", file: name, bytes: 1, reading: LocalFileReading(sections: [.init(text: text)])).json(), .file)
    }

    static func shown(_ text: PromptText) -> String { text.shown(text.rows.indices) }

    /// 从第几行的哪几个字抄到第几行的哪几个字；对不上是 nil
    static func copy(_ text: PromptText, _ from: Int, _ start: String, _ to: Int, _ end: String) -> String? {
        guard case .spot(let first) = text.find(start, number: from, edge: .head, in: text.rows.indices),
              case .spot(let last) = text.find(end, number: to, edge: .tail, in: text.rows.indices) else { return nil }
        return text.copy(from: first, to: last)
    }

    @Test("上万行的长文两三秒内读完（防：每一行都把认记号的规则从头建一遍，读一篇的几十秒里整个资料库都在等）") func long() throws {
        let line = "the hush of a harbor, where he holds her hand", words = Array(repeating: line, count: 12_000).joined(separator: "\n")
        let start = ContinuousClock.now, text = try Self.tweets([T.tweet("100", text: words, conversation: "100")])
        #expect(text.rows.count == 12_000)
        let took = start.duration(to: .now)
        #expect(took < .seconds(3), "\(took)")
    }

    @Test("推文串：作者写的一行行编号，himind 加的不编；别人的评论不给，作者自己的给；抄第二条里的那段，空行、星号、方括号都在，前后的话没进来")
    func thread() throws {
        let text = try Self.tweets([
            T.tweet("100", text: "今晚画了一只纸船，提示词在下一条 https://t.co/p100", conversation: "100", media: .photos(1)),
            T.tweet("101", text: "Prompt:\n" + Self.prompt + "\n喜欢就拿去", conversation: "100", replyTo: "100"),
            T.tweet("102", text: "明天再画一只", conversation: "100", replyTo: "101"),
            T.tweet("103", handle: "passer", text: "好看，A paper boat drifting", conversation: "100", replyTo: "100"),
            T.tweet("104", text: "@passer 忘了写参数：--v 7", conversation: "100", replyTo: "103"),
        ])
        #expect(Self.shown(text) == """
            1｜今晚画了一只纸船，提示词在下一条

            〔图 1〕

            〔作者接着发的〕

            〔第 2 条〕

            2｜Prompt:
            3｜A paper boat drifting across a wooden desk, *soft* light.

            4｜Style: [watercolor], 35mm
            5｜--ar 16:9
            6｜喜欢就拿去

            〔第 3 条〕

            7｜明天再画一只

            〔作者自己的评论〕
            8｜忘了写参数：--v 7
            """)
        #expect(text.media == [.init(kind: .image, n: 1, file: .init(url: "https://pbs.twimg.com/media/fake-100-1.jpg?name=orig", path: "图片/1.webp"))])
        #expect(Self.copy(text, 3, "A paper boat", 5, "--ar 16:9") == Self.prompt)
        #expect(Self.copy(text, 3, "drifting", 3, "wooden desk") == "drifting across a wooden desk")
    }

    @Test("引用的那条：引用号去掉，空行照留，记得是谁写的；长文里带网址的字只留字") func quote() throws {
        let quoted = T.tweet("90", handle: "maker", name: "编的画师", text: "A lamp on a snowy hill,\n\nblue hour, film grain")
        let text = try Self.tweets([T.tweet("100", text: "这条太好用了", quote: quoted)])
        #expect(Self.shown(text).contains("〔引用 编的画师（@maker） 的推文〕\n\n2｜A lamp on a snowy hill,\n\n3｜blue hour, film grain"), "\(Self.shown(text))")
        #expect(Self.copy(text, 2, "A lamp", 3, "film grain") == "A lamp on a snowy hill,\n\nblue hour, film grain")
        #expect(text.numbers.map { text.line($0)?.quoted } == [nil, "编的画师（@maker）", "编的画师（@maker）"])
    }

    @Test("长文：代码框里的字原样、缩进也在；整个框圈进来才抄那两行反引号；嵌入的推文、去 X 上看的链接不当字") func article() throws {
        let article = """
            {"article_results": {"result": {"title": "一盆花的三句话", "content_state": {"blocks": [
              {"type": "unstyled", "text": "把下面整段发给它，看这里。", "entityRanges": [{"offset": 10, "length": 2, "key": 0}]},
              {"type": "code-block", "text": "You are a gardener.\\n  * Water the plants\\n\\nKeep it short.", "entityRanges": []},
              {"type": "atomic", "text": " ", "entityRanges": [{"offset": 0, "length": 1, "key": 1}]},
              {"type": "unstyled", "text": "就这样。", "entityRanges": []}
            ], "entityMap": [
              {"key": "0", "value": {"type": "LINK", "data": {"url": "https://example.com/link"}}},
              {"key": "1", "value": {"type": "TWEET", "data": {"tweetId": "42"}}}
            ]}}}}
            """
        let text = try Self.tweets([T.tweet("100", text: "https://t.co/art").setting(["article"], try JSONValue.parse(Data(article.utf8)))])
        #expect(Self.shown(text) == """
            1｜# 一盆花的三句话

            2｜把下面整段发给它，看这里。

            ```
            3｜You are a gardener.
            4｜  * Water the plants

            5｜Keep it short.
            ```

            〔嵌入的推文〕

            6｜就这样。
            """)
        #expect(Self.copy(text, 3, "You are a", 5, "it short.") == "You are a gardener.\n  * Water the plants\n\nKeep it short.")
        #expect(Self.copy(text, 2, "把下面", 6, "就这样。") == """
            把下面整段发给它，看这里。

            ```
            You are a gardener.
              * Water the plants

            Keep it short.
            ```

            就这样。
            """)
    }

    @Test("别的来源（公众号、小红书、Reddit）：排版的加粗、小标题、链接去掉，作者自己打的星号、波浪号、方括号还原；代码框里照原样") func marked() throws {
        let body = """
            <h2>画法</h2><p><strong>Prompt：</strong>A tiny *glass* house, [city] at dusk, 3~5 lamps</p>\
            <pre><code>first line\n  second **line**</code></pre><p>参数看<a href="https://example.com/more_a_b">这里</a>，网址 https://example.com/x_y_z</p>
            """
        let text = try Self.collected(FakeWechat.collect(raw: FakeWechat.article(title: "编的*标题*", page: FakeWechat.page(body: body))), .wechat)
        #expect(Self.shown(text) == """
            1｜编的*标题*

            2｜画法

            3｜Prompt：A tiny *glass* house, [city] at dusk, 3~5 lamps

            ```
            4｜first line
            5｜  second **line**
            ```

            6｜参数看这里，网址 https://example.com/x_y_z
            """)
        #expect(Self.copy(text, 3, "A tiny", 3, "3~5 lamps") == "A tiny *glass* house, [city] at dusk, 3~5 lamps")

        let note = try Self.collected(FakeXhs.collect(), .xhs)
        #expect(Self.shown(note).contains("｜第二行 *不是加粗*"), "\(Self.shown(note))")
        #expect(Self.shown(note).contains("〔作者自己的评论〕") && Self.shown(note).contains("｜青岛的，傍晚去") && !Self.shown(note).contains("在哪个海边"))

        let post = try Self.collected(FakeReddit.collect(), .reddit)
        #expect(Self.shown(post).contains("｜Small models are fine for notes, see my notes."), "\(Self.shown(post))")
        #expect(Self.shown(post).contains("｜# not a heading") && Self.shown(post).contains("｜run --small"))
        #expect(Self.shown(post).contains("｜The tiny one.") && !Self.shown(post).contains("Which one do you use"))
    }

    @Test("拖进来的 MD：记号一个不动，整段都带着引用号的抄的时候去掉、夹着一两行的留着；里面自己写的图片地址不当图") func markdown() throws {
        let text = try Self.file("写作.md", "# 怎么用\n\n> 你是一位编辑。\n>\n> **只改**错字。\n\n第一步：\n> 贴上原文\n\n![示意](https://example.com/a.png)")
        #expect(Self.shown(text) == """
            〔文件：写作〕

            1｜# 怎么用

            2｜> 你是一位编辑。

            3｜> **只改**错字。

            4｜第一步：
            5｜> 贴上原文

            6｜![示意](https://example.com/a.png)
            """)
        #expect(Self.copy(text, 2, "> 你是", 3, "错字。") == "你是一位编辑。\n\n**只改**错字。")
        #expect(Self.copy(text, 2, "你是一位", 3, "错字。") == "你是一位编辑。\n\n**只改**错字。")
        #expect(Self.copy(text, 4, "第一步", 5, "原文") == "第一步：\n> 贴上原文")
        #expect(text.media.isEmpty)
    }

    @Test("图里认出来的字、视频里说的话接在它下面，抄正文时跳过、只空一行；只圈图里的字也抄得出来；视频和它的封面算一段") func pictures() throws {
        let photo = "https://pbs.twimg.com/media/fake-100-1.jpg?name=orig"
        let video = ListFixtures.video(poster: "https://example.com/p.jpg", variants: [("https://example.com/v.mp4", 900)])
        let root = T.tweet("100", text: "第一段画面", conversation: "100", media: .photos(1))
        let next = ListFixtures.tweet("101", media: [video]).setting(["legacy", "full_text"], .string("第二段画面"))
            .setting(["legacy", "conversation_id_str"], .string("100")).setting(["legacy", "in_reply_to_status_id_str"], .string("100"))
        let said = Transcripts(byVideo: ["https://example.com/v.mp4": [.init(start: 0, end: 2, text: "纸船漂过来了")]])
        let text = try Self.tweets([root, next], transcripts: said, seen: [photo: "A paper boat\n\nsoft light"])
        #expect(Self.shown(text) == """
            1｜第一段画面

            〔图 1〕图里的字：
            2｜A paper boat

            3｜soft light
            〔图 1 完〕

            〔作者接着发的〕

            〔第 2 条〕

            4｜第二段画面

            〔视频 1〕
            〔视频 1 里说的话〕
            5｜纸船漂过来了
            〔视频 1 完〕
            """)
        #expect(Self.copy(text, 1, "第一段", 4, "第二段画面") == "第一段画面\n\n第二段画面")
        #expect(Self.copy(text, 2, "A paper", 3, "soft light") == "A paper boat\n\nsoft light")
        #expect(text.numbers.map { text.line($0)?.origin } == [.written, .picture(1), .picture(1), .written, .video(1)])
        #expect(text.media.last == .init(kind: .video, n: 1, file: .init(url: "https://example.com/v.mp4", path: "视频/3.mp4"),
                                         cover: .init(url: "https://example.com/p.jpg", path: "图片/2.webp")))
        // 平台没给片子的，只有封面也算一段；正文里没写到的（公众号的视频、拖进来的图）接在最后
        let cover = try Self.tweets([T.tweet("100", media: .video)])
        #expect(cover.media == [.init(kind: .video, n: 1, cover: .init(url: "https://pbs.twimg.com/ext_tw_video_thumb/fake-100.jpg", path: "图片/1.webp"))])
        let own = PromptText(Contents(text: "---\n来源: 电脑上的文件\n文件: \"海报.png\"\n---\n\n# 海报\n\n[海报.png](<海报.png>)\n", files: []), source: .image,
                             unwritten: [(.image, .init(url: "himind-local:a", path: "海报.png"))], transcripts: .none, seen: ["himind-local:a": "一盏台灯"])
        #expect(Self.shown(own) == "〔文件：海报〕\n\n〔图 1〕图里的字：\n1｜一盏台灯\n〔图 1 完〕", "\(Self.shown(own))")
    }

    @Test("找那几个字：照它报的那一行；一行里两处的分不出来；行号报错了、全文只有一处的认；标点写成半角、把两行连着抄的也认") func finds() throws {
        let text = try Self.file("找.md", "一盏台灯，暖光。\n一盏台灯，暖光。冷光也行，暖光。\n只有这里有纸船\n一盏台灯照着纸船")
        let all = text.rows.indices
        func at(_ words: String, _ number: Int, _ edge: PromptText.Edge = .head) -> PromptText.Found { text.find(words, number: number, edge: edge, in: all) }
        let rows = text.numbers
        #expect(at("一盏台灯", 1) == .spot(.init(row: rows[0], at: 0)) && at("一盏台灯", 2) == .spot(.init(row: rows[1], at: 0)))
        #expect(at("暖光", 2) == .many(2), "防：两处里随便挑一处，圈短了一截")
        #expect(at("暖光。", 2, .tail) == .spot(.init(row: rows[1], at: 16)), "有两处，末尾那处正在行尾：就是它")
        #expect(at("只有这里", 1) == .spot(.init(row: rows[2], at: 0)), "行号差了，全文只有这一处")
        #expect(at("一盏台灯", 3) == .none, "防：行号不对、又到处都有，随便认一处")
        #expect(at("一盏台灯,暖光.", 1) == .spot(.init(row: rows[0], at: 0)))
        #expect(at("只有这里有纸船\n一盏台灯照着", 3) == .spot(.init(row: rows[2], at: 0)))
        #expect(at("", 3, .tail) == .spot(.init(row: rows[2], at: 7)), "没抄字：到这一行的末尾")
        #expect(at("没有的字", 1) == .none && at("没有的字", 99) == .none)
    }

    @Test("太长的一块块给：按字数切在行上，往回带一截；一行就超了的也自己一块") func blocks() throws {
        let text = try Self.file("长.md", (1...40).map { "第\($0)行" + String(repeating: "长", count: 95) }.joined(separator: "\n"))
        let first = text.block(from: 0, limit: 1000)
        #expect(first.upperBound < text.rows.count && Self.shownCount(text, first) <= 1000)
        let back = text.back(from: first.upperBound, characters: 200)
        #expect(back < first.upperBound && back >= first.upperBound - 3)
        #expect(text.block(from: first.upperBound, limit: 1).count == 1)
        #expect(text.block(from: back, limit: 100_000).upperBound == text.rows.count)
    }

    private static func shownCount(_ text: PromptText, _ range: Range<Int>) -> Int { range.compactMap { text.line($0)?.text.count }.reduce(0, +) }
}
