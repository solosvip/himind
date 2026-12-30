import Foundation
import Shared
import Testing
@testable import Agent

// 新存进来一份，找得到可能有关的旧页、旧说法（工单 知识库 34）。内容全是编的。
// 四样（中文对中文、对外文、很短、名字写法不同）各找到几成、掺进三万条以后掉多少，是拿真的向量模型量的，写在工单里；这里查接线和规矩。
@Suite struct KnowledgePastTests {
    typealias F = KnowledgeFindFixtures
    typealias M = KnowledgeFindMeaningTests

    // MARK: 名字

    @Test("认名字：全角半角、大小写、繁体简体、中间的空白都不分；长名字占住的字不再算给短的；英文名要是一整个词；一个字的不认")
    func names() {
        let names = PageNames([("a", "红烧肉"), ("b", "烧肉"), ("c", "Qwen"), ("d", "Claude Code"), ("e", "盐"), ("f", "许广平"),
                               ("g", "Rust"), ("g", "rust"), ("h", "RUST")])
        func pages(_ text: String) -> [String: Int] {
            names.counts(in: text).reduce(into: [:]) { counts, one in for page in one.name.pages { counts[page, default: 0] += one.times } }
        }
        #expect(pages("紅燒 肉，還是紅燒肉") == ["a": 2])
        #expect(pages("先吃烧肉再吃红烧肉") == ["a": 1, "b": 1])
        #expect(pages("ＱＷＥＮ3.5 和 the qwen model") == ["c": 2], "后面接着数字、前后隔着空白的都算")
        #expect(pages("用 claude  code 写的，ClaudeCode") == ["d": 2])
        #expect(pages("放盐，trust me，Rusty") == [:], "一个字的不认；夹在别的词里的不算")
        #expect(pages("許廣平是番禺人") == ["f": 1])
        #expect(pages("Rust 写的") == ["g": 1, "h": 1], "两页叫同一个名字的都算，一页写了两遍的只算一回")
        #expect(pages("") == [:])
    }

    @Test("长的一份隔几段取一段，头尾都在；够少的原样")
    func spreads() {
        #expect(KnowledgeFinder.spread(Array(0..<5), 8) == [0, 1, 2, 3, 4])
        let few = KnowledgeFinder.spread(Array(0..<1000), 48)
        #expect(few.count == 48 && few.first == 0 && few.last == 999 && Set(few).count == 48)
    }

    // MARK: 按字

    /// 一大篇和库里不沾边的字，每个词都不一样
    static let padding = (0..<400).map { "padding\($0)" }.joined(separator: " ")

    @Test("没开语义搜索：一大篇里夹着的一句也找得到旧页和旧说法，回话说明只按了字；撤掉的说法不给")
    func words() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let library = agent.agent.library, finder = agent.agent.knowledgeFinder
        let ids = try await F.build(library, F.subjects)
        let text = Self.padding + "\n路由器别塞进弱电箱里，隔一道墙就没信号了。"
        #expect(FindWords.query(text, singles: false)?.contains("弱电") == false, "以前只拿头几十个词去问，长的一份后面讲的等于没找")
        let past = try await finder.pages(for: "", text)
        #expect(past.wordsOnly && past.ids.first == ids[14], "\(past)")

        let like = try await finder.claims(like: ["路由器不要放在弱电箱里", "磨刀石要先泡水"], each: 2)
        let claims = try await library.knowledgePast(claims: like.ids)
        #expect(claims.prefix(2).map(\.text) == ["路由器别塞进弱电箱里", "磨刀石先泡水十分钟"], "每句最像的那条先排：\(claims.map(\.text))")
        #expect(claims.first?.pages == [ids[14]])
        let first = try #require(like.ids.first)
        #expect(try await finder.claims(like: ["路由器不要放在弱电箱里"], each: 2, except: [first]).ids.contains(first) == false)

