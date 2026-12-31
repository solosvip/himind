import Foundation
import Shared
import Testing
@testable import Agent

/// 其他 AI 找提示词、读一条（提示词第 09 张）：照它们那样往 /mcp 发，搜到的单独一组，读到的原文和窗口里复制的一字不差；
/// 不给看的、在废纸篓里的一处都漏不出来。内容全是编的。
@Suite struct PromptReadingTests {
    typealias G = PromptGatherTests
    typealias T = FakeTweets
    typealias Open = MCPReaderTests.Open
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    static func start(_ model: Model) async throws -> Open {
        let secrets = MemorySecrets()
        let agent = try await TestAgent.start(downloadMedia: false, localAskers: { id, _ in id == "fake" ? model : nil }, programSecrets: secrets)
        try await G.use(agent, "fake")
        let readers = ModelSharing(library: agent.agent.library, secrets: secrets, list: .readers)
        let key = try await readers.add(name: "himind").key
        try await readers.turn(true)
        return .init(agent: agent, readers: readers, key: key)
    }

    /// 存一条、整理好，回收藏的编号
    @discardableResult
    static func gather(_ open: Open, _ id: String, _ text: String) async throws -> Int64 {
        let item = try await G.save(open.agent, [T.tweet(id, text: text)])
        try await G.gather(open.agent, item)
        return item
    }

    static func search(_ open: Open, _ query: String, _ more: [String: JSONValue] = [:]) async throws -> String {
        try await open.use("search", ["query": .string(query)].merging(more) { $1 }).text
    }

    /// 「## 提示词」那一组里列着哪几条
    static func listed(_ text: String) -> [String] {
        let groups = text.components(separatedBy: "\n## ").map { $0.hasPrefix("## ") ? String($0.dropFirst(3)) : $0 }
        guard let group = groups.first(where: { $0.hasPrefix("提示词") }) else { return [] }
        return group.matches(of: /编号 (p\d+)/).map { String($0.1) }
    }

    private static let lamp = "A paper lamp drifting narrowly past the pier, foggy dawn, film grain --ar 3:2"
    private static let rain = "雨夜，镜头跟着一把红伞走过长街\n0-5秒：伞从左边进来\n5-10秒：停在路灯下"
    private static let editor = "你是一位耐心的编辑。\n\n把下面的稿子念一遍，只改错字。\n\n稿子：【粘贴稿子】"

    private static let model = Model(
        Pick(lamp, category: "插画", title: "雾里的纸灯", more: ["model": .string("GPT Image"), "slots": Model.words("paper lamp", "foggy dawn")]),
        Pick(rain, kind: "video", title: "雨夜红伞"),
        Pick(editor, kind: "text", category: "写作", title: "只改错字的编辑", more: ["line": .string("替你念一遍稿子，只改错字。"), "slots": Model.words("【粘贴稿子】")]))

    // MARK: - 找

    @Test("写的那句话拆得对：说了哪一类只要哪一类，「提示词」自己不算词，词头词尾的标点不算；没提到的不当成在找提示词")
    func queries() {
        let asked: [(String, [String], [PromptAPI.Kind], Bool)] = [
            ("提示词", [], [], true), ("图片提示词 赛博朋克 城市", ["赛博朋克", "城市"], [.image], true), ("海报的提示词", ["海报"], [], true),
            ("产品海报的图片提示词", ["产品海报"], [.image], true), ("Seedance 视频提示词：雨夜", ["seedance", "雨夜"], [.video], true),
            ("Image Prompts for a poster", ["for", "a", "poster"], [.image], true), ("prompting guide", ["prompting", "guide"], [], false),
            ("咖啡喝起来太酸", ["咖啡喝起来太酸"], [], false), ("用Excel排班的提示词", ["用", "excel", "排班"], [], true),
        ]
        for (query, words, kinds, asks) in asked {
            let one = PromptQuery(query)
            #expect(one.words == words && one.kinds == kinds && one.asks == asks, "「\(query)」：\(one)")
        }
    }

