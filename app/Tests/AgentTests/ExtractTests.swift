import Foundation
import Shared
import Testing
@testable import Agent

// 「拆」整条路（知识库第 02 张）：像窗口那样打接口，后台照队伍一个方向一个方向问假的模型，拆出来的存进知识库。内容全是编的。
@Suite struct ExtractTests {
    static let text = "十五克豆子配二百五十克水。滴快了就磨细一点。闷蒸三十秒，新鲜的豆子才需要。"
    static let good = "# 磨粗细看滴得快慢\n## 摘要\n滴快了磨细\n## 做法\n原话：滴快了就磨细一点"

    /// 假的模型：问到哪个方向由 reply 决定回什么；回 nil 就一直不回（等停下）
    final class Model: AIAsker, @unchecked Sendable {
        let name = "假的模型"
        private let lock = NSLock()
        private var questions: [String] = []
        private var held = false
        /// 先不答，放开了才答
        var holding: Bool {
            get { lock.withLock { held } }
            set { lock.withLock { held = newValue } }
        }
        private var answer: @Sendable (_ direction: String, _ nth: Int) -> Result<String, AIClient.Failure>?

        init(_ answer: @escaping @Sendable (String, Int) -> Result<String, AIClient.Failure>? = { _, _ in .success(ExtractTests.good) }) {
            self.answer = answer
        }

        func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> {
            let content = messages.last?.content ?? ""
            let direction = content.components(separatedBy: "\n").first { $0.hasPrefix("拆解方向：") }?.dropFirst(5)
            let (nth, answer) = lock.withLock {
                questions.append(content)
                return (questions.count, self.answer)
            }
            while holding, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
            guard let reply = answer(String(direction ?? ""), nth) else {
                try? await Task.sleep(for: .seconds(600))
                return .failure(.init(message: "停了"))
            }
            return reply
        }

        func now(_ answer: @escaping @Sendable (String, Int) -> Result<String, AIClient.Failure>?) { lock.withLock { self.answer = answer } }

        var asked: [String] { lock.withLock { questions } }
        var directions: [String] {
            asked.compactMap { $0.components(separatedBy: "\n").first { $0.hasPrefix("拆解方向：") }.map { String($0.dropFirst(5)) } }
        }
    }

    struct Run {
        let agent: TestAgent
        let model: Model
        /// 内置的头几个方向：号和名字
        let ids: [String]
        let names: [String]

        var extractor: Extractor { agent.agent.extractor }
        var library: Library { agent.agent.library }
    }

    static func start(_ model: Model = Model(), use: Bool = true, items: [String] = ["101"], on library: URL? = nil,
                      clock: TestClock? = nil) async throws -> Run {
        let agent = try await TestAgent.start(library: library, clock: clock, localAskers: { id, _ in id == "fake" ? model : nil })
        for id in items where library == nil {
            _ = try await agent.post("/v1/collect", FakeTweets.collect(root: id, [FakeTweets.tweet(id, text: text)]))
        }
        await agent.downloaded()
        if use {
            let set = try await agent.post(AIModelAPI.use, .object(["feature": .string("knowledgeSplit"), "model": .string("fake")]), origin: nil)
            #expect(set.status == 200)
        }
        let listed = try await agent.agent.library.knowledgeDirections().directions.filter(\.on)
        try #require(listed.count >= 3)
        return Run(agent: agent, model: model, ids: listed.prefix(3).map(\.id), names: listed.prefix(3).map(\.name))
    }

    static func post(_ run: Run, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await run.agent.post(path, .object(body), origin: nil)
    }

    static func begin(_ run: Run, _ keys: [String] = ["x/101"], _ count: Int = 1) async throws -> [String] {
        let reply = try await post(run, KnowledgeAPI.extract, ["keys": .array(keys.map { .string($0) }),
                                                               "directions": .array(run.ids.prefix(count).map { .string($0) })])
        #expect(reply.status == 200, "\(reply.body)")
        return (reply.body["jobs"].array ?? []).compactMap { $0["id"].string }
    }

