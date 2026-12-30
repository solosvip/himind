import Foundation
import Shared
import Testing
@testable import Agent

// 够不够像（待定第 260 张）：没收过的说没有，说不准的照列、说一声；整句写着的、作者对上的不看那条线。内容全是编的。
// 谁和谁像照「概念.json」：问句一个概念词都不带、库里每段都带一个，是和谁都不像；问句三个都带、那段只带一个是 0.58，说不准。
@Suite struct LikenessTests {
    typealias T = FakeTweets
    typealias F = KnowledgeFindFixtures
    typealias Ready = SemanticSearchTests.Ready
    let semantic = SemanticSearchTests()

    @Test("两条线：没有、说不准、对得上；能比的一段都没有也是没有")
    func lines() {
        let low: [Float?] = [nil, 0.2, 0.529], middle: [Float] = [Likeness.least, 0.6], high: [Float] = [Likeness.enough, 1]
        #expect(low.map { Likeness($0) } == [.none, .none, .none])
        #expect(middle.map { Likeness($0) } == [.near, .near] && high.map { Likeness($0) } == [.clear, .clear])
    }

    // MARK: - 搜收藏

    /// 三条各讲一件事，第 4 条只有一个表情，没有字可查
    private func keepFour(_ agent: TestAgent) async throws {
        for (id, handle, name, text) in [
            ("100", "ann", "安妮", "长记忆怎么做：把旧对话压成几句摘要"), ("200", "ben", "老本", "画画入门：怎么练线条和阴影"),
            ("300", "cat", "小周", "今天跑步五公里，腿很酸"), ("400", "dan", "阿丹", "👍"),
        ] { _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, handle: handle, name: name, text: text)])) }
        try await semantic.settled(agent)
    }

    @Test("搜收藏：和谁都不像的一条不列，回这个范围里查过几条、几条没有字；整句写着的、作者对上的照出；说不准的照列、带 near，有作者对上的就不带")
    func items() async throws {
        let ready = try await Ready.start(concepts: SemanticSearchTests.concepts)
        defer { ready.stop() }
        let agent = ready.agent
        try await keepFour(agent)

        let nothing = try await semantic.search(agent, "煲汤要煮多久")
        #expect(nothing == .init(preparing: false, looked: .init(items: 3, left: 1), items: [], hits: []), "\(nothing)")
        #expect(try await semantic.search(agent, "煲汤要煮多久", "&source=x&author=u-dan").looked == .init(items: 0, left: 1), "只数这个范围里的")
        let written = try await semantic.search(agent, "五公里")
        #expect(written.items.map(\.id) == [3] && written.hits[0].exact && written.near == nil && written.looked == nil, "\(written)")
        #expect(try await semantic.search(agent, "小周").items.map(\.id) == [3])

        let near = try await semantic.search(agent, "记忆 画画 跑步")
        #expect(near.near == true && near.looked == nil && Set(near.items.map(\.id)) == [1, 2, 3], "\(near)")
        #expect(near.hits.allSatisfy { $0.part == .body && !$0.exact }, "照样写着搜到的是哪一段：\(near.hits)")
        let named = try await semantic.search(agent, "小周 记忆 画画 跑步")
        #expect(named.items.first?.id == 3 && named.near == nil, "\(named)")
        #expect(try await semantic.search(agent, "长记忆").near == nil)
    }

    @Test("查证时找别的收藏：沾边的才给，和哪条都不像的一段都不给") func elsewhere() async throws {
        let ready = try await Ready.start(concepts: SemanticSearchTests.concepts)
        defer { ready.stop() }
        try await keepFour(ready.agent)
        let all = ready.agent.agent, search = SemanticSearch(library: all.library, setup: all.semantic, hold: .zero)
        #expect(try await search.near("煲汤要煮多久", limit: 12) == [])
        #expect(try await search.near("跑步怎么不伤膝盖", limit: 12).map(\.item) == [3])
    }

    // MARK: - 知识库里找

    @Test("整句写着它：空格隔开的每一截都要连着写在里面，隔着的标点不管；英文没打完也算，只打一个字按那个字")
    func whole() {
        #expect(FindWords.whole("水温要到") == "(pairs : \"水温 温要 要到\")")
        #expect(FindWords.whole("咖啡 v6") == "(pairs : \"咖啡\") AND (pairs : \"v6\"*)")
        #expect(FindWords.whole("GPT-5，怎么用") == "(pairs : \"gpt 5 怎么 么用\")")
        #expect(FindWords.whole("盐") == "(chars : \"盐\")")
        #expect(FindWords.whole("，。 ！") == nil)
    }

    /// 每处字都带着自己那个词，别的词一个不带
    private static func subject(_ word: String, _ says: [String]) -> F.Subject {
        .init(trunk: word, name: word + "笔记", line: word + "的几个做法", facets: [word + "上篇", word + "下篇"], claims: says.map { word + $0 },
              body: word + "一次只改一样。", asks: [])
    }

    @Test("知识库里找：和哪样都不像，只留整句写着它的，撞上一两个字的不列；说不准的照列、带 near，哪一样里整句写着就不带")
    func knowledge() async throws {
        let ready = try await Ready.start(concepts: ["咖啡": 0, "单车": 1, "绿植": 2])
        defer { ready.stop() }
        let mixed = F.Subject(trunk: "杂项", name: "咖啡角", line: "咖啡角怎么摆", facets: ["咖啡台"], claims: ["咖啡机放左手边", "单车挂在墙上", "绿植摆在窗边"],
                              body: "咖啡豆放高处。", asks: [])
        let ids = try await F.build(ready.agent.agent.library, [
            Self.subject("咖啡", ["发酸先把豆子磨细", "水温要到九十二度", "闷蒸三十秒再冲"]),
            Self.subject("单车", ["响了就该上油", "上油前先擦掉油泥", "淋过雨要擦干"]),
            Self.subject("绿植", ["盆土干了再浇水", "底盘积水会烂根", "新叶发黄多半缺铁"]), mixed,
        ])
        await KnowledgeFindMeaningTests.filled(ready.agent.agent.knowledgeFinder)
        func find(_ q: String) async throws -> Knowledge.Found { try await KnowledgeFindTests.find(ready.agent, q, wait: true) }

        for q in ["汤要煮多久", "水温计怎么挑"] { #expect(try await find(q) == .init(topics: [], claims: [], entries: []), "\(q)") }
        let written = try await find("水温要到")
        #expect(written.claims.map(\.text) == ["咖啡水温要到九十二度"] && written.topics.map(\.id) == [ids[0]] && written.near == nil, "\(written)")
        #expect(try await find("单车笔记").topics.first?.id == ids[1])

        let near = try await find("咖啡 单车 绿植 怎么选")
        #expect(near.near == true && Set(near.topics.map(\.id)) == Set(ids), "\(near)")
        let both = try await find("咖啡 单车 绿植")
        #expect(both.near == nil && both.topics.contains { $0.id == ids[3] }, "几个词都写在同一个主题里：\(both)")
        #expect(try await find("咖啡").near == nil)
    }

    // MARK: - 给其他 AI 的

    @Test("其他 AI 找的也这么说：一条都没有，说查了几条、最新一条哪天存的；说不准的先说一声；整句写着的不说")
    func tools() async throws {
        let ready = try await Ready.start(concepts: SemanticSearchTests.concepts)
        defer { ready.stop() }
        let agent = ready.agent, all = agent.agent
        try await keepFour(agent)
        let search = SemanticSearch(library: all.library, setup: all.semantic, hold: .zero)
        let tools = ReaderTools(library: all.library, search: search, finder: all.knowledgeFinder)
        func ask(_ q: String) async -> String { await tools.run(.search, .object(["query": .string(q)])).text }

        #expect(await ask("煲汤要煮多久") == """
            没有找到。查了 3 条收藏，最新一条存于 2026-11-10；另有 1 条没有文字，或者还没处理完，没有查。换一种说法再找一次；还是没有，就告诉用户库里没有。
            """)
        #expect(await ask("记忆 画画 跑步").hasPrefix("## 收藏\n\n没有直接对得上的，下面几条比较接近。"))
        let written = await ask("五公里")
        #expect(written.contains("编号 x/300") && !written.contains("比较接近"), "\(written)")
    }

    @Test("向量模型还没起来，其他 AI 来搜不干等：先给按字找到的、说一声过十来秒再问；按字没有的不说「库里没有」；起来以后照常")
    func early() async throws {
        let ready = try await Ready.start(concepts: SemanticSearchTests.concepts, embeddingIdle: .seconds(1))
        defer { ready.stop() }
        let agent = ready.agent, all = agent.agent
        try await keepFour(agent)
        let search = SemanticSearch(library: all.library, setup: all.semantic, hold: .zero)
        let tools = ReaderTools(library: all.library, search: search, finder: all.knowledgeFinder)
        func ask(_ q: String) async -> String { await tools.run(.search, .object(["query": .string(q)])).text }
        // 模型闲着就放掉：每回都等它放掉了再问，问一回它又起来了
        _ = try await agent.semanticUntil { !$0.running }
        let words = await ask("五公里")
        #expect(words.hasPrefix(ReaderPages.early) && words.contains("编号 x/300"), "\(words)")
        // 先等它起来，再等它放掉：正在起的时候也算没在跑，等得太早，下一问就赶上它刚起好
        _ = try await agent.semanticUntil { $0.running }
        _ = try await agent.semanticUntil { !$0.running }
        let nothing = await ask("回想")
        #expect(nothing.contains("还没准备好") && nothing.contains("过十来秒再问一次") && !nothing.hasPrefix("没有找到"), "\(nothing)")
        _ = try await agent.semanticUntil { $0.running }
        let later = await ask("回想")
        #expect(later.contains("编号 x/100") && !later.contains("还没准备好"), "\(later)")
    }

    @Test("收藏里一条都没有，知识库里又只是比较接近的：算没找到；知识库里对得上的照列；比较接近的和收藏分开说")
    func besideKnowledge() {
        let zone = TimeZone(identifier: "Asia/Shanghai")!
        func said(_ kept: ReaderPages.Search, near: Bool?) -> String {
            let known = Knowledge.Found(near: near, topics: [.init(id: "n1", name: "手冲发酸", line: nil, path: [])], claims: [], entries: [])
            return ReaderPages.found(kept, known, timeZone: zone) { $0 }
        }
        let none = ReaderPages.Search(looked: .init(items: 12, left: 0), newest: TestAgent.now)
        #expect(said(none, near: true).hasPrefix("没有找到。查了 12 条收藏，最新一条存于 2026-11-10。换一种说法"))
        #expect(said(none, near: nil).hasPrefix("## 知识库\n") && !said(none, near: nil).contains("比较接近"))
        // 按字找的、指定日子翻的没有这个数
        let plain = said(.init(), near: true)
        #expect(plain.hasPrefix("## 知识库\n\n没有直接对得上的，下面几条比较接近。") && plain.contains("编号 n1"), "\(plain)")
        #expect(ReaderPages.found(.init(looked: .init(items: 0, left: 0)), nil, timeZone: zone) { $0 } == "没有找到，这个范围里一条收藏都没有。")
    }
}
