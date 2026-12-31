import Foundation
import Shared
import Testing
@testable import Agent

// 语义搜索用接口的向量模型（待定第 303 张）：对着本机的假接口（FakeAIServer+Vectors），谁和谁像是定好的，内容全是编的。
// 真接口的写法照各家官方说明；真模型的分数换算是定做法时拿公开文章量过的，不在这里查。
@Suite struct OnlineVectorsTests {
    typealias T = FakeTweets
    static let concepts = ["记忆": 12, "memory": 12, "回想": 12, "画画": 13, "跑步": 14, "水温": 15, "热水": 15]

    struct Desk {
        let agent: TestAgent
        let fake: FakeAIServer
        /// 加好的那个向量模型
        let id: String

        static func start(clock: TestClock? = nil) async throws -> Desk {
            let fake = try FakeAIServer.start(), agent = try await TestAgent.start(clock: clock)
            fake.concepts = concepts
            return Desk(agent: agent, fake: fake, id: try await add(agent, fake))
        }

        static func add(_ agent: TestAgent, _ fake: FakeAIServer, model: String = FakeAIServer.embedder, url: String? = nil) async throws -> String {
            let added = try await agent.post(AIModelAPI.models, .object(["name": .string("向量"), "url": .string(url ?? fake.base), "model": .string(model),
                                                                         "key": .string(FakeAIServer.key), "embedding": .bool(true)]), origin: nil)
            #expect(added.status == 200 && added.body["models"].array?.last?["embedding"] == .bool(true), "\(added.body)")
            return try #require(added.body["models"].array?.last?["id"].string)
        }

        @discardableResult
        func use(_ model: String?, feature: String = "semanticSearch", agree: Bool = false) async throws -> TestAgent.Reply {
            let model: JSONValue = model.map { .string($0) } ?? .null
            return try await agent.post(AIModelAPI.use, .object(["feature": .string(feature), "model": model, "agree": .bool(agree)]), origin: nil)
        }

