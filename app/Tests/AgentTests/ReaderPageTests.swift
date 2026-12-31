import Foundation
import Shared
import Testing
@testable import Agent

// 其他 AI 来问（知识库第 37 张）：拿名字打开一页、问话里写着名字就先给那一页、旧说法写明换成了什么、从收藏里翻到的补一句。
// 走真的后台、假的模型，内容全是编的。
@Suite struct ReaderPageTests {
    typealias S = StudyTests
    typealias Rows = KnowledgeRowsTests

    static let beside = "## 还有这几条收藏提到它，没进这一页", gone = "## 问到的这一句，现在不算数了"

    private static func use(_ agent: TestAgent, _ tool: ReaderTools.Tool, _ asked: [String: JSONValue]) async -> ToolReply {
        let all = agent.agent, search = SemanticSearch(library: all.library, setup: all.semantic, hold: .zero)
        return await ReaderTools(library: all.library, search: search, finder: all.knowledgeFinder).run(tool, .object(asked))
    }

    private static func read(_ agent: TestAgent, _ id: String, from: Int = 0) async -> ToolReply {
        await use(agent, .read, ["id": .string(id), "from": .int(Int64(from))])
    }

    private static func search(_ agent: TestAgent, _ query: String, _ more: [String: JSONValue] = [:]) async -> String {
        await use(agent, .search, more.merging(["query": .string(query)]) { $1 }).text
    }

    /// 从这个标题起，到下一个标题以前
    private static func section(_ text: String, _ head: String) -> String {
        (text.components(separatedBy: head).dropFirst().first ?? "").components(separatedBy: "\n## ")[0]
    }

    // MARK: - 打开一页