    /// 这一件现在的样子
    static func job(_ run: Run, _ key: String = "x/101") async throws -> Knowledge.ExtractJob {
        try #require(try await ExtractDesk(library: run.library, models: run.agent.agent.ai, extractor: run.extractor).jobs(key).jobs.first)
    }

    static func until(_ what: String, _ done: () async throws -> Bool) async throws {
        for _ in Patience() {
            if try await done() { return }
            // 中间要歇一下：几条检查一起空转，会把机器的几个核占满，后台那些不着急的活两分钟都轮不上
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("\(Patience.ranOut)：\(what)")
    }

    @Test("开小窗勾着默认方向；开始以后一个方向问一回，拆出来的存进知识库，进度里看得到几份、花了多少") func splits() async throws {
        let run = try await Self.start()
        defer { run.agent.stop() }
        // 网页认收藏用「来源/编号」：列表那一行要带着编号（防：小窗拿不到号，开不了）
        let row = try await run.agent.send("GET", WindowAPI.items, origin: nil)
        #expect(row.body["items"].array?.first?["source_id"].string == "101")
        let plan = try await Self.post(run, KnowledgeAPI.extractPlan, ["keys": .array([.string("x/101")])])
        #expect(plan.status == 200 && plan.body["cannot"] == .null && plan.body["checked"].array?.isEmpty == false)
        let ids = try await Self.begin(run, ["x/101"], 2)
        #expect(ids.first?.hasPrefix("j") == true)
        await run.extractor.idle()
        let job = try await Self.job(run)
        #expect(job.state == .done && job.made?.map(\.entries) == [1, 1] && job.spent?.asks == 2, "\(job)")
        #expect(run.model.directions == Array(run.names.prefix(2)))
        #expect(run.model.asked.allSatisfy { $0.contains(Self.text) })
        let had = try await run.library.extractHad("x/101")
        // 同一秒里存下的两份谁先谁后不一定，照方向认
        let bare = had.filter { $0.says == nil }.map(\.direction)
        #expect(had.map(\.entries) == [1, 1] && job.made?.last?.says == nil && bare == [run.ids[1]], "有自己一页的方向只数几份：\(had)")
        let listed = try await run.agent.send("GET", KnowledgeAPI.extract, origin: nil)
        #expect(listed.body["jobs"].array?.first?["state"].string == "done")
        // 插件、别的网页带着 Origin 打过来的不收
        #expect(try await run.agent.send("GET", KnowledgeAPI.extract).status == 403)
        // 推文没有标题，名字只取正文第一行（防：整条推文塞进进度窗口和提示条）
        _ = try await run.agent.post("/v1/collect", FakeTweets.collect(root: "102", [FakeTweets.tweet("102", text: "先说这一句。\n\n后面还有好几段。")]))
        let long = try #require(try await run.library.extractItem("x/102"))
        #expect(try await run.library.extractName(long)?.title == "先说这一句。")
    }

    @Test("后台半路停了，重开只接着问没问完的：问过的那个方向不再问") func resumesAfterRestart() async throws {
        let first = Model { _, nth in nth == 1 ? .success(Self.good) : nil }
        let run = try await Self.start(first)
        _ = try await Self.begin(run, ["x/101"], 3)
        try await Self.until("问到第二个方向") { first.asked.count == 2 }
        await run.extractor.stop()
        run.agent.stop(keepLibrary: true)

        let again = try await Self.start(on: run.agent.library)
        defer { again.agent.stop() }
        await again.extractor.idle()
        try await Self.until("接着拆完") { try await Self.job(again).state == .done }
        #expect(again.model.directions == Array(run.names.dropFirst().prefix(2)))
        #expect(try await Self.job(again).made?.count == 3)
    }

    @Test("模型太忙：写着几点接着做，整队等着；到时候自己接上，点重试马上接上") func waitsWhenBusy() async throws {
        let model = Model { _, nth in nth == 1 ? .failure(.init(message: "太频繁了", temporary: .busy, wait: 600)) : .success(Self.good) }
        let run = try await Self.start(model, items: ["101", "102"])
        defer { run.agent.stop() }
        let ids = try await Self.begin(run, ["x/101", "x/102"])
        await run.extractor.idle()
        let held = try await Self.job(run)
        #expect(held.state == .queued && held.waits == "模型繁忙，稍后自动继续", "\(held)")
        #expect((held.until?.timeIntervalSinceNow ?? 0) > 500)
        #expect(model.asked.count == 1, "忙的时候后面那一件也不问")
        #expect(try await Self.post(run, KnowledgeAPI.extractRetry, ["id": .string(ids[0])]).status == 200)
        await run.extractor.idle()
        #expect(try await Self.job(run).state == .done)
        #expect(try await Self.job(run, "x/102").state == .done)

        model.now { _, nth in nth == 4 ? .failure(.init(message: "太频繁了", temporary: .busy, wait: 0.2)) : .success(Self.good) }
        _ = try await Self.begin(run)
        try await Self.until("到时候自己接上") { try await Self.job(run).state == .done && model.asked.count == 5 }
    }

    @Test("没选模型开不了始，写清去哪选；密钥不对整队停住、后面的不问，改好点重试接上") func stopsForTheUser() async throws {
        let none = try await Self.start(use: false)
        defer { none.agent.stop() }
        let plan = try await Self.post(none, KnowledgeAPI.extractPlan, ["keys": .array([.string("x/101")])])
        #expect(plan.body["cannot"].string == Extractor.noModel)
        let refused = try await Self.post(none, KnowledgeAPI.extract, ["keys": .array([.string("x/101")]), "directions": .array([.string(none.ids[0])])])
        #expect(refused.status == 409 && refused.body["error"].string == Extractor.noModel, "\(refused.body)")

        let model = Model { _, _ in .failure(.init(message: "密钥不对")) }
        let run = try await Self.start(model, items: ["101", "102"])
        defer { run.agent.stop() }
        let ids = try await Self.begin(run, ["x/101", "x/102"])
        await run.extractor.idle()
        let second = try await Self.job(run, "x/102")
        #expect(second.state == .queued && second.why == "密钥不对" && second.ahead == 1, "\(second)")
        #expect(model.asked.count == 1)
        model.now { _, _ in .success(Self.good) }
        _ = try await Self.post(run, KnowledgeAPI.extractRetry, ["id": .string(ids[0])])
        await run.extractor.idle()
        #expect(try await Self.job(run).state == .done)
        #expect(try await Self.job(run, "x/102").state == .done)
    }

    @Test("两回都读不懂：这个方向记没拆成，原话点得开；连着三回就停下整队") func unreadable() async throws {
        let model = Model { _, _ in .success("好的，我来看看。") }
        let run = try await Self.start(model, items: ["101", "102"])
        defer { run.agent.stop() }
        let ids = try await Self.begin(run, ["x/101", "x/102"], 3)
        await run.extractor.idle()
        let job = try await Self.job(run)
        #expect(job.state == .failed && job.why == "无法识别 AI 的回复" && job.missed?.count == 3 && job.missed?.first?.heard == true, "\(job)")
        #expect(model.asked.count == 6, "三个方向各问两回，第二件没问")
        #expect(try await Self.job(run, "x/102").why == "连续 3 次拆解失败：无法识别 AI 的回复")
        let heard = try await run.agent.send("GET", "\(KnowledgeAPI.extractHeard)?id=\(ids[0])&direction=\(run.ids[0])", origin: nil)
        #expect(heard.body["text"].string == "好的，我来看看。")
    }

    @Test("视频还没转成文字：小窗先说一声，开始后先转，转完接着拆，转出来的话给到 AI") func transcribesFirst() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let run = try await Self.start(items: [])
        defer { run.agent.stop() }
        _ = try await run.agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await run.agent.downloaded()
        _ = try await run.agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        let plan = try await Self.post(run, KnowledgeAPI.extractPlan, ["keys": .array([.string("x/100")])])
        #expect(plan.body["note"].string == "这条视频还没转成文字，开始后先转成文字，再拆解", "\(plan.body)")
        _ = try await run.agent.post("/v1/collect", FakeTweets.collect(root: "101", [FakeTweets.tweet("101", text: Self.text)]))
        let both = try await Self.post(run, KnowledgeAPI.extractPlan, ["keys": .array([.string("x/101"), .string("x/100")])])
        #expect(both.body["note"].string == "其中有视频还没转成文字，开始后先转成文字，再拆解", "\(both.body)")
        _ = try await Self.begin(run, ["x/100"])
        try await Self.until("转完文字接着拆完") {
            await run.agent.agent.transcriber.idle()
            await run.extractor.wake()
            await run.extractor.idle()
            return try await Self.job(run, "x/100").state == .done
        }
        #expect(run.model.asked.count == 1 && run.model.asked.first?.contains("第 1 段") == true)
        #expect(try await Self.job(run, "x/100").unheard == nil)
    }

