import Foundation
import Shared
import Testing
@testable import Agent

/// 存进来的外文后台自己翻好（待定第 274 张、提示词第 19 张）：像插件那样存、像窗口那样开关，看详情和提示词里有没有中文、问了模型几回。
/// 模型是假的（Speaker），内容全是编的。
@Suite struct AutoTranslateTests {
    typealias T = FakeTweets
    typealias G = PromptGatherTests
    typealias API = TranslateAPI

    /// 假的翻译：交过来的每一段前面加「译：」。fails 是下一问起怎么没成（写了 only 的，只有这几段不成），holding 时停住等检查放开
    final class Speaker: AIAsker, @unchecked Sendable {
        let name = "假的翻译"
        private let lock = NSLock()
        private var questions: [[String]] = [], failure: AIClient.Failure?, picked: Set<String> = [], held = false, plain = false

        /// 一问一组：交过来的几段
        var asked: [[String]] { lock.withLock { questions } }
        var fails: AIClient.Failure? {
            get { lock.withLock { failure } }
            set { lock.withLock { failure = newValue } }
        }
        var only: Set<String> {
            get { lock.withLock { picked } }
            set { lock.withLock { picked = newValue } }
        }
        var holding: Bool {
            get { lock.withLock { held } }
            set { lock.withLock { held = newValue } }
        }
        /// 不听话：回的不是要的格式
        var babbles: Bool {
            get { lock.withLock { plain } }
            set { lock.withLock { plain = newValue } }
        }

        func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> {
            let pieces = (try? JSONValue.parse(Data((messages.last?.content ?? "").utf8)))?.array ?? []
            lock.withLock { questions.append(pieces.compactMap { $0["text"].string }) }
            while holding, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
            if Task.isCancelled { return .failure(.init(message: "停下了", temporary: .offline)) }
            if let fails, only.isEmpty || pieces.contains(where: { only.contains($0["text"].string ?? "") }) { return .failure(fails) }
            if babbles { return .success("我先说两句") }
            let out = JSONValue.array(pieces.map { .object(["id": $0["id"], "text": .string("译：" + ($0["text"].string ?? ""))]) })
            return .success(String(decoding: (try? out.encoded()) ?? Data(), as: UTF8.self))
        }
    }

    static let root = "A paper lantern drifting over the harbour", second = "It lands on the far shore at dawn"
    /// 发的是英文的一串，下面一条英文评论、一条中文评论
    static func thread(_ more: [JSONValue] = []) -> [JSONValue] {
        [T.tweet("100", handle: "alice", text: root, lang: "en"), T.tweet("101", handle: "alice", text: "@alice \(second)", replyTo: "100", lang: "en"),
         T.tweet("102", handle: "bob", text: "@alice Who folded the lantern", replyTo: "100", lang: "en"),
         T.tweet("103", handle: "carol", text: "@alice 灯是谁折的", replyTo: "100", lang: "zh")] + more
    }

    static func start(_ speaker: Speaker, choose: Bool = true, on library: URL? = nil, clock: TestClock? = nil,
                      pace: AutoTranslator.Pace = .init(delays: [0.05])) async throws -> TestAgent {
        let agent = try await TestAgent.start(library: library, clock: clock, downloadMedia: false, localAskers: { id, _ in id == "words" ? speaker : nil },
                                              translates: true, translatePace: pace)
        if choose { try await use(agent, "words") }
        return agent
    }

    static func use(_ agent: TestAgent, _ model: String?) async throws {
        let choice = JSONValue.object(["feature": .string("translate"), "model": model.map(JSONValue.string) ?? .null])
        #expect(try await agent.post(AIModelAPI.use, choice, origin: nil).status == 200)
    }

    @discardableResult
    static func save(_ agent: TestAgent, _ tweets: [JSONValue], root: String = "100", _ action: String = "save") async throws -> Int64 {
        let reply = try await agent.post("/v1/collect", T.collect(action, root: root, tweets))
        #expect(reply.status == 200, "\(reply.body)")
        return try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(root)'").first?[0].integer)
    }