    @Test("名字、别的叫法都打得开同一页：现在算数的在前；刚存进来还没读的、写着它名字的列在「没进这一页」，写进去过的、没提到的、不给看的、扔掉的不列")
    func opens() async throws {
        let run = try await S.start()
        defer { run.agent.stop() }
        run.clock.advance(hours: 1)
        try await Rows.keep(run, "101", [S.warm, S.finer, S.paper])
        try await S.turn(run, false)
        try await S.keep(run, "102", ["手冲的壶嘴越细越好控水"], by: SettlerTests.mu)
        try await S.keep(run, "103", ["雨伞晾干了再收"])
        try await S.keep(run, "104", ["Pour over 之前先温杯"])

        let page = try await Rows.page(run), text = await Self.read(run.agent, "pour over").text
        #expect(text.hasPrefix("# 手冲咖啡\n\n编号 \(page.id) · 一共 3 条说法\n\n咖啡\n\n也叫：手冲、pour over\n\n"), "\(text)")
        for name in ["手冲咖啡", "手 冲", "POUR OVER", page.id] { #expect(await Self.read(run.agent, name).text == text, "\(name)") }
        let heads = text.split(separator: "\n").filter { $0.hasPrefix("## ") }.map(String.init)
        #expect(heads == ["## 水温", "## 粗细", "## 滤纸", Self.beside, "## 每句说法凭什么", "## 时间线"], "\(heads)")
        let left = Self.section(text, Self.beside)
        #expect(left == "\n\n- Pour over 之前先温杯。　小林 · 存于 2026-11-10　编号 x/104\n- 手冲的壶嘴越细越好控水。　阿木 · 存于 2026-11-10　编号 x/102\n", "新存的在前：\(left)")

        for (id, change) in [("x/102", "withheld"), ("x/104", "trashed")] {
            let item = try #require(try await run.library.extractItem(id))
            _ = change == "withheld" ? try await run.library.mark(.init(ids: [item], withheld: true)).value.changed
                : try await run.library.trash(.init(ids: [item], trashed: true)).value.changed
        }
        #expect(await !Self.read(run.agent, "手冲").text.contains(Self.beside))
        for wrong in ["没有这一页", "nginx", "n12345"] {
            let said = await Self.read(run.agent, wrong)
            #expect(said.failed && said.text.contains("不认识「\(wrong)」"), "\(said.text)")
        }
    }

    @Test("只有不给其他 AI 看的那条这么叫过它：拿那个叫法打不开，问话里写着也认不出，页上不列") func secretName() async throws {
        let run = try await S.start()
        defer { run.agent.stop() }
        run.clock.advance(hours: 1)
        try await Rows.keep(run, "101", [S.warm])
        try await Rows.keep(run, "102", [S.finer, .init(says: "手冲又快又省")])
        #expect(await !Self.read(run.agent, "手冲").failed)
        let item = try #require(try await run.library.extractItem("x/101"))
        _ = try await run.library.mark(.init(ids: [item], withheld: true))
        #expect(await Self.read(run.agent, "手冲").failed)
        let text = await Self.read(run.agent, "手冲咖啡").text
        #expect(!text.contains("也叫：手冲") && !text.contains("92 度"), "\(text)")
        #expect(await !Self.search(run.agent, "手冲磨多细").hasPrefix("# 手冲咖啡"))
    }

    @Test("自己存的文件没有网址：凭什么那几行、搜到的，写它叫什么，不写内部的编号；有网址的照写网址") func ownFile() async throws {
        let run = try await S.start()
        defer { run.agent.stop() }
        run.clock.advance(hours: 1)
        try await Rows.keep(run, "101", [S.warm])
        try await Rows.keep(run, "102", [S.finer])
        try run.agent.sql("UPDATE items SET url = 'himind-local:ab12', lead = '冲煮笔记' WHERE source_id = '101'")
        let proof = Self.section(await Self.read(run.agent, "手冲咖啡").text, "## 每句说法凭什么")
        #expect(proof.contains(" · 自己存的文件《冲煮笔记》　编号 x/101") && proof.contains("/status/102　编号 x/102"), "\(proof)")
        let found = await Self.search(run.agent, S.warm.says)
        #expect(!proof.contains("himind-local") && !found.contains("himind-local"), "\(found)")
        #expect(ReaderPages.origin("himind-local:ab12", "冲煮笔记") == "自己存的文件《冲煮笔记》")
    }

    @Test("一页一次给不完：断在一行的末尾，写着一共几条、给到第几条、从哪接着读；接起来一个字不少；问话里写着它的名字，只先给开头一截，接得上")
    func long() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let facts = (1...160).map { S.Fact(says: "手冲笔记里的第\($0)号豆子：" + String(repeating: "慢慢冲，", count: 14) + "完") }
        try await S.write(agent.agent.library, "9700", facts)
        var whole = "", from = 0, given: [Int] = []
        for _ in 0..<9 {
            let part = await Self.read(agent, "手冲咖啡", from: from).text
            guard let note = part.firstMatch(of: /\n\n（一共 160 条说法，到这里给了 (\d+) 条；还有 \d+ 个字，from 写 (\d+) 接着读）$/) else {
                whole += part
                break
            }
            let text = String(part[..<note.range.lowerBound])
            #expect(text.hasSuffix("\n"), "断在一行中间：\(text.suffix(40))")
            whole += text
            given.append(Int(note.1) ?? 0)
            from = Int(note.2) ?? 0
        }
        #expect(given.first.map { (60...130).contains($0) } == true && given.sorted() == given && given.last == 160, "\(given)")
        #expect(facts.allSatisfy { whole.contains("，说法 ") && whole.contains($0.says) } && whole.hasPrefix("# 手冲咖啡\n"))

        let found = await Self.search(agent, "手冲咖啡 豆子")
        let more = try #require(found.firstMatch(of: /\n\n（这一页还有 (\d+) 个字：read 的 id 写 (n\w+)、from 写 (\d+) 接着读）/), "\(found.prefix(400))")
        let front = String(found[..<more.range.lowerBound]), next = try #require(Int(more.3))
        #expect(front.hasPrefix("# 手冲咖啡\n") && front.count > ReaderTools.glance / 2 && front.count <= ReaderTools.glance)
        #expect(whole.hasPrefix(front) && whole.count - next == Int(more.1), "接着读的地方对得上")
        #expect(whole.dropFirst(front.count).prefix(next - front.count).filter { !$0.isNewline }.isEmpty, "中间没漏字")
    }

    // MARK: - 问一句

