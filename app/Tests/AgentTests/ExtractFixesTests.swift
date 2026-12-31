import Foundation
import Shared
import Testing
@testable import Agent

// 「拆」合进主线以后审出来的几处（知识库第 02 张）：白花钱的、会弄错的、会卡住的。内容全是编的。
@Suite struct ExtractFixesTests {
    typealias Extract = ExtractTests

    @Test("长的分几回问，后一段碰上忙：等过以后从没问成的那段接着问，前面的不再花钱") func keepsAnsweredParts() async throws {
        let model = Extract.Model { _, nth in nth == 2 ? .failure(.init(message: "太频繁了", temporary: .busy, wait: 0.2)) : .success(Extract.good) }
        let run = try await Extract.start(model, items: [])
        defer { run.agent.stop() }
        let filler = String(repeating: "磨", count: 20_000)
        let long = ["甲", "乙"].map { filler + "\($0)的记号" + filler }.joined(separator: "\n\n")
        _ = try await run.agent.post("/v1/collect", FakeTweets.collect(root: "101", [FakeTweets.tweet("101", text: long)]))
        await run.agent.downloaded()
        _ = try await Extract.begin(run)
        try await Extract.until("等过以后拆完") { try await Extract.job(run).state == .done }
        #expect(model.asked.count == 3, "问了 \(model.asked.count) 回")
        #expect(model.asked.filter { $0.contains("甲的记号") }.count == 1)
        #expect(model.asked.filter { $0.contains("乙的记号") }.count == 2)
    }

    @Test("问到一半不用这个模型了：它没问成的不算数，写没选模型，不写它的原因；选回来接着拆完") func switched() async throws {
        let model = Extract.Model { _, _ in .failure(.init(message: "密钥不对")) }
        model.holding = true
        let run = try await Extract.start(model)
        defer { run.agent.stop() }
        _ = try await Extract.begin(run)
        try await Extract.until("正在问") { model.asked.count == 1 }
        func use(_ model: JSONValue) async throws {
            let set = try await run.agent.post(AIModelAPI.use, .object(["feature": .string("knowledgeSplit"), "model": model]), origin: nil)
            #expect(set.status == 200, "\(set.body)")
        }
        try await use(.null)
        model.holding = false
        await run.extractor.idle()
        let off = try await Extract.job(run)
        #expect(off.state == .queued && off.why == Extractor.noModel, "\(off)")
        model.now { _, _ in .success(Extract.good) }
        try await use(.string("fake"))
        try await Extract.until("接着拆完") { try await Extract.job(run).state == .done }
        #expect(model.asked.count == 2)
    }

    @Test("在最近删除里的那条轮到时记成停下、写明原因；恢复以后点重试接着拆") func stopsForTheTrashed() async throws {
        let model = Extract.Model { _, _ in nil }
        let run = try await Extract.start(model, items: ["101", "102"])
        defer { run.agent.stop() }
        let ids = try await Extract.begin(run, ["x/101", "x/102"])
        try await Extract.until("头一件问着") { model.asked.count == 1 }
        let second = try #require(try await run.library.extractItem("x/102"))
        let trashed = try await run.agent.post(TrashAPI.trash, .object(["ids": .array([.int(second)]), "trashed": .bool(true)]), origin: nil)
        #expect(trashed.status == 200, "\(trashed.body)")
        #expect(try await Extract.post(run, KnowledgeAPI.extractCancel, ["id": .string(ids[0])]).status == 200)
        await run.extractor.idle()
        #expect(try await run.library.openExtracts().isEmpty, "不能一直排着")
        let listed = try #require(try await run.library.extractJob(item: second))
        #expect(listed.state == .canceled && listed.why == Extractor.trashed, "\(listed)")

        model.now { _, _ in .success(Extract.good) }
        _ = try await run.agent.post(TrashAPI.trash, .object(["ids": .array([.int(second)]), "trashed": .bool(false)]), origin: nil)
        #expect(try await Extract.post(run, KnowledgeAPI.extractRetry, ["id": .string(ids[1])]).status == 200)
        try await Extract.until("接着拆完") { try await Extract.job(run, "x/102").state == .done }
    }