    /// 重新抓取：和原来一样，再多出这几条评论
    static func refresh(_ agent: TestAgent, _ more: [(id: String, text: String)] = []) async throws {
        try await save(agent, thread(more.map { T.tweet($0.id, handle: "dave", text: "@alice \($0.text)", replyTo: "100", lang: "en") }), "refresh")
    }

    /// 眼下能翻的都翻完
    static func settle(_ agent: TestAgent) async {
        await agent.agent.autoTranslator.wake()
        await agent.agent.autoTranslator.idle()
    }

    static func detail(_ agent: TestAgent, _ id: Int64 = 1) async throws -> ItemDetail.Detail {
        try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=\(id)").data)
    }

    static func state(_ agent: TestAgent) async throws -> API.Auto { try WindowAPI.decoder.decode(API.Auto.self, from: try await agent.get(API.auto).data) }

    @discardableResult
    static func act(_ agent: TestAgent, _ action: String) async throws -> TestAgent.Reply {
        try await agent.post(API.auto, .object(["action": .string(action)]), origin: nil)
    }

    /// 每条评论的译文，照编号
    static func comments(_ shown: ItemDetail.Detail) -> [String: String] {
        func everyone(_ list: [ItemDetail.Comment]) -> [ItemDetail.Post] { list.flatMap { [$0.post] + everyone($0.replies) } }
        return Dictionary(uniqueKeysWithValues: everyone(shown.comments).compactMap { post in post.translation.map { (post.id, $0.text) } })
    }

    /// 等模型被问到第几回
    static func asked(_ speaker: Speaker, _ count: Int) async throws {
        for _ in Patience() { if speaker.asked.count >= count { break }; try await Task.sleep(for: .milliseconds(10)) }
        try #require(speaker.asked.count >= count)
    }

    // MARK: - 收藏

    @Test("存一条外文推文，什么都不点：正文、推文串、评论都是中文；重新抓取多了一条评论，只翻多出来的；中文的不问") func saves() async throws {
        let speaker = Speaker(), agent = try await Self.start(speaker)
        defer { agent.stop() }
        try await Self.save(agent, Self.thread())
        await Self.settle(agent)
        let shown = try await Self.detail(agent)
        #expect(shown.root.translation?.text == "译：\(Self.root)" && shown.thread.first?.translation?.text == "译：\(Self.second)")
        #expect(Self.comments(shown) == ["102": "译：Who folded the lantern"] && shown.auto == nil && shown.translating == nil)
        #expect(speaker.asked == [[Self.root, Self.second], ["Who folded the lantern"]])
        #expect(try await Self.state(agent) == API.Auto())

        try await Self.refresh(agent, [("104", "The wind did")])
        await Self.settle(agent)
        #expect(Self.comments(try await Self.detail(agent))["104"] == "译：The wind did")
        #expect(speaker.asked.count == 3 && speaker.asked.last == ["The wind did"], "防：重新抓取一回，整条再花一遍钱")
        try await Self.save(agent, [T.tweet("200", text: "整条都是中文写的，没有要翻的", lang: "zh")], root: "200")
        await Self.settle(agent)
        #expect(speaker.asked.count == 3)
        #expect(try agent.rows("SELECT COUNT(*) FROM translate_jobs")[0][0].integer == 1, "防：中文的也占一行，设置里数错")
    }

