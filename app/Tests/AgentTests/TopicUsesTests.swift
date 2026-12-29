import Foundation
import Shared
import Testing
@testable import Agent

// 主题页的「相关资源」（工单 知识库 22）：看完一个主题，页底列着能直接用的模板、工具、选题。内容全是编的。
// 谁和谁像照「概念.json」：说的是同一样是 1，两样里有一样相同是 0.71，正好夹在两条线（0.68、0.75）中间。每处字都得带上其中一样，不然彼此都算一样。
@Suite struct TopicUsesTests {
    typealias F = KnowledgeFindFixtures
    typealias Ready = SemanticSearchTests.Ready

    static let concepts = ["开头": 0, "剪辑": 1, "字幕": 2, "封面": 3]
    static let writing = "d0000000003", ideas = "d0000000004", tools = "d0000000005"

    static func subject(_ word: String, _ name: String) -> F.Subject {
        .init(trunk: "视频", name: name, line: word + "的几个做法", facets: [word + "上篇", word + "下篇"],
              claims: [word + "先给结果", word + "别超过三秒", word + "换个说法再试"], body: word + "一次只改一样。", asks: [])
    }

    static let opening = subject("开头", "短视频开头怎么写"), cutting = subject("剪辑", "剪辑怎么省时间"), cover = subject("封面", "封面怎么选")

    /// 照一个方向拆出一份，回它的号。says 是附带的几句说法；这条收藏还没有就先收下
    @discardableResult
    static func entry(_ library: Library, _ item: String, _ direction: String, _ title: String, _ summary: String = "编的一句摘要",
                      fields: [Knowledge.Field] = [], body: String = "", says: [String] = []) async throws -> String {
        let key = "x/\(item)"
        if try await library.extractItem(key) == nil {
            try await KnowledgeLibraryTests.keep(library, item, says.isEmpty ? "编的第 \(item) 条。" : says.joined(separator: "。"))
        }
        let version = try await library.knowledgeText(of: key).version
        let file = try #require(try await library.knowledgeDirections().directions.first { $0.id == direction })
        let one = Knowledge.Split.Entry(title: title, summary: summary, stake: nil, fields: fields, body: body, media: nil, quotes: [],
                                        claims: says.map { .init(text: $0, kind: .method, from: .author, who: nil, quotes: [$0]) })
        let split = Knowledge.Split(item: key, textVersion: version, direction: direction, directionVersion: file.version, model: "编的模型",
                                    entries: [one], none: nil)
        return try #require(try await library.storeSplit(split).entries.first)
    }

    /// 把等着的几句长到这几个主题的头一面，一句一个主题
    static func grow(_ library: Library, on topics: [String]) async throws {
        let pending = try #require(try await library.knowledgePending(limit: 5).first)
        var steps: [Knowledge.Settle.Step] = []
        for (said, topic) in zip(pending.claims, topics) {
            let facet = try #require(try await library.knowledgeTopic(topic).facets.first?.id)
            steps.append(.init(op: .claim, facet: facet, said: said.id, text: said.text, kind: .method))
        }
        let reply = try await KnowledgeWriteTests.settle(library, steps, entry: pending.entry)
        #expect(reply.refused.isEmpty, "编的几句没长成：\(reply.refused)")
    }

    static func page(_ agent: TestAgent, _ topic: String) async throws -> Knowledge.Topic {
        try TestAgent.decoded(try await agent.get("/v1/knowledge/topic?id=\(topic)"))
    }

    /// 几组各叫什么、列了哪几个
    static func listed(_ page: Knowledge.Topic) -> [String: [String]] {
        Dictionary((page.uses ?? []).map { ($0.direction.name, $0.rows.map(\.id)) }, uniquingKeysWith: +)
    }

    // MARK: - 列哪些