    @Test("问话里写着它的名字：那一页排最前，别处搜到的在后，页上写着的不再列一遍；这时收藏没说要几条就只列五条") func pageFirst() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let library = agent.agent.library, id = try await S.write(library, "9700", [S.warm, S.finer, S.paper])
        for number in 1...8 { _ = try await KnowledgeLibraryTests.keep(library, "97\(number + 10)", "手冲咖啡的水温我记到第\(number)杯，今天换了豆子。") }
        let text = await Self.search(agent, "手冲咖啡的水温")
        #expect(text.hasPrefix("# 手冲咖啡\n\n编号 \(id)"), "\(text)")
        let halves = text.components(separatedBy: "\n---\n")
        #expect(halves.count == 2 && halves[0].contains(S.warm.says) && halves[0].contains(Self.beside), "\(text)")
        #expect(!halves[0].contains("## 每句说法凭什么") && !(halves.last ?? "").contains(S.warm.says + "　在主题"), "\(text)")
        func kept(_ text: String) -> Int { text.components(separatedBy: "\n### ").count - 1 }
        #expect(kept(text) == ReaderTools.fewer, "\(kept(text))")
        #expect(kept(await Self.search(agent, "手冲咖啡的水温", ["limit": .int(8)])) == 8)
        #expect(kept(await Self.search(agent, "今天换了豆子")) == 8, "没写着哪一页的名字，照旧")
        let source = await Self.search(agent, "手冲咖啡", ["source": .string("X")])
        #expect(!source.contains("编号 \(id)"), "指定了平台就只找收藏：\(source.prefix(200))")
    }

    @Test("问话里带着旧说法：头一眼就是「这一句不算数了，换成了……」，连着换过两回的写最后那一句；换它的那条不给看的，只说不算数了")
    func struck() async throws {
        let later = S.Fact(says: "我改用 95 度了", text: "手冲水温 95 度最稳", short: "95 度最稳", old: S.hotter.text, how: .changed)
        let run = try await Rows.start(S.facts + [later], [S.warm, S.finer])
        defer { run.agent.stop() }
        try await Rows.keep(run, "102", [S.hotter])
        let first = await Self.search(run.agent, S.warm.says)
        let old = "- 〔已改变，别当成现在的说〕\(S.warm.says)（到 2026-11-09 为止；新的这份说了）　在主题「手冲咖啡」"
        #expect(first.hasPrefix(Self.gone + "\n\n" + old), "\(first)")
        #expect(Self.section(first, Self.gone).contains("\n  换成了：〔单一来源〕\(S.hotter.text)") && first.contains("\n# 手冲咖啡\n"), "\(first)")
        #expect(await !Self.search(run.agent, "手冲咖啡").contains(Self.gone), "只写了名字，没问到哪一句")

        try await Rows.keep(run, "103", [later])
        #expect(Self.section(await Self.search(run.agent, S.warm.says), Self.gone).contains("换成了：〔单一来源〕\(later.text)"))
        let finder = run.agent.agent.knowledgeFinder, found = try await finder.search(S.warm.says, wait: false)
        let struck = try #require(found.claims.first?.struck)
        #expect(struck.state == .changed && struck.now?.text == later.text && struck.over == "x/102", "\(struck)")
        #expect(try await finder.search(S.warm.says, wait: false, plain: true).claims.allSatisfy { $0.struck == nil }, "打着字列的几行里没有不算数的")

        for key in ["x/102", "x/103"] {
            let item = try #require(try await run.library.extractItem(key))
            _ = try await run.library.mark(.init(ids: [item], withheld: true))
        }
        let shut = Self.section(await Self.search(run.agent, S.warm.says), Self.gone)
        #expect(shut.contains("〔已改变，别当成现在的说〕\(S.warm.says)　在主题"), "\(shut)")
        for word in ["94 度", "95 度", "新的这份说了", "换成了"] { #expect(!shut.contains(word), "漏了「\(word)」：\(shut)") }
    }

    // MARK: - 补一句

    private static let note = "做手冲咖啡，壶嘴越细越好控水，我用 3 毫米的。细嘴壶是老周推荐的"
    private static let line: [String: JSONValue] = [
        "page": .string("手冲咖啡"), "item": .string("x/9701"), "text": .string("手冲用 3 毫米的细嘴壶好控水。"), "by": .string("编的助手"),
        "quote": .string("壶嘴越细越好控水，我用3毫米的"),
    ]

    @Test("从收藏里翻到的补一句：原话、数、人、哪一节对不上的都不收；对得上的页上马上有，写着是谁补的，不再算没写进来；撤得掉，用户拿掉过的不再添")
    func adds() async throws {
        let open = try await MCPReaderTests.Open.start()
        defer { open.agent.stop() }
        let library = open.agent.agent.library
        try await library.setReadersMaySave(true)
        let page = try await S.write(library, "9700", [S.warm, S.finer, S.paper])
        _ = try await KnowledgeLibraryTests.keep(library, "9701", Self.note + "。")
        func add(_ change: [String: JSONValue] = [:]) async throws -> (text: String, failed: Bool) {
            try await open.use("add_to_page", Self.line.merging(change) { $1 })
        }
        let before = try await KnowledgeTreeTests.snapshot(library)
        let wrong: [([String: JSONValue], String)] = [
            (["quote": .string("壶嘴越粗越好")], "找不到这句原话"), (["text": .string("手冲用 5 毫米的细嘴壶")], "没有这几个数：5 毫米"),
            (["who": .string("老王")], "没有提到「老王」"), (["section": .string("器具")], "只能写：水温、粗细、滤纸"), (["page": .string("没有的一页")], "没有叫「没有的一页」"),
            (["item": .string("x/404")], "找不到这条收藏"), (["text": .string(S.warm.says), "item": .string("x/9700"), "quote": .string(S.warm.says)], "已经有这一句"),
            (["text": .string("两行\n的一句")], "不换行"), (["quote": .string(" ")], "quote"), (["by": .string("")], "by"),
        ]
        for (change, why) in wrong {
            let said = try await add(change)
            #expect(said.failed && said.text.contains(why), "\(change)：\(said.text)")
        }
        #expect(try await KnowledgeTreeTests.snapshot(library) == before, "一句都没写")
        let unread = try await open.use("read", ["id": .string("手冲咖啡")]).text
        #expect(Self.section(unread, Self.beside).contains("x/9701"), "\(unread)")

        let done = try await add(["who": .string("老周"), "section": .string("粗细")])
        #expect(!done.failed && done.text.hasPrefix("已补进「手冲咖啡」的「粗细」：手冲用 3 毫米的细嘴壶好控水\n"), "\(done.text)")
        let topic = try await library.knowledgeTopic(page), one = try #require(topic.claims.first { $0.text == "手冲用 3 毫米的细嘴壶好控水" })
        #expect(one.row == true && one.mark == .single && one.why == "仅老周一处来源" && topic.facets.first { $0.id == one.facet }?.name == "粗细", "\(one)")
        #expect(one.supports.map(\.item) == ["x/9701"] && one.supports[0].quotes.map(\.text) == ["壶嘴越细越好控水，我用 3 毫米的"], "原话照原文的：\(one.supports)")
        let text = try await open.use("read", ["id": .string("手冲咖啡")]).text
        #expect(text.contains("〕手冲用 3 毫米的细嘴壶好控水") && !text.contains(Self.beside), "\(text)")
        let told = try #require(try await library.withKnowledge { try $0.recent(offset: 0, limit: 1).rows.first })
        #expect(told.did.map(\.text) == ["编的助手 补了「手冲用 3 毫米的细嘴壶好控水」"] && told.item?.key == "x/9701" && told.canUndo, "\(told)")
        #expect(try await KnowledgeTreeTests.broken(library).isEmpty)
        #expect(try await add().failed, "同一句不添第二遍")

        _ = try await library.withKnowledge { try $0.undo(told.id, at: TestAgent.now).turn.id }
        #expect(try await KnowledgeTreeTests.snapshot(library) == before)
        #expect(try await !add().failed)
        let again = try #require(try await library.knowledgeTopic(page).claims.first { $0.text == one.text })
        _ = try await library.withKnowledge { try $0.change(.init(op: .remove, id: again.id), at: TestAgent.now).reply }
        let last = try await add()
        #expect(last.failed && last.text.contains("以前从页上拿掉过"), "\(last.text)")
    }

    @Test("写成一段段的老页也补得进：那一段一个字不动、不等 AI 重写，补的那句单独一行；给其他 AI 的那一页，没写进正文的几句也各有一行")
    func addsToProse() async throws {
        let (library, spot, _, _) = try await KnowledgeSectionTests.tree()
        let key = try await KnowledgeLibraryTests.keep(library, "9701", Self.note + "。")
        let before = try await library.knowledgeTopic(spot.topic), waits = try await KnowledgeWriteTests.now(library, spot).waits
        let done = try await library.add(.init(page: spot.topic, item: key, text: "细嘴壶好控水", quote: "壶嘴越细越好控水", opinion: true, by: "编的助手"))
        let after = try await library.knowledgeTopic(spot.topic), one = try #require(after.claims.first { $0.text == "细嘴壶好控水" })
        #expect(done.section == StudyDraft.basics && one.row == true && one.mark == .opinion && one.short == "细嘴壶好控水", "\(one)")
        #expect(after.paragraphs.map(\.text) == before.paragraphs.map(\.text))
        #expect(try await KnowledgeWriteTests.now(library, spot).waits == waits)
        let text = ReaderPages.topic(after, timeZone: .gmt).text, body = text.components(separatedBy: "## 每句说法凭什么")[0]
        #expect(after.claims.allSatisfy { claim in body.contains("，说法 \((after.claims.firstIndex { $0.id == claim.id } ?? 0) + 1)〕") }, "\(body)")
    }
}