    @Test("停下：拆好的留着，后面那一件接着做；重试接着拆剩下的方向") func cancels() async throws {
        let model = Model { _, nth in nth == 2 ? nil : .success(Self.good) }
        let run = try await Self.start(model, items: ["101", "102"])
        defer { run.agent.stop() }
        let ids = try await Self.begin(run, ["x/101", "x/102"], 2)
        try await Self.until("问到第二个方向") { model.asked.count == 2 }
        #expect(try await Self.post(run, KnowledgeAPI.extractCancel, ["id": .string(ids[0])]).status == 200)
        try await Self.until("后面那一件做完") { try await Self.job(run, "x/102").state == .done }
        let stopped = try await Self.job(run)
        #expect(stopped.state == .canceled && stopped.made?.count == 1, "\(stopped)")
        #expect(try await run.library.extractHad("x/101").count == 1)
        _ = try await Self.post(run, KnowledgeAPI.extractRetry, ["id": .string(ids[0])])
        await run.extractor.idle()
        #expect(try await Self.job(run).made?.count == 2)
        #expect(model.directions.last == run.names[1])
    }

    @Test("试跑：和真拆一样核对原话，回拆成什么样；知识库里一份不多") func tries() async throws {
        let model = Model { _, _ in .success(Self.good + "\n\n# 凭空的一份\n## 做法\n原话：冷水泡一夜") }
        let run = try await Self.start(model)
        defer { run.agent.stop() }
        let started = try await Self.post(run, KnowledgeAPI.extractTry, ["key": .string("x/101"), "body": .string("只拆做法。")])
        let id = try #require(started.body["id"].string)
        #expect(id.hasPrefix("t"))
        var seen: TestAgent.Reply?
        try await Self.until("试跑做完") {
            seen = try await run.agent.send("GET", "\(KnowledgeAPI.extractTry)?id=\(id)&wait=1", origin: nil)
            return seen?.body["state"].string != "running"
        }
        #expect(seen?.body["state"].string == "done" && seen?.body["entries"].array?.isEmpty == false, "\(String(describing: seen?.body))")
        #expect(seen?.body["dropped"].array?.first?["text"].string == "冷水泡一夜")
        #expect(model.asked.first?.contains("只拆做法。") == true)
        #expect(try await run.library.extractHad("x/101").isEmpty)
        #expect(try await run.library.listedExtracts().isEmpty)
    }