    @Test("搜：单独一组，一条一行写着哪类、分类、模型和编号；每个词都要有，英文从词头对起；说了哪一类只列哪一类；光说「提示词」列最新的；指定平台、日子照提示词的来")
    func searches() async throws {
        let open = try await Self.start(Self.model)
        defer { open.agent.stop() }
        try await Self.gather(open, "100", "用 GPT Image 画的：\n\(Self.lamp)")
        try await Self.gather(open, "200", Self.rain)
        try await Self.gather(open, "300", Self.editor)

        let lamp = try await Self.search(open, "paper lamp")
        #expect(lamp.contains("""
            ## 提示词

            - 雾里的纸灯（图片 · 插画 · GPT Image）：\(Self.lamp)　编号 p1
            """), "\(lamp)")
        #expect(lamp.contains("## 收藏") && lamp.contains("编号 x/100"), "收藏照旧另列一组")
        let editor = try await Self.search(open, "编辑 错字")
        #expect(editor.contains("- 只改错字的编辑（文字 · 写作）：替你念一遍稿子，只改错字。　编号 p3"), "\(editor)")

        #expect(Self.listed(try await Self.search(open, "提示词")) == ["p3", "p2", "p1"])
        #expect(Self.listed(try await Self.search(open, "视频提示词")) == ["p2"])
        #expect(Self.listed(try await Self.search(open, "图片提示词 GPT")) == ["p1"], "模型的名字也对")
        #expect(Self.listed(try await Self.search(open, "插画的提示词")) == ["p1"], "分类的名字也对")
        #expect(Self.listed(try await Self.search(open, "图片提示词 红伞")).isEmpty, "有这个词，可是视频的")
        let library = open.agent.agent.library
        for (word, hit) in [("arrow", 0), ("narrow", 1), ("ROW", 0), ("GPT", 1), ("红伞", 1)] {
            #expect(try await library.promptsForReader(.init(word), beside: []).exact == hit, "\(word)")
        }
        #expect(Self.listed(try await Self.search(open, "提示词", ["source": .string("公众号")])).isEmpty)
        let day: [String: JSONValue] = ["source": .string("X"), "from": .string("2026-11-10"), "to": .string("2026-11-10")]
        #expect(Self.listed(try await Self.search(open, "提示词", day)).count == 3)
        #expect(Self.listed(try await Self.search(open, "提示词", ["to": .string("2026-11-09")])).isEmpty)
        #expect(Self.listed(try await open.use("search", ["from": .string("2026-11-10")]).text).isEmpty, "没说找什么，只翻某几天存的收藏")
    }

    @Test("对得上的多：先列名字、分类里就有的，再是原文里才有的，各自新的在前；列不下的说一共几条")
    func many() async throws {
        let texts = (0..<10).map { "第\($0)张：木桌上一只纸船，侧面打光，留出右边" }
        let open = try await Self.start(Model { _, _ in
            .picks(texts.enumerated().map { Pick($1, title: $0 == 4 ? "纸船的特写" : "编的第\($0)张") })
        })
        defer { open.agent.stop() }
        try await Self.gather(open, "100", texts.joined(separator: "\n\n"))
        let found = try await Self.search(open, "纸船 提示词")
        #expect(Self.listed(found) == ["p5", "p1", "p2", "p3", "p4", "p6", "p7", "p8"], "\(found)")
        #expect(found.contains("一共 10 条，先列 8 条。"))
        #expect(Self.listed(try await Self.search(open, "第4张")) == ["p5"], "全列得下就不说几条")
        #expect(try await !Self.search(open, "第4张").contains("一共"))
    }

    @Test("一句话找，没有一条每个词都有：从按意思搜到的几条收藏里拿，挨着搜到那一段的在前，一条收藏最多三条；没说找提示词的，只拿挨着的；有对得上的，不拿不相干的凑数")
    func beside() async throws {
        let texts = (0..<5).map { "第\($0)张，\(["咖啡馆", "书店", "花店", "渔港", "雪山"][$0])的清晨，一束光从左边斜着照进来，留出上面的空" }
        let intro = "这五张都是给明信片画的，照着换地名就行。", open = try await Self.start(Model { _, _ in .picks(texts.map { Pick($0) }) })
        defer { open.agent.stop() }
        let item = try await Self.gather(open, "100", ([intro] + texts).joined(separator: "\n\n")), library = open.agent.agent.library
        func ids(_ query: String, _ passage: String?) async throws -> [Int64] {
            try await library.promptsForReader(.init(query), beside: [(item, passage)]).hits.map(\.prompt.id)
        }
        #expect(try await ids("做一张旅行明信片的提示词", intro) == [1, 2, 3], "搜到的是介绍它们的那一段")
        #expect(try await ids("做一张旅行明信片", intro).isEmpty, "没说找提示词")
        #expect(try await ids("捕鱼的地方天刚亮", "…" + texts[3].dropFirst(2) + "\n\n" + texts[4].prefix(30) + "…") == [4, 5])
        #expect(try await ids("捕鱼的地方天刚亮的提示词", texts[3]) == [4, 1, 2])
        #expect(try await ids("渔港 提示词", texts[1]) == [4, 2], "对得上的在前")
        #expect(try await ids("渔港 提示词", intro) == [4])
        #expect(try await ids("捕鱼的地方天刚亮的视频提示词", texts[3]).isEmpty, "只要视频的")
        let near = ReaderPages.prompts(try await library.promptsForReader(.init("旅行明信片的提示词"), beside: [(item, intro)]))
        #expect(near?.contains("没有直接对得上的") == true, "\(near ?? "")")
    }

    // MARK: - 读

    @Test("读一条：原文一字不差，自己带着代码框的也不散；写着哪类、谁发的、要换哪几处、要配几张图；收藏还在的给收藏的编号，不说在电脑上哪里")
    func reads() async throws {
        let text = "你是一位园丁。\n\n```\n今天的天气：[天气]\n  土：干\n```\n\n先看土。\n再浇水，[天气]不好就不浇"
        let open = try await Self.start(Model(Pick(text, kind: "text", category: "写作", title: "替你安排浇水", more: [
            "line": .string("看天气决定浇不浇水。"), "slots": Model.words("[天气]"), "refs": .int(2),
        ])))
        defer { open.agent.stop() }
        let item = try await Self.gather(open, "100", text), one = try #require(try await G.list(open.agent).first)
        #expect(one.text == text, "检查自己的准备")
        let page = try await open.use("read", ["id": .string("p\(one.id)")])
        #expect(!page.failed && page.text.hasPrefix("# 替你安排浇水\n\n文字 · 写作"), "\(page.text)")
        #expect(page.text.contains("## 原文\n\n````\n\(text)\n````"), "防：原文里的框把后面的截断：\(page.text)")
        #expect(page.text.contains("看天气决定浇不浇水。") && page.text.contains("https://x.com/") && page.text.contains("编号 x/100"))
        #expect(page.text.contains("留给人换的几处：「[天气]」\n"), "一样的只写一回：\(page.text)")
        #expect(page.text.contains("要另配 2 张参考图"))
        #expect(!page.text.contains(open.agent.library.path) && !page.text.contains(one.folder))

        _ = try await G.post(open.agent, TrashAPI.trash, #"{"ids": [\#(item)], "trashed": true}"#)
        let left = try await open.use("read", ["id": .string("p\(one.id)")])
        #expect(!left.failed && left.text.contains(text) && !left.text.contains("编号 x/100"), "收藏放进废纸篓，提示词自己一份还在；读不到的收藏不给编号")
        try open.agent.sql("UPDATE prompts SET url = 'himind-local:ab12'")
        let own = try await open.use("read", ["id": .string("p\(one.id)")])
        #expect(own.text.contains(" · 自己存的文件\n") && !own.text.contains("himind-local"), "自己存的图没有网址，不写内部的编号：\(own.text)")
        for wrong in ["p99", "p", "p1x"] { #expect(try await open.use("read", ["id": .string(wrong)]).failed, "\(wrong)") }
    }

    @Test("标了不给其他 AI 看的、在废纸篓里的提示词：搜不到、读不到；收藏彻底删了照样挡；给看了、放回来就都回来")
    func shut() async throws {
        let open = try await Self.start(Self.model)
        defer { open.agent.stop() }
        let first = try await Self.gather(open, "100", "拿去用：\n\(Self.lamp)"), second = try await Self.gather(open, "200", "也拿去：\n\(Self.rain)")
        func seen() async throws -> [String] {
            var found = Self.listed(try await Self.search(open, "提示词"))
            for query in ["纸灯 提示词", "paper lamp", "红伞", "雾里的纸灯"] { found += Self.listed(try await Self.search(open, query)) }
            for id in ["p1", "p2"] where try await !open.use("read", ["id": .string(id)]).failed { found.append("读 \(id)") }
            return Array(Set(found)).sorted()
        }
        let all = ["p1", "p2", "读 p1", "读 p2"], rest = ["p2", "读 p2"]
        #expect(try await seen() == all)
        func withhold(_ on: Bool) async throws { _ = try await G.post(open.agent, MarkAPI.mark, #"{"ids": [\#(first)], "withheld": \#(on)}"#) }
        try await withhold(true)
        #expect(try await seen() == rest)
        try await withhold(false)
        #expect(try await seen() == all)
        try await withhold(true)
        try await G.purge(open.agent, first)
        #expect(try await seen() == rest, "防：收藏删了，提示词反倒看得到了")

        func bin(_ on: Bool) async throws { _ = try await G.post(open.agent, PromptAPI.trash, #"{"ids": [2], "trashed": \#(on)}"#) }
        try await bin(true)
        #expect(try await seen().isEmpty)
        try await bin(false)
        #expect(try await seen() == rest)
        #expect(second > 0)
    }
}