        // 不算数了的不给，说不准的标着
        try agent.sql("UPDATE kb_claims SET state = 'ended' WHERE id = '\(first)'")
        #expect(try await finder.claims(like: ["路由器不要放在弱电箱里"], each: 5).ids.contains(first) == false)
        #expect(try await library.knowledgePast(claims: [first]).isEmpty)
        try agent.sql("UPDATE kb_claims SET state = 'unsure', holds = '弱电箱是铁的时候', since = '2026-03-01', dated = 'happened' WHERE id = '\(first)'")
        let line = try #require(try await library.knowledgePast(claims: [first]).first?.line)
        #expect(line.hasPrefix("【说不准】路由器别塞进弱电箱里（条件：弱电箱是铁的时候；日子：2026-03-01～；谁说的：") && line.contains("存于 20"), "\(line)")
    }

    @Test("写在标题里的名字、别的叫法认得出那一页；改了、去掉了别的叫法，索引跟着")
    func aliases() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let library = agent.agent.library, finder = agent.agent.knowledgeFinder
        let ids = try await F.build(library, Array(F.subjects.prefix(3)))
        #expect(try await finder.pages(for: "Banshu 第一回", "今天试了试").ids.isEmpty)
        _ = try await library.withKnowledge { store in
            try store.turn(.ai, at: TestAgent.now) { turn in
                try turn.insert(.aliases, ["id": .text("a0000000001"), "topic": .text(ids[1]), "name": .text("Banshu 炒法"), "key": .text("banshu炒法"),
                                           "said": .integer(1)])
                try turn.update(.nodes, ids[1], ["what": .text("一种叫半熟的炒菜办法")])
            }.id
        }
        #expect(try await finder.pages(for: "banshu炒法 第一回", "今天试了试").ids.first == ids[1])
        #expect(try await KnowledgeFindTests.find(agent, "半熟").topics.first?.id == ids[1], "「是什么」那句也搜得到")
        let page = try #require(try await library.knowledgePast(pages: [ids[1]], best: []).first)
        #expect(page.head == "青菜炒出水　又叫：Banshu 炒法\n是什么：一种叫半熟的炒菜办法")
        _ = try await library.withKnowledge { store in
            try store.turn(.ai, at: TestAgent.now) { turn in try turn.update(.aliases, "a0000000001", ["gone_at": .text(turn.stamp)]) }.id
        }
        #expect(try await finder.pages(for: "banshu炒法 第一回", "今天试了试").ids.isEmpty)
    }

    // MARK: 给 AI 看多少

    @Test("装不下的先留最像的，别的照新存的留，写明还有几条没给；一条都装不下的页也留着开头")
    func fits() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let library = agent.agent.library
        let ids = try await F.build(library, Array(F.subjects.prefix(3)))
        func past(_ best: [String], _ most: Int, _ room: Int) async throws -> [KnowledgeStore.PastPage] {
            try await library.withKnowledge { try $0.past(pages: ids, best: best, most: most, room: room, TimeZone(identifier: "Asia/Shanghai")!) }
        }
        let whole = try await past([], 60, 12_000)
        #expect(whole.map(\.id) == ids && whole.allSatisfy { $0.claims.count == 3 && $0.left == 0 })
        let last = try #require(whole[2].claims.last)
        let one = try await past([last.id], 1, 12_000)
        #expect(one[2].claims == [last] && one[2].left == 2, "一页只许一条时留最像的")
        let heads = whole.reduce(0) { $0 + $1.head.count }
        let tight = try await past([last.id], 60, heads + last.line.count + 1)
        #expect(tight.map(\.claims.count) == [0, 0, 1] && tight.map(\.left) == [3, 3, 2], "字数只够一条时留最像的，页都在：\(tight)")
        #expect(try await past([], 60, 5).isEmpty)
    }

    @Test("只有「不给其他 AI 看」的收藏撑着的说法、主题不给；别人也说过的那句换成别人的原话") func withheld() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let library = agent.agent.library, finder = agent.agent.knowledgeFinder
        let ids = try await F.build(library, Array(F.subjects.prefix(3)))
        let ask = "发酸先把咖啡豆磨细一点"
        let mine = try #require(try await finder.claims(like: [ask], each: 1).ids.first)
        try agent.sql("UPDATE items SET withheld = 1 WHERE source_id = '9100'")
        #expect(try await library.knowledgePast(claims: [mine]).isEmpty)
        #expect(try await library.knowledgePast(pages: ids, best: []).map(\.id) == Array(ids.dropFirst()), "一句都不剩的主题，名字也不给")
        // 另一条没标的收藏也说过这句
        let other = try #require(try agent.rows("SELECT id FROM kb_items WHERE source_id = '9101'").first?[0].integer)
        try agent.sql("""
            INSERT INTO kb_sources (id, claim, item, position, text, quotes, relation, at)
              VALUES ('q0000000001', '\(mine)', \(other), 9, '豆子磨细就不酸了', '[]', 'same', '2026-11-10T00:00:00.000Z')
            """)
        let claim = try #require(try await library.knowledgePast(claims: [mine]).first)
        #expect(claim.text == "豆子磨细就不酸了" && claim.who.count == 1, "\(claim)")
        let page = try #require(try await library.knowledgePast(pages: ids, best: []).first)
        #expect(page.id == ids[0] && page.what == nil && page.claims.map(\.text) == ["豆子磨细就不酸了"], "说它是什么的那一句可能照着不给看的写的：\(page)")
    }

    // MARK: 按意思

    @Test("一个字对不上也找得到旧页；存进来时算过的向量直接用，不再算；模型一直没起来，等过了就只按字，不拦着")
    func meaning() async throws {
        let ready = try await SemanticSearchTests.Ready.start(concepts: M.concepts)
        defer { ready.stop() }
        let library = ready.agent.agent.library, finder = ready.agent.agent.knowledgeFinder
        let ids = try await F.build(library, M.subjects)
        await M.filled(finder)
        let found = try await finder.pages(for: "", "两个轮子那个")
        #expect(!found.wordsOnly && found.ids.first == ids[1], "\(found)")
        #expect(try await library.knowledgePast(claims: finder.claims(like: ["两个轮子那个"], each: 1).ids).first?.pages == [ids[1]])

        _ = try await KnowledgeLibraryTests.keep(library, "9500", "一种黑色饮料")
        try await SemanticSearchTests().settled(ready.agent)
        let item = try #require(try ready.agent.rows("SELECT id FROM items WHERE source_id = '9500'").first?[0].integer)
        #expect(try await library.semanticVectors(of: item).count == 1)
        let before = try ready.embedCalls().count
        #expect(try await finder.pages(for: "", "一种黑色饮料", item: item).ids.first == ids[0])
        #expect(try ready.embedCalls().count == before, "存的时候算过的，又算了一遍")

        let gate = ready.model.appending(path: "先别回.txt")
        try Data().write(to: gate)
        let late = try await finder.pages(for: "", "两个轮子那个", patience: .milliseconds(300))
        #expect(late.wordsOnly && late.ids.isEmpty, "\(late)")
        try FileManager.default.removeItem(at: gate)
    }
}