    @Test("一百件排着，再开一件也马上有回话") func staysQuickWithAQueue() async throws {
        let run = try await Self.start(Model { _, _ in nil }, items: ["101", "102"])
        defer { run.agent.stop() }
        for id in 200..<300 {
            let capture = try FakeTweets.capture(FakeTweets.collect("save", root: String(id), [FakeTweets.tweet(String(id), text: Self.text)]))
            _ = try await run.library.collect(capture)
        }
        _ = try await Self.begin(run, (200..<300).map { "x/\($0)" })
        let ruler = try MachineRuler()
        var took: [Double] = []
        for key in ["x/101", "x/102", "x/101"] {
            let began = ContinuousClock.now
            _ = try await Self.begin(run, [key])
            took.append(Double((ContinuousClock.now - began) / .milliseconds(1)))
        }
        let median = took.sorted()[1]
        if case .slow(let allowed) = MachineRuler.judge(median, limit: 300, ruler: try ruler.measure()) {
            Issue.record("排着一百件时开始要 \(median) ms，照这台机器的快慢折算后上限 \(allowed) ms")
        }
    }

    final class Eye: PictureReading, @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var read: Int { lock.withLock { count } }

        func read(_ file: URL) async throws -> String {
            lock.withLock { count += 1 }
            return "图上写着：磨细一点"
        }
    }

    @Test("图里的字认一回就记下，再拆不重认；认出来的接在那张图下面给 AI") func keepsPictureText() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let run = try await Self.start(items: [])
        defer { run.agent.stop() }
        let tweet = ListFixtures.tweet("101", media: [ListFixtures.photo(images.url("/photo/600x400.jpg"), width: 600, height: 400)])
        _ = try await run.agent.post("/v1/collect", FakeTweets.collect(root: "101", [tweet]))
        await run.agent.downloaded()
        let item = try #require(try await run.library.extractItem("x/101"))
        let eye = Eye()
        let pictures = ExtractPictures(library: run.library, reader: eye)
        #expect(try await pictures.read(item, going: { true }) == 0)
        #expect(try await pictures.read(item, going: { true }) == 0)
        #expect(eye.read == 1)
        #expect(try await run.library.extractSource(item).body.contains("图上写着：磨细一点"))
    }

    @Test("自己拖进来的图片也认里面的字，一样只认一回；没有字的写明「图里没有字」，不去问") func ownPictures() async throws {
        let run = try await Self.start(items: [])
        defer { run.agent.stop() }
        let note = try await Self.picture(run.agent, "便签.jpg"), plain = try await Self.picture(run.agent, "色块.jpg", width: 80), eye = Eye()
        let pictures = ExtractPictures(library: run.library, reader: eye)
        for _ in 0..<2 { #expect(try await pictures.read(note.id, going: { true }) == 0) }
        #expect(eye.read == 1)
        #expect(try await run.library.extractSource(note.id).body == "便签.jpg\n\n〔图 1〕\n图上写着：磨细一点")
        let plainID = try await Self.begin(run, [plain.key], 2)
        try await Self.until("色块做完") { try await Self.job(run, plain.key).state == .done }
        let done = try await Self.job(run, plain.key)
        #expect(plainID.count == 1 && done.nothing?.map(\.why) == ["图里没有字", "图里没有字"] && run.model.asked.isEmpty, "\(done)")
        _ = try await Self.begin(run, [note.key])
        try await Self.until("便签做完") { try await Self.job(run, note.key).state == .done }
        #expect(run.model.asked.count == 1 && run.model.asked.first?.contains("〔图 1〕\n图上写着：磨细一点") == true, "\(run.model.asked)")
    }

    /// 拖进来一张图：收藏号、「来源/编号」。几张要写不一样的宽，一模一样的认成同一条
    static func picture(_ agent: TestAgent, _ name: String, width: Int = 64) async throws -> (id: Int64, key: String) {
        let id = try await LocalFilesTests.added(agent, name, try #require(FakeImageServer.image(width, 48, .jpeg))).id
        return (id, try #require(try await agent.agent.library.extractName(id)?.key))
    }
}