        func save(_ id: String, _ text: String) async throws {
            _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, text: text)]))
        }

        func state() async throws -> LocalModelAPI.State {
            try WindowAPI.decoder.decode(LocalModelAPI.State.self, from: try await agent.get(LocalModelAPI.state).data)
        }

        /// 收藏都算完了：没有排着的、算好的有 count 段
        func computed(_ count: Int) async throws {
            let library = agent.agent.library
            try await SemanticSearchTests().until {
                let done = try await library.semanticComputed(), left = try await library.semanticProgress().left
                return done == count && left == 0
            }
        }

        func search(_ q: String, _ more: String = "") async throws -> SemanticAPI.Results {
            try await SemanticSearchTests().search(agent, q, more, wait: false)
        }

        /// 送给接口的全部字；试一回用的那些不算
        var sent: [String] {
            let trial = Set(VectorTrial.cases.flatMap { [$0.asks, $0.answer, $0.again, $0.beside] })
            return fake.embedded.flatMap(\.texts).filter { !trial.contains($0) }
        }

        func stop() {
            agent.stop()
            fake.stop()
        }
    }

    @Test("选上以后，以前存的、新存的不等夜里都算好，不用等它起来就按意思搜；不相干的照样挡得住；图片、视频画面不搜；窗口知道在用谁")
    func searches() async throws {
        let desk = try await Desk.start()
        defer { desk.stop() }
        try await desk.save("100", "How LLM memory works: summarise old chats into notes")
        try await desk.save("200", "画画入门：怎么练线条和阴影")
        #expect(try await desk.state().meaning == nil)
        let used = try await desk.use(desk.id)
        #expect(used.status == 200 && used.body["uses"]["semanticSearch"].string == desk.id, "\(used.body)")
        try await desk.computed(2)
        try await desk.save("300", "今天又去跑步了")
        try await desk.computed(3)
        let state = try await desk.state()
        #expect(state.meaning?.online == "向量" && state.queue?.total == 3 && state.queue?.done == 3 && state.queue?.awake == false, "\(state)")

        let found = try await desk.search("长记忆")
        #expect(!found.preparing && found.items.first?.id == 1 && found.hits.first?.exact == false, "中文搜得到英文：\(found)")
        // 不相干的两段这家也给 0.69 分：照本机的线原样用，什么都「对得上」
        let none = try await desk.search("附近哪里能修雨伞")
        #expect(none.items.isEmpty && none.looked?.items == 3, "防：别家分数高，没收过的也列一堆：\(none)")
        #expect(try await desk.search("长记忆", "&what=image").items.isEmpty)
        #expect(desk.fake.embedded.allSatisfy { $0.texts.count <= 10 })
    }

    @Test("标了不给 AI 看的收藏、知识库里引自它的，一个字都不送，也不算还差的；去掉标记就补上")
    func keepsSecrets() async throws {
        let desk = try await Desk.start()
        defer { desk.stop() }
        let library = desk.agent.agent.library, finder = desk.agent.agent.knowledgeFinder
        try await StudyTests.write(library, "11", [StudyTests.warm])
        try await StudyTests.write(library, "12", [StudyTests.finer])
        try await desk.save("100", "讲长记忆的一篇")
        let secret = try #require(try await library.extractItem("x/12"))
        func withhold(_ on: Bool) async throws {
            let marked = try await desk.agent.post(MarkAPI.mark, .object(["ids": .array([.int(secret)]), "withheld": .bool(on)]), origin: nil)
            #expect(marked.status == 200, "\(marked.body)")
        }
        try await withhold(true)
        try await desk.use(desk.id)
        try await desk.computed(2)
        await KnowledgeFindMeaningTests.filled(finder)
        #expect(!desk.sent.isEmpty && !desk.sent.contains { $0.contains(StudyTests.finer.says) || $0.contains("磨细") }, "防：不给 AI 看的送出去了：\(desk.sent)")
        #expect(desk.sent.contains { $0.contains(StudyTests.warm.says) }, "别的照送")
        #expect(try await desk.state().queue?.total == 2)

        try await withhold(false)
        try await desk.computed(3)
        await KnowledgeFindMeaningTests.filled(finder)
        #expect(desk.sent.contains { $0.contains(StudyTests.finer.says) })
        #expect(try await library.knowledgeWaiting(1).isEmpty, "知识库的也补上了")
        #expect(try await KnowledgeFindTests.find(desk.agent, "水温", wait: false).wordsOnly == nil, "知识库里也按意思找，不用等")
    }

    @Test("本机换接口、接口换本机：以前算的作废，照新的重算；选「不使用」的留着，换回来不重算；本机那个照样能给别的程序用")
    func switches() async throws {
        let ready = try await SemanticSearchTests.Ready.start(concepts: SemanticSearchTests.concepts)
        let fake = try FakeAIServer.start()
        fake.concepts = Self.concepts
        defer {
            ready.stop()
            fake.stop()
        }
        let agent = ready.agent, library = agent.agent.library
        let desk = Desk(agent: agent, fake: fake, id: try await Desk.add(agent, fake))
        try await desk.save("100", "How LLM memory works")
        try await desk.computed(1)
        #expect(try await agent.get(AIModelAPI.models).body["uses"]["semanticSearch"].string == AIModelAPI.localVectors, "以前开着本机的，照旧用它")
        @Sendable func width() async throws -> Int? { try await library.semanticPassages(of: 1).first?.vector.map { $0.count / MemoryLayout<Float16>.size } }
        let own = try await width(), calls = try ready.embedCalls().count

        try await desk.use(nil)
        #expect(try await desk.state().meaning == nil)
        #expect(try await desk.search("长记忆").items.isEmpty, "不使用：只按字找")
        #expect(try await library.semanticComputed() == 1, "算好的留着")
        try await desk.use(AIModelAPI.localVectors)
        try await desk.computed(1)
        #expect(try ready.embedCalls().count == calls, "防：换回来又从头算一遍")

        try await desk.use(desk.id)
        try await SemanticSearchTests().until { try await width() == 40 }
        #expect(try await desk.search("长记忆").items.first?.id == 1)
        #expect(await agent.agent.semantic.localUsable(), "本机那个没被关掉")
        #expect(try await agent.semantic().bytes > 0)

        // 换回本机：照「处理方式」定的时候算，点了「立即开始」才马上算
        try await desk.use(AIModelAPI.localVectors)
        #expect(try await library.semanticComputed() == 0)
        _ = try await agent.post(LocalModelAPI.queue, .object(["running": .bool(true)]), origin: nil)
        try await SemanticSearchTests().until { try await width() == own }
        #expect(try await SemanticSearchTests().search(agent, "长记忆").items.first?.id == 1)
    }

    @Test("密钥不对、余额不足停住写清原因和几点再试，服务出错写在等它恢复，到点自己接上；这时搜索退回按字找，不报错")
    func rests() async throws {
        let clock = TestClock(), desk = try await Desk.start(clock: clock)
        defer { desk.stop() }
        let queue = desk.agent.agent.localQueue
        try await desk.use(desk.id)
        try await desk.save("100", "讲长记忆的一篇笔记")
        try await desk.computed(1)

        desk.fake.refuses = (402, "Insufficient credits")
        try await desk.save("200", "又一篇讲长记忆的")
        try await SemanticSearchTests().until { try await desk.state().queue?.stopped != nil }
        let stopped = try #require(try await desk.state().queue)
        #expect(stopped.stopped?.contains("余额不足") == true && stopped.until == clock.date.addingTimeInterval(60) && stopped.done == 1, "\(stopped)")
        #expect(try await desk.search("笔记").items.map(\.id) == [1], "防：接口不通，搜索跟着出错")

        // 到点再试，还是不行就等久一点；好了自己接上
        clock.advance(seconds: 61)
        desk.fake.refuses = (503, "overloaded")
        await queue.tick()
        try await SemanticSearchTests().until { try await desk.state().queue?.held != nil }
        #expect(try await desk.state().queue?.stopped == nil)
        desk.fake.refuses = nil
        clock.advance(seconds: 601)
        await queue.tick()
        try await desk.computed(2)
        #expect(try await desk.state().queue?.until == nil)

        // 暂停：新存的照旧算；点「立即开始」不管歇到几点，马上再试
        desk.fake.refuses = (402, "Insufficient credits")
        try await desk.save("300", "第三篇讲长记忆的")
        try await SemanticSearchTests().until { try await desk.state().queue?.stopped != nil }
        desk.fake.refuses = nil
        _ = try await desk.agent.post(LocalModelAPI.queue, .object(["running": .bool(true)]), origin: nil)
        try await desk.computed(3)
    }

    @Test("选用以前要同意发给它：没同意的不送一个字、什么都不改，写明大约多少字；同意了连不上、分不清意思的，说清原因，照旧用原来的")
    func asksFirst() async throws {
        let desk = try await Desk.start()
        defer { desk.stop() }
        try await desk.save("100", "讲长记忆的一篇笔记")
        let far = try await Desk.add(desk.agent, desk.fake, url: "https://vectors.example.com/v1")
        let listed = try await desk.agent.get(AIModelAPI.models).body
        #expect(listed["to_agree_vectors"].array?.compactMap(\.string) == [far], "在这台电脑上的不用同意：\(listed)")
        #expect((listed["letters"].int ?? 0) >= 9)
        let refused = try await desk.use(far)
        #expect(refused.status == 409)
        let unreachable = try await desk.use(far, agree: true)
        #expect(unreachable.status == 400 && unreachable.body["error"].string?.isEmpty == false, "\(unreachable.body)")

        desk.fake.blind = true
        let blind = try await desk.use(desk.id)
        #expect(blind.status == 400 && blind.body["error"].string?.contains("不适合") == true, "\(blind.body)")
        #expect(try await desk.agent.get(AIModelAPI.models).body["uses"]["semanticSearch"].string == nil)
        #expect(desk.sent.isEmpty, "没选成的，收藏一个字都不送：\(desk.sent)")
    }

    @Test("有一段接口不收（内容不让过）：别的照算，这一段不再反复送")
    func oneRefused() async throws {
        let desk = try await Desk.start()
        defer { desk.stop() }
        try await desk.use(desk.id)
        desk.fake.spurned = "不收"
        try await desk.save("100", "这一条它不收")
        try await desk.save("200", "讲长记忆的一篇笔记")
        try await desk.computed(2)
        let sent = desk.sent.filter { $0.contains("不收") }.count
        #expect(sent == 1, "防：同一段送了 \(sent) 回")
        #expect(try await desk.search("回想").items.first?.id == 2)
        await desk.agent.agent.localQueue.tick()
        try await desk.computed(2)
        #expect(desk.sent.filter { $0.contains("不收") }.count == sent)
    }

    @Test("用着的改了模型名、删了：语义搜索空出来，只改名字的不动；它只能用来语义搜索，别的模型也不能拿来算向量")
    func edits() async throws {
        let desk = try await Desk.start()
        defer { desk.stop() }
        try await desk.use(desk.id)
        func edit(_ name: String, _ model: String) async throws -> String? {
            let reply = try await desk.agent.post(AIModelAPI.edit, .object(["id": .string(desk.id), "name": .string(name), "url": .string(desk.fake.base),
                                                                            "model": .string(model), "embedding": .bool(true)]), origin: nil)
            #expect(reply.status == 200, "\(reply.body)")
            return reply.body["uses"]["semanticSearch"].string
        }
        #expect(try await edit("换个名字", FakeAIServer.embedder) == desk.id)
        #expect(try await desk.state().meaning?.online == "换个名字")
        #expect(try await edit("换个名字", "fake-embed-2") == nil)
        #expect(try await desk.state().meaning == nil)
        #expect(try await desk.use(desk.id).status == 200)

        #expect(try await desk.use(desk.id, feature: "translate").status == 400)
        let chat = try await desk.agent.post(AIModelAPI.models, .object(["url": .string(desk.fake.base), "model": .string(FakeAIServer.model)]), origin: nil)
        #expect(try await desk.use(chat.body["models"].array?.last?["id"].string).status == 400)
        #expect(try await desk.use(AIModelAPI.localVectors).status == 409, "本机那个没下载")
        let removed = try await desk.agent.post(AIModelAPI.remove, .object(["id": .string(desk.id)]), origin: nil)
        #expect(removed.status == 200 && removed.body["uses"]["semanticSearch"].string == nil)
        #expect(try await desk.state().meaning == nil)
    }

    @Test("设置里点「测试」：通的说通，不是向量模型的说清")
    func tries() async throws {
        let desk = try await Desk.start()
        defer { desk.stop() }
        func test(_ model: String, _ key: String = FakeAIServer.key) async throws -> JSONValue {
            try await desk.agent.post(AIModelAPI.test, .object(["url": .string(desk.fake.base), "model": .string(model), "key": .string(key),
                                                                "embedding": .bool(true)]), origin: nil).body
        }
        #expect(try await test(FakeAIServer.embedder)["ok"] == .bool(true))
        #expect(try await test("别的")["message"].string?.contains("模型名") == true)
        #expect(try await test(FakeAIServer.embedder, "sk-wrong")["message"].string?.contains("密钥") == true)
    }

    @Test("问话和内容各家写法不一样：照模型名认，不认得的原样送")
    func ways() {
        typealias Way = OnlineVectors.Way
        for (model, way) in [("voyage-3.5", Way.voyage), ("jina-embeddings-v3", .jina), ("jina-embeddings-v2-base-zh", .plain),
                             ("gemini-embedding-001", .plain), ("google/gemini-embedding-2-preview", .gemini), ("Qwen/Qwen3-Embedding-8B", .qwen),
                             ("intfloat/multilingual-e5-large", .e5),
                             ("text-embedding-3-small", .plain), ("text-embedding-v4", .plain), ("BAAI/bge-m3", .plain)] {
            #expect(Way(model) == way, "\(model)")
        }
        #expect(Way.voyage.field(true)?.1 == "query" && Way.jina.field(false)?.1 == "retrieval.passage" && Way.plain.field(true) == nil)
        #expect(Way.e5.write("猫", nil) == "passage: 猫" && Way.qwen.write("猫", "找") == "Instruct: 找\nQuery: 猫" && Way.qwen.write("猫", nil) == "猫")
        #expect(OnlineVectors.unit([3, 4]) == [0.6, 0.8] && OnlineVectors.unit([0, 0]) == nil && OnlineVectors.unit([.nan]) == nil)
    }

    @Test("分数换算：对的、不相干的换到本机的高低上；十二句里认对的不到九句，不能用")
    func scales() throws {
        // 每组一维，掺一大份一样的：对的 1，不相干的 0.69
        func vector(_ at: Int) -> [Float] {
            var numbers = [Float](repeating: 0, count: 40)
            (numbers[39], numbers[at]) = (3, 2)
            return OnlineVectors.unit(numbers)!
        }
        let groups = Array(VectorTrial.cases.indices), asks = groups.map(vector), told = groups.flatMap { [vector($0), vector($0 + 12)] }
        let measured = try #require(VectorTrial.measure(asks: asks, told: told, again: asks))
        #expect(measured.dimensions == 40)
        #expect(abs(measured.asked(1) - VectorTrial.local.asked.right) < 0.001 && abs(measured.asked(9 / 13) - VectorTrial.local.asked.wrong) < 0.001)
        #expect(abs(measured.alike(1) - VectorTrial.local.alike.right) < 0.001 && abs(measured.alike(9 / 13) - VectorTrial.local.alike.wrong) < 0.001)
        // 四句认到了别组去
        let lost = groups.map { vector($0 < 4 ? $0 + 1 : $0) }
        #expect(VectorTrial.measure(asks: lost, told: told, again: asks) == nil)
        #expect(VectorTrial.measure(asks: groups.map { vector($0 < 3 ? $0 + 1 : $0) }, told: told, again: asks) != nil)
    }
}