    /// 认图时让外面做点事
    final class Pausing: PictureReading, @unchecked Sendable {
        var during: @Sendable () async -> Void = {}
        func read(_ file: URL) async throws -> String {
            await during()
            return "图上写着：磨细一点"
        }
    }

    @Test("认图那一步点了停下：就是停下，一回也不问") func stopsWhileReadingPictures() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let model = Extract.Model()
        let run = try await Extract.start(model, items: [])
        defer { run.agent.stop() }
        let tweet = ListFixtures.tweet("101", media: [ListFixtures.photo(images.url("/photo/600x400.jpg"), width: 600, height: 400)])
        _ = try await run.agent.post("/v1/collect", FakeTweets.collect(root: "101", [tweet]))
        await run.agent.downloaded()
        let item = try #require(try await run.library.extractItem("x/101"))
        let job = try await run.library.addExtract(item, directions: Array(run.ids.prefix(2)))
        let reader = Pausing()
        let extractor = Extractor(library: run.library, models: run.agent.agent.ai, reader: reader, transcribe: { _ in })
        reader.during = { [id = job.id] in try? await extractor.cancel(id) }
        await extractor.wake()
        await extractor.idle()
        #expect(try await run.library.extractJob(job.id)?.state == .canceled)
        #expect(model.asked.isEmpty)
        await extractor.stop()
    }

    final class Sized: PictureReading, @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var read: Int { lock.withLock { count } }

        func read(_ file: URL) async throws -> String {
            lock.withLock { count += 1 }
            return "图上写着：\(try Data(contentsOf: file).count) 号图"
        }
    }

    @Test("重新抓取时前面插进一张图：认过的字跟着图走、不重认，只认新的那张") func pictureTextFollowsThePicture() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let run = try await Extract.start(items: [])
        defer { run.agent.stop() }
        let photo = { (width: Int64, height: Int64) in
            ListFixtures.photo(images.url("/photo/\(width)x\(height).jpg"), width: width, height: height)
        }
        let first = photo(600, 400), second = photo(300, 900), added = photo(800, 800)
        _ = try await run.agent.post("/v1/collect", FakeTweets.collect(root: "101", [ListFixtures.tweet("101", media: [first, second])]))
        await run.agent.downloaded()
        let item = try #require(try await run.library.extractItem("x/101"))
        let eye = Sized()
        let pictures = ExtractPictures(library: run.library, reader: eye)
        _ = try await pictures.read(item, going: { true })
        #expect(eye.read == 2)
        let before = try await run.library.extractSource(item).body.components(separatedBy: "\n").filter { $0.contains("号图") }
        #expect(before.count == 2)

        let again = FakeTweets.collect("refresh", root: "101", [ListFixtures.tweet("101", media: [added, first, second])])
        #expect(try await run.agent.post("/v1/collect", again).body["status"].string == "updated")
        await run.agent.downloaded()
        _ = try await pictures.read(item, going: { true })
        #expect(eye.read == 3)
        let after = try await run.library.extractSource(item).body.components(separatedBy: "\n").filter { $0.contains("号图") }
        #expect(after.count == 3 && Array(after.dropFirst()) == before, "\(before) → \(after)")
    }

    @Test("只有链接、还没有内容的收藏：打开小窗就写明；几条一起的不全是就不拦") func saysBeforeStarting() async throws {
        let run = try await Extract.start(items: ["101", "102"])
        defer { run.agent.stop() }
        try run.agent.sql("UPDATE items SET needs_completion = 1 WHERE source_id = '102'")
        let plan = try await Extract.post(run, KnowledgeAPI.extractPlan, ["keys": .array([.string("x/102")])])
        #expect(plan.body["cannot"].string == "这条收藏目前只有链接，还没有内容", "\(plan.body)")
        let both = try await Extract.post(run, KnowledgeAPI.extractPlan, ["keys": .array([.string("x/102"), .string("x/101")])])
        #expect(both.status == 200 && both.body["cannot"] == .null, "\(both.body)")
    }

    @Test("试跑可以带着设置里还没存的「沉淀到知识树」：开着带说法那几条，关着不带") func triesWithTheUnsavedSwitch() async throws {
        let model = Extract.Model()
        let run = try await Extract.start(model)
        defer { run.agent.stop() }
        for (settles, nth) in [(true, 1), (false, 2)] {
            let body: [String: JSONValue] = ["key": .string("x/101"), "body": .string("只拆做法。"), "settles": .bool(settles)]
            #expect(try await Extract.post(run, KnowledgeAPI.extractTry, body).status == 200)
            try await Extract.until("问出去") { model.asked.count == nth }
        }
        #expect(model.asked.first?.contains("## 说法") == true && model.asked.last?.contains("## 说法") == false)
    }

    @Test("接口说太长了、回话到了上限：归「短一点就行」，拆的时候对半分开再问") func tellsTooLongApart() async throws {
        #expect(AIClient.reach(status: 413, said: "") == .shorter)
        #expect(AIClient.reach(status: 400, said: "maximum context length is 8192 tokens") == .shorter)
        #expect(AIClient.reach(status: 400, said: "unknown field") == .unsure && AIClient.reach(status: 401, said: "too long") == .everything)
        #expect(LocalExchangeWords.tooLong("Claude Code").reach == .shorter)
        let server = try HTTPServer(port: 0, maxBodyBytes: 1 << 20) { _ in
            let json = #"{"choices":[{"message":{"content":"半截"},"finish_reason":"length"}]}"#
            return Response(status: 200, headers: [("Content-Type", "application/json")], body: Data(json.utf8))
        }
        server.start()
        defer { server.stop() }
        let messages = [AIClient.Message(role: "user", content: "问")]
        let client = AIClient(network: .ephemeral, pace: .once), url = "http://127.0.0.1:\(server.port)/v1"
        let reply = await client.ask(url: url, model: "m", key: nil, messages: messages, long: true)
        guard case .failure(let failure) = reply else { throw Rejection(status: 500, message: "半截的不能算问成") }
        #expect(failure.reach == .shorter)
    }

    @Test("接口报的花费不像个价钱（太大、负数）当没报，后台不退出") func ignoresAbsurdCosts() async throws {
        let replies = ["0.000123", "1e300", "-1", "1000.5"]
        let lock = NSLock()
        nonisolated(unsafe) var at = 0
        let server = try HTTPServer(port: 0, maxBodyBytes: 1 << 20) { _ in
            let cost = lock.withLock {
                defer { at += 1 }
                return replies[at]
            }
            let json = #"{"choices":[{"message":{"content":"好"}}],"usage":{"cost":\#(cost)}}"#
            return Response(status: 200, headers: [("Content-Type", "application/json")], body: Data(json.utf8))
        }
        server.start()
        defer { server.stop() }
        let client = AIClient(network: .ephemeral, pace: .once)
        var costs: [Int64?] = []
        for _ in replies {
            let url = "http://127.0.0.1:\(server.port)/v1"
            let reply = try await client.ask(url: url, model: "m", key: nil, messages: [.init(role: "user", content: "问")], long: true).get()
            costs.append(reply.cost)
        }
        #expect(costs == [123, nil, nil, nil], "\(costs)")
    }

    @Test("刚收工的那一下又开始一件：等的人等到这一件做完（防：被收工的那一趟提前放走，量到还没拆的样子）") func idleWaitsForTheNextRun() async throws {
        let run = try await ExtractTests.start()
        defer { run.agent.stop() }
        let item = try #require(try await run.library.extractItem("x/101"))
        for nth in 1...80 {
            // 空的一趟，前后脚真的开始一件：两趟错开的工夫每回不一样，总有几回正好撞上收工那一下
            await run.extractor.wake()
            for _ in 0..<(nth % 5) { await Task.yield() }
            let id = try await run.library.addExtract(item, directions: [run.ids[0]]).id
            await run.extractor.carryOn()
            await run.extractor.idle()
            let state = try await run.library.extractJob(id)?.state
            try #require(state == .done, "第 \(nth) 回")
        }
    }
}