    @Test("有话长在这一页的都列、在前，照页上的先后；别处的够像才列，同一条收藏拆出来的线低一点；从最像往下")
    func lines() {
        let ties: [(String, KnowledgeStore.Useful.Tie)] = [
            ("远一点点", .apart), ("够像", .apart), ("同一条收藏", .beside), ("同一条收藏、差一点", .beside), ("页上第四句", .here(3)), ("页上头一句", .here(0)),
            ("最像", .apart), ("没算好", .beside),
        ]
        let all = ties.map { KnowledgeStore.Useful(entry: $0.0, direction: Self.tools, tie: $0.1) }
        let near: [String: Float] = ["远一点点": 0.749, "够像": 0.75, "同一条收藏": 0.68, "同一条收藏、差一点": 0.679, "页上第四句": 0.1, "最像": 0.9]
        #expect(KnowledgeFinder.picked(all, near).map(\.entry) == ["页上头一句", "页上第四句", "最像", "够像", "同一条收藏"])
        #expect(KnowledgeFinder.picked(all, [:]).map(\.entry) == ["页上头一句", "页上第四句"], "没开语义搜索")
    }

    @Test("主题拿名称和那一句话比：那一句空着时不拿头一个方面凑；只算好一段的先拿那一段；没算好的、换过模型的条目不在里面")
    func gist() throws {
        let folder = TestTemp.root.appending(path: "himind-uses-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let index = try KnowledgeIndex(folder: folder)
        func put(_ kind: KnowledgeIndex.Kind, _ id: String, _ pieces: [(String, [Float]?)]) throws {
            let key = KnowledgeIndex.Key(kind: kind, id: id)
            try index.apply(key, .init(key: key, words: [], pieces: pieces.map { .init(text: $0.0) }))
            let thing = try #require(try index.number(of: key))
            try index.store(pieces.enumerated().compactMap { seq, piece in
                piece.1.map { (piece: .init(thing: thing, seq: Int64(seq), text: piece.0), vector: SemanticIndex.encode($0)) }
            })
        }
        try put(.topic, "两样", [("名称", [1, 0, 0]), ("那一句", [0, 1, 0]), ("头一面", [0, 0, 1])])
        try put(.topic, "空着", [("名称", [1, 0, 0]), ("头一面", [0, 0, 1])])
        try put(.topic, "刚改名", [("新名称", nil), ("那一句", [0, 1, 0])])
        try put(.entry, "甲", [("标题", [1, 0, 0]), ("附带的一句", [0, 0, 1])])
        try put(.entry, "乙", [("标题", [0, 1, 0])])
        try put(.entry, "没算好", [("标题", nil), ("附带的一句", [1, 0, 0])])
        try put(.entry, "旧模型", [("标题", [1, 0])])
        func near(_ topic: String) throws -> [String: Float] {
            try index.likeness(of: topic, facets: ["头一面"], to: ["甲", "乙", "没算好", "旧模型", "没有这份"], dimensions: 3)
                .mapValues { ($0 * 100).rounded() / 100 }
        }
        #expect(try near("两样") == ["甲": 0.71, "乙": 0.71])
        #expect(try near("空着") == ["甲": 1, "乙": 0], "头一面混进来就成了 0.71")
        #expect(try near("刚改名") == ["甲": 0, "乙": 1])
        #expect(try near("没有这个主题") == [:])

        let steps = try index.database.rows("EXPLAIN QUERY PLAN " + KnowledgeIndex.entryHeads(3), ["甲", "乙", "丙"].map(SQLite.Value.text))
        let plan = steps.compactMap { $0.last?.text }
        #expect(plan.allSatisfy { $0.hasPrefix("SEARCH") } && plan.contains { $0.contains("(thing=? AND seq=?)") }, "防：一个条目的几段全读出来：\(plan)")
    }

    @Test("模板、工具、选题各一组，照这个先后；句句有误的、知识点、拿来复制的不列；一样都没有的整节没有；向量后来才算好的，开着的窗口自己多出来")
    func finds() async throws {
        let ready = try await Ready.start(concepts: Self.concepts)
        defer { ready.stop() }
        let agent = ready.agent, library = agent.agent.library, finder = agent.agent.knowledgeFinder
        let ids = try await F.build(library, [Self.opening, Self.cutting, Self.cover])
        // 写作方法说的是字幕，和这一页不像，可是它有一句长在这里
        let template = "你的〔东西〕总是〔那个毛病〕？\n先别换〔最贵的那样〕。"
        let method = try await Self.entry(library, "9501", Self.writing, "字幕先抛一个问题", "字幕写给赶时间的人",
                                          body: "## 写法\n\n1. 先问。\n\n## 模板\n\n```\n\(template)\n```", says: ["开头先抛一个问题"])
        try await Self.grow(library, on: [ids[0]])
        // 这一份开头说得最像，可它在这一页的那句查出来有误
        let wrong = try await Self.entry(library, "9502", Self.writing, "开头放狠话", "开头越狠越好", says: ["开头越狠越多人看"])
        try await Self.grow(library, on: [ids[0]])
        let refuted = try #require(try await library.knowledgeTopic(ids[0]).claims.first { $0.text == "开头越狠越多人看" })
        try await KnowledgeTreeTests.change(library, .init(op: .edit, id: refuted.id, field: "mark", text: "wrong"))

        let maker = try await Self.entry(library, "9503", Self.tools, "开头生成器", "替你写开头第一句", fields: [.init(name: "网址", text: "https://example.com/opener")])
        let both = try await Self.entry(library, "9100", Self.tools, "开头剪辑两用箱", "剪辑时顺手改开头")
        let far = try await Self.entry(library, "9504", Self.tools, "剪辑开头通用站", "开头和剪辑都有")
        let idea = try await Self.entry(library, "9505", Self.ideas, "开头写废的十次", "开头改了十次的记录")
        let cut = try await Self.entry(library, "9506", Self.ideas, "剪辑最费时间的一步", "剪辑卡在找素材")
        let own = Knowledge.Change(op: .create, text: "把开头的话抄下来。", kind: .direction, name: "现成的话", use: .copy)
        let lines = try #require(try await KnowledgeTreeTests.change(library, own).id)
        try await Self.entry(library, "9507", lines, "开头十句", "开头照抄就行", body: "```\n先别划走\n```")
        await KnowledgeFindMeaningTests.filled(finder)

        let page = try await Self.page(agent, ids[0]), groups = try #require(page.uses)
        #expect(groups.map(\.direction.name) == ["写作方法", "工具", "选题"] && groups.map(\.use) == [.read, .open, .pick])
        #expect(Self.listed(page) == ["写作方法": [method], "工具": [maker, both], "选题": [idea]], "\(groups)；有误的 \(wrong)，不够像的 \(far)")
        #expect(groups[0].rows[0].take == .init(text: template) && groups[1].rows[0].take == .init(url: "https://example.com/opener"))
        #expect(groups[1].rows[1].take == nil && groups[2].rows[0].take == nil && groups[2].rows[0].summary == "开头改了十次的记录")
        #expect(Self.listed(try await Self.page(agent, ids[1])) == ["选题": [cut]], "两样都沾的只有七成像，不是同一条收藏拆出来的就不列")
        #expect(try await Self.page(agent, ids[2]).uses == nil)
        let bare = try await agent.get("/v1/knowledge/topic?id=\(ids[2])")
        #expect(!String(decoding: bare.data, as: UTF8.self).contains("\"uses\""), "一个都没有的不写这一栏")

        // 新存的一份，向量还没算：先不列；算好了，窗口自己知道要重取
        let hold = ready.model.appending(path: "先别回.txt")
        try Data().write(to: hold)
        let later = try await Self.entry(library, "9508", Self.tools, "封面拼图器", "封面三张拼一张")
        #expect(try await Self.page(agent, ids[2]).uses == nil)
        let before = await library.changes.next(after: 0, instance: nil, hold: .zero)
        try FileManager.default.removeItem(at: hold)
        await KnowledgeFindMeaningTests.filled(finder)
        let told = await library.changes.next(after: before.seq, instance: before.instance, hold: .zero)
        #expect(told.knowledge?.contains(later) == true, "\(told)")
        #expect(Self.listed(try await Self.page(agent, ids[2])) == ["工具": [later]])

        try await agent.act(.off)
        #expect(Self.listed(try await Self.page(agent, ids[0])) == ["写作方法": [method]], "关了语义搜索，只列有话长在这一页的")
    }

    // MARK: - 移除

    @Test("移除一样：别的主题照旧列；重写这一页、重新拆那条收藏都不回来；撤回就回来；并进别的主题以后也算数；移出知识库的哪页都不列")
    func hides() async throws {
        let library = try KnowledgeLibraryTests.library()
        let ids = try await F.build(library, [Self.opening, Self.cutting])
        func split() async throws -> String {
            try await Self.entry(library, "9501", Self.writing, "先抛一个问题", says: ["开头先抛一个问题", "剪辑先粗后细"])
        }
        let method = try await split()
        try await Self.grow(library, on: ids)
        func shown() async throws -> [Bool] {
            var found: [Bool] = []
            for id in ids {
                let page = try await library.knowledgePage(id, dimensions: nil)
                found.append(page.uses?.flatMap(\.rows).map(\.id) == [method])
            }
            return found
        }
        #expect(try await shown() == [true, true])

        let done = try await KnowledgeTreeTests.change(library, .init(op: .hide, id: method, to: ids[0]))
        #expect(done.topics == [ids[0]])
        #expect(try await shown() == [false, true])
        let first = try #require(try await library.knowledgeTopic(ids[0]).history.first)
        #expect(first.turn == done.turn && first.text == "从「相关资源」移除「先抛一个问题」", "\(first)")

        let facet = try #require(try await library.knowledgeTopic(ids[0]).facets.first?.id)
        try await KnowledgeWriteTests.settle(library, [.init(op: .write, facet: facet, text: "开头重写过一遍。")], entry: method)
        #expect(try await split() == method, "重新拆出来还是同一份（检查自己的准备）")
        #expect(try await shown() == [false, true])

        try await KnowledgeTreeTests.change(library, .init(op: .undo, turn: done.turn))
        #expect(try await shown() == [true, true])
        try await KnowledgeTreeTests.change(library, .init(op: .hide, id: method, to: ids[0]))
        let merged = try await KnowledgeTreeTests.change(library, .init(op: .merge, ids: [ids[0]], into: ids[1]))
        #expect(try await shown() == [false, false], "两个号现在是同一页")
        try await KnowledgeTreeTests.change(library, .init(op: .undo, turn: merged.turn))
        #expect(try await shown() == [false, true])

        try await KnowledgeTreeTests.change(library, .init(op: .remove, id: method))
        #expect(try await shown() == [false, false])
        await #expect(throws: Rejection.self) { try await KnowledgeTreeTests.change(library, .init(op: .hide, id: method, to: ids[1])) }
    }

    // MARK: - 给其他 AI 的

    @Test("其他 AI 读这个主题，拿得到这几样的名字、网址和编号；用户不给看的那条收藏拆出来的不在里面，一样都不剩就没有这一节")
    func readers() async throws {
        let ready = try await Ready.start(concepts: Self.concepts)
        defer { ready.stop() }
        let all = ready.agent.agent, library = all.library
        let topic = try await F.build(library, [Self.opening])[0]
        let maker = try await Self.entry(library, "9503", Self.tools, "开头生成器", "替你写开头第一句", fields: [.init(name: "网址", text: "https://example.com/opener")])
        let idea = try await Self.entry(library, "9505", Self.ideas, "开头写废的十次", "开头改了十次的记录")
        await KnowledgeFindMeaningTests.filled(all.knowledgeFinder)
        let tools = ReaderTools(library: library, search: SemanticSearch(library: library, setup: all.semantic, hold: .zero), finder: all.knowledgeFinder)
        func read() async -> String { await tools.run(.read, .object(["id": .string(topic)])).text }
        let rest = "- 选题「开头写废的十次」：开头改了十次的记录　编号 \(idea)"
        #expect(await read().contains("""
            ## 相关资源

            - 工具「开头生成器」：替你写开头第一句　https://example.com/opener　编号 \(maker)
            \(rest)
            """))
        func withhold(_ key: String) async throws {
            let id = try #require(try await library.extractItem(key))
            _ = try await library.mark(.init(ids: [id], withheld: true))
        }
        try await withhold("x/9503")
        let left = await read()
        #expect(left.contains("## 相关资源\n\n" + rest) && !left.contains(maker) && !left.contains("opener"), "\(left)")
        try await withhold("x/9505")
        #expect(await !read().contains("相关资源"))
    }
}