    @Test("排着的时候详情写着在等，翻着的时候写着哪几条评论在翻；翻的那会儿又抓到新评论，接着翻") func watching() async throws {
        let speaker = Speaker()
        speaker.holding = true
        let agent = try await Self.start(speaker)
        defer { agent.stop() }
        try await Self.save(agent, Self.thread())
        try await Self.asked(speaker, 1)
        #expect(try await Self.detail(agent).progress?.running == true)
        try await Self.save(agent, [T.tweet("200", text: Self.second, lang: "en")], root: "200")
        #expect(try await Self.detail(agent, 2).auto == .init(phase: .waiting))
        #expect(try await Self.state(agent).waiting == 2)
        try await Self.refresh(agent, [("104", "The wind did")])
        speaker.holding = false
        await Self.settle(agent)
        #expect(Self.comments(try await Self.detail(agent)).keys.sorted() == ["102", "104"], "防：翻的那会儿来的评论一直是外文")
        #expect(try await Self.detail(agent, 2).root.translation != nil)

        speaker.holding = true
        try await Self.refresh(agent, [("104", "The wind did"), ("105", "Then the tide")])
        for _ in Patience() { if try await Self.detail(agent).translating != nil { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(try await Self.detail(agent).translating?.contains("105") == true)
        speaker.holding = false
    }

    @Test("评论合起来超过两万个字母的，后面的不翻，也不算没翻完；GitHub 说明书翻，超过四万个字母的不翻") func limits() async throws {
        let speaker = Speaker(), agent = try await Self.start(speaker)
        defer { agent.stop() }
        let long = String(repeating: "Lanterns drift over the quiet harbour. ", count: 230)
        let many = (0..<4).map { T.tweet("11\($0)", handle: "bob", text: "@alice \($0) \(long)", replyTo: "100", lang: "en") }
        try await Self.save(agent, [T.tweet("100", handle: "alice", text: Self.root, lang: "en")] + many)
        await Self.settle(agent)
        let said = Self.comments(try await Self.detail(agent)).keys.sorted()
        #expect(said.count == 2, "\(said)")
        #expect(try await Self.state(agent) == API.Auto())
        let before = speaker.asked.count
        try await Self.save(agent, [T.tweet("100", handle: "alice", text: Self.root, lang: "en")] + many, "refresh")
        await Self.settle(agent)
        #expect(speaker.asked.count == before, "防：剩下没翻的每回重新抓取都再问一遍")

        typealias H = FakeGitHub
        func project(_ n: Int, _ readme: String) async throws -> ItemDetail.Detail {
            let raw = H.project(name: "lamp-\(n)", id: "\(5000 + n)", readme: H.readme("<p>\(readme)</p>"),
                                extra: ["description": .string("A made-up lamp for your terminal")], without: ["cover", "avatar"])
            #expect(try await agent.post("/v1/collect", H.collect(id: "\(5000 + n)", raw: raw)).status == 200)
            await Self.settle(agent)
            return try await Self.detail(agent, try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(5000 + n)'").first?[0].integer))
        }
        #expect(try await project(1, "A small lamp that knows when you sleep").root.translation != nil)
        let big = try await project(2, String(repeating: long, count: 5)).root
        #expect(big.translatable == true && big.translation == nil)
    }

    // MARK: - 开关和以前的

    @Test("没选模型、关着时存的不翻也不报错，记着有几条；点「全部翻译」才补，停下就停；GitHub 的老项目不算在里面") func older() async throws {
        let speaker = Speaker(), agent = try await Self.start(speaker, choose: false)
        defer { agent.stop() }
        try await Self.save(agent, Self.thread())
        await Self.settle(agent)
        let first = try await Self.state(agent)
        #expect(first.items == 1 && first.waiting == 0 && first.letters == (Self.root + Self.second + "Who folded the lantern").count, "\(first)")
        #expect(try await Self.act(agent, "fill").status == 428)
        try await Self.use(agent, "words")
        await Self.settle(agent)
        #expect(speaker.asked.isEmpty, "防：一选上模型，以前的全翻了，没先说要多少钱")
        #expect(try await Self.act(agent, "off").status == 200)
        try await Self.save(agent, [T.tweet("200", text: Self.second, lang: "en")], root: "200")
        await Self.settle(agent)
        let off = try await Self.state(agent)
        #expect(!off.on && off.items == 2 && speaker.asked.isEmpty)
        speaker.holding = true
        #expect(try await Self.act(agent, "fill").body["filling"].int == 2)
        try await Self.asked(speaker, 1)
        #expect(try await Self.act(agent, "stop").body["waiting"].int == 0)
        speaker.holding = false
        await Self.settle(agent)
        let paused = try await Self.state(agent)
        #expect(speaker.asked.count == 1 && paused.items == 2, "防：点了停，手上那条接着往下花钱")
        try await Self.act(agent, "fill")
        await Self.settle(agent)
        #expect(try await Self.state(agent) == API.Auto(on: false))
        for id: Int64 in [1, 2] { #expect(try await Self.detail(agent, id).root.translation != nil) }
    }

    @Test("升级以前存的：看一遍记下有几条外文没翻，一条不自己翻；翻过的、中文的、GitHub 的不算") func upgraded() async throws {
        let speaker = Speaker(), clock = TestClock(), old = try await Self.start(speaker, choose: false, clock: clock)
        try await Self.save(old, Self.thread())
        try await Self.save(old, [T.tweet("200", text: "整条都是中文写的", lang: "zh")], root: "200")
        let raw = FakeGitHub.project(name: "lamp", id: "5001", readme: FakeGitHub.readme("<p>A small lamp that knows when you sleep</p>"),
                                     extra: ["description": .string("A made-up lamp for your terminal")], without: ["cover", "avatar"])
        _ = try await old.post("/v1/collect", FakeGitHub.collect(id: "5001", raw: raw))
        // 装回还没有这一样的那个版本。先关了再删：开着的时候删，它自己又把「看过一遍了」写回去
        old.stop(keepLibrary: true)
        try old.sql("DELETE FROM translate_jobs")
        try old.sql("DELETE FROM settings WHERE key LIKE 'translates_%'")
        clock.advance(seconds: 60)
        let agent = try await Self.start(speaker, on: old.library, clock: clock)
        defer { agent.stop() }
        await Self.settle(agent)
        let state = try await Self.state(agent)
        #expect(state.on && state.items == 1 && state.waiting == 0 && speaker.asked.isEmpty, "\(state)")
        try await Self.save(agent, [T.tweet("300", text: Self.second, lang: "en")], root: "300")
        await Self.settle(agent)
        #expect(speaker.asked == [[Self.second]], "以后存的照旧自己翻")
        // 用户自己点着翻完的那条不再算
        for part in ["main", "102"] {
            #expect(try await agent.post(API.path, .object(["id": .int(1), "part": .string(part)]), origin: nil).status == 200)
        }
        #expect(try await Self.state(agent) == API.Auto())
    }

    @Test("在废纸篓里的、标了不给 AI 看的先不翻") func withheld() async throws {
        let speaker = Speaker()
        speaker.holding = true
        let agent = try await Self.start(speaker)
        defer { agent.stop() }
        try await Self.save(agent, [T.tweet("100", text: Self.root, lang: "en")])
        try await Self.asked(speaker, 1)
        let kept = try await Self.save(agent, [T.tweet("200", text: Self.second, lang: "en")], root: "200")
        let binned = try await Self.save(agent, [T.tweet("300", text: Self.second, lang: "en")], root: "300")
        try agent.sql("UPDATE items SET withheld = 1 WHERE id = \(kept)")
        try agent.sql("UPDATE items SET trashed_at = saved_at WHERE id = \(binned)")
        speaker.holding = false
        await Self.settle(agent)
        #expect(speaker.asked == [[Self.root]])
        #expect(try await Self.state(agent).waiting == 0)
    }

    // MARK: - 没翻成

    @Test("没翻成：过 5 分钟、1 小时、6 小时各再来，还不行停下，详情里写着为什么；自己点「翻译」翻成了，评论接着翻完") func fails() async throws {
        let speaker = Speaker(), clock = TestClock(), agent = try await Self.start(speaker, clock: clock)
        defer { agent.stop() }
        speaker.fails = .init(message: "编的：没回内容", reach: .unsure)
        try await Self.save(agent, Self.thread())
        await Self.settle(agent)
        for (n, wait) in [300, 3600, 21600].enumerated() {
            #expect(speaker.asked.count == n + 1)
            #expect(try await Self.detail(agent).auto == .init(phase: .waiting))
            await Self.settle(agent)
            #expect(speaker.asked.count == n + 1, "防：还没到时候就一遍遍问")
            clock.advance(seconds: Double(wait) + 1)
            await Self.settle(agent)
        }
        #expect(try await Self.detail(agent).auto == .init(phase: .failed, problem: "编的：没回内容"))
        #expect(try await Self.state(agent).failed == 1)
        clock.advance(seconds: 100_000)
        await Self.settle(agent)
        #expect(speaker.asked.count == 4, "停下就不再花钱")
        speaker.fails = nil
        let reply = try await agent.post(API.path, .object(["id": .int(1), "part": .string("main")]), origin: nil)
        #expect(reply.status == 200 && reply.body["auto"]["phase"].string == "waiting", "\(reply.body["auto"])")
        await Self.settle(agent)
        #expect(Self.comments(try await Self.detail(agent)).count == 1)
        #expect(try await Self.state(agent) == API.Auto())
    }

    @Test("连不上：整队等着，好了接着翻，不算没翻成；余额不足：整队停住写清为什么，改了模型、点了重试再接上") func stuck() async throws {
        let speaker = Speaker(), agent = try await Self.start(speaker, pace: .init(delays: [60]))
        defer { agent.stop() }
        speaker.fails = .init(message: "连不上", temporary: .offline)
        try await Self.save(agent, [T.tweet("100", text: Self.root, lang: "en")])
        await Self.settle(agent)
        let held = try await Self.state(agent)
        #expect(held.held == "无法连接模型，恢复后自动继续" && held.until != nil && held.waiting == 1 && held.failed == 0, "\(held)")
        speaker.fails = .init(message: "余额不足")
        try await Self.act(agent, "retry")
        await Self.settle(agent)
        let broke = try await Self.state(agent)
        #expect(broke.stopped == "余额不足" && broke.until != nil, "写着几点自己再试：\(broke)")
        #expect(try await Self.detail(agent).auto == .init(phase: .failed, problem: "余额不足"))
        let asked = speaker.asked.count
        try await Self.save(agent, [T.tweet("200", text: Self.second, lang: "en")], root: "200")
        await Self.settle(agent)
        #expect(speaker.asked.count == asked, "防：没钱了还一条条接着问")
        speaker.fails = nil
        try await Self.act(agent, "retry")
        await Self.settle(agent)
        #expect(try await Self.state(agent) == API.Auto())
        #expect(try await Self.detail(agent, 2).root.translation != nil)
    }

    static let silent = AIClient.Failure(message: "编的：等满了没有响应", temporary: .offline, reach: .unsure)

    /// 这几条各记了几回没翻成，等到和 want 一样
    static func tried(_ agent: TestAgent, _ want: [Int64]) async throws {
        var tries: [Int64] = []
        for _ in Patience() {
            await settle(agent)
            tries = try agent.rows("SELECT tries FROM translate_jobs ORDER BY item_id").compactMap { $0[0].integer }
            if tries == want { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(tries == want)
    }

    @Test("有两条总等不到回话：别的照样翻完，记在它们自己头上；没有别的可试了也不一遍遍问，来满几回停下写清为什么") func someSilent() async throws {
        let speaker = Speaker(), clock = TestClock(), agent = try await Self.start(speaker, clock: clock)
        defer { agent.stop() }
        let texts = (1...4).map { "\(Self.root) \($0)" }
        (speaker.holding, speaker.only, speaker.fails) = (true, Set(texts.prefix(2)), Self.silent)
        for (n, text) in texts.enumerated() {
            try await Self.save(agent, [T.tweet("\(n + 1)00", text: text, lang: "en")], root: "\(n + 1)00")
            try await Self.asked(speaker, 1)
        }
        speaker.holding = false
        try await Self.tried(agent, [1, 1, 0, 0])
        #expect(speaker.asked == [0, 0, 1, 2, 3].map { [texts[$0]] }, "防：一条卡住，后面的全等着；两条挨着的来回让，还是全等着")
        let state = try await Self.state(agent)
        #expect(state.waiting == 2 && state.failed == 0 && state.stopped == nil, "\(state)")
        for (n, wait) in [300, 3600, 21600].enumerated() {
            clock.advance(seconds: Double(wait) + 1)
            try await Self.tried(agent, [Int64(n) + 2, Int64(n) + 2, 0, 0])
            #expect(speaker.asked.count == 5 + (n + 1) * 2, "防：只剩它们时没完没了地问，白花钱")
        }
        #expect(try await Self.detail(agent).auto == .init(phase: .failed, problem: "编的：等满了没有响应"))
    }

    @Test("模型整个没有回话：换了别的几条也不通，哪条都不算没翻成，也不停住；好了自己接着翻完") func allSilent() async throws {
        let speaker = Speaker(), clock = TestClock(), agent = try await Self.start(speaker, clock: clock)
        defer { agent.stop() }
        speaker.fails = Self.silent
        for n in 1...4 { try await Self.save(agent, [T.tweet("\(n)00", text: "\(Self.root) \(n)", lang: "en")], root: "\(n)00") }
        try await Self.asked(speaker, 10)
        #expect(try agent.rows("SELECT COUNT(*) FROM translate_jobs WHERE state = 'queued' AND tries = 0")[0][0].integer == 4)
        #expect(try await Self.state(agent).stopped == nil)
        speaker.fails = nil
        for _ in Patience() {
            await Self.settle(agent)
            if try await Self.state(agent) == API.Auto() { break }
            // 好起来那一刻正被换下来的那条，过 5 分钟再翻
            clock.advance(seconds: 301)
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(try await Self.state(agent) == API.Auto())
    }

    @Test("连着三条都没翻成：整队停住，后面的不再白花钱") func most() async throws {
        let speaker = Speaker(), agent = try await Self.start(speaker)
        defer { agent.stop() }
        speaker.babbles = true
        for n in 1...5 { try await Self.save(agent, [T.tweet("\(n)00", text: "\(Self.root) \(n)", lang: "en")], root: "\(n)00") }
        await Self.settle(agent)
        let state = try await Self.state(agent), stopped = state.stopped, now = await agent.agent.library.now()
        #expect(Set(speaker.asked).count == 3 && stopped?.hasPrefix("连续 3 条未能翻译") == true, "\(stopped ?? "没停") \(speaker.asked.count)")
        #expect((state.until?.timeIntervalSince(now) ?? 0) > 3000, "模型答了的，每试一条都花钱：一个钟头以后再试")
    }

    @Test("后台重开：排着的接着翻，关着的照旧关着；接口只认窗口，写错的说清楚") func reopens() async throws {
        let speaker = Speaker()
        speaker.holding = true
        let first = try await Self.start(speaker)
        try await Self.save(first, Self.thread())
        try await Self.asked(speaker, 1)
        first.stop(keepLibrary: true)
        speaker.holding = false
        let second = try await Self.start(speaker, choose: false, on: first.library)
        defer { second.stop() }
        await Self.settle(second)
        #expect(try await Self.detail(second).root.translation != nil)
        #expect(try await second.get(API.auto, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await Self.act(second, "start").status == 400)
    }

    // MARK: - 提示词

    @Test("外文的提示词整理出来就翻好；作者自己给了中文的不问；没选翻译模型的照旧是原文，选了、点了「全部翻译」才补") func prompts() async throws {
        let speaker = Speaker(), boat = PromptTranslateTests.boat, model = PromptModel(.init(boat))
        let askers: [String: any AIAsker] = ["words": speaker, "fake": model]
        let agent = try await TestAgent.start(downloadMedia: false, localAskers: { id, _ in askers[id] }, translates: true)
        defer { agent.stop() }
        try await G.use(agent, "fake")
        let item = try await G.save(agent, [T.tweet("100", text: "今天的一条\n\(boat)", lang: "zh")])
        try await G.gather(agent, item)
        await Self.settle(agent)
        #expect(try await G.list(agent).first?.chinese == nil)
        #expect(speaker.asked.isEmpty)
        #expect(try await Self.state(agent).prompts == 1)
        try await Self.use(agent, "words")
        try await Self.act(agent, "fill")
        await Self.settle(agent)
        #expect(try await G.list(agent).first?.chinese?.text == "译：\(boat)")
        let other = try await G.save(agent, [T.tweet("200", text: "第二条\n\(PromptTranslateTests.light) on a [PAPER BOAT]", lang: "zh")])
        model.now(.init("\(PromptTranslateTests.light) on a [PAPER BOAT]"))
        try await G.gather(agent, other)
        await Self.settle(agent)
        #expect(try await G.list(agent).allSatisfy { $0.chinese != nil }, "防：以后整理出来的还要自己点「中文」")
        #expect(speaker.asked.count == 2)
        #expect(try await Self.state(agent) == API.Auto())
    }
}
