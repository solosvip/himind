import Foundation
import Shared
import Testing
@testable import Agent

// 内存统筹接在两个本地模型上（本地模型统一管理第 03 张，docs/adr/0012）：后台照假装的可用内存（MemoryGate.Reading.pretend）排，
// 向量服务、语音识别服务都是假的（工具/全链路检查/假向量服务.py、假语音识别服务.py），只看外面看得到的：谁的服务起着、回话和状态里写在等谁、转完的文字对。
// 假装 8 GB：一个装着时另一个装不下（6 + 4.5 + 留 2 GB），只能一个一个来。
@Suite struct LocalMemoryTests {
    static let tight = MemoryGate.Reading.pretend(8_000_000_000)

    @Test("内存不够、另一个闲着：点转文字时先卸掉闲着的向量服务，不用排，转完的文字对")
    func idleUnloaded() async throws {
        let (agent, servers) = try await Self.ready(memory: Self.tight)
        defer { agent.stop(); servers.stop() }
        #expect(try await agent.model(.semantic).running, "语义搜索下完试算过一句，闲着、还在内存里")

        let reply = try await agent.startTranscribe()
        #expect(reply.status == 200 && reply.body["waiting_for"] == .null, "闲着的会被卸掉，不用等：\(reply.body)")
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.segments.isEmpty == false)
        #expect(try await !agent.model(.semantic).running, "防：两个一起装进内存")
        #expect(try await agent.model(.asr).running)
    }

    @Test("内存不够、建索引在算：点转文字回话里写在等建索引、详情里也写；建索引这一条算完马上卸掉，轮到转文字，转完的文字对")
    func waitsForIndexing() async throws {
        let (agent, servers) = try await Self.ready(memory: Self.tight)
        defer { agent.stop(); servers.stop() }
        let embedding = agent.library.appending(path: "模型/Tiny-Embedding")
        // 建索引那一回让假向量服务先别回，看完「在等建索引」再放（待定第 136 张同一类）：原来靠「算一条要 3 秒」，
        // 机器挤时从看到它在算到点转文字超过 3 秒，建索引已经算完，回话里就不写在等了
        try Data().write(to: embedding.appending(path: "先别回.txt"))
        let before = try Self.lines(embedding.appending(path: "calls.txt"))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "200", [FakeTweets.tweet("200", text: "新存的一条")]))
        try await Self.until { try Self.lines(embedding.appending(path: "calls.txt")) > before }

        let reply = try await agent.startTranscribe()
        #expect(reply.status == 200 && reply.body["waiting_for"] == .string(SemanticSetup.work), "网页照它弹提示条：\(reply.body)")
        try await Self.until { try await agent.transcript()?.waitingFor == SemanticSetup.work }
        #expect(try await !agent.model(.asr).running, "防：建索引算到一半就把语音识别装进内存")

        try FileManager.default.removeItem(at: embedding.appending(path: "先别回.txt"))
        await agent.agent.transcriber.idle()
        let done = try await agent.transcript()
        #expect(done?.state == .done && done?.segments.isEmpty == false && done?.waitingFor == nil, "\(String(describing: done))")
        #expect(try await !agent.model(.semantic).running, "有人排着：建索引这一条算完马上卸，不等 10 分钟")
        // 新存的那条照样算完了，等排着的都了结再看。不能马上读：转好的文字是新内容，转完那一刻那条视频又排进语义那边（Library.rewriteTranscripts），
        // 本机连跑 5 回那一刻都还剩 1 条。这里转出来的「你好」不到 4 个字、不算一段（Passages.minCharacters），后台看一眼就了结，
        // 平时上面两句的工夫里就完了；机器挤时那一眼晚了，马上读就读到还剩 1 条（待定 79，2026-12-02 本机碰到）
        try await Self.until { try await agent.agent.library.semanticProgress().left == 0 }
    }

    @Test("内存不够、建索引在算：多选转文字的回话里写在等建索引（网页照它弹提示条）")
    func manyWaitsForIndexing() async throws {
        let (agent, servers) = try await Self.ready(memory: Self.tight)
        defer { agent.stop(); servers.stop() }
        let embedding = agent.library.appending(path: "模型/Tiny-Embedding")
        try Data().write(to: embedding.appending(path: "先别回.txt"))
        let before = try Self.lines(embedding.appending(path: "calls.txt"))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "200", [FakeTweets.tweet("200", text: "新存的一条")]))
        try await Self.until { try Self.lines(embedding.appending(path: "calls.txt")) > before }

        let reply = try await agent.post(TranscribeAPI.startMany, .object(["ids": .array([.int(1)])]), origin: nil)
        #expect(reply.status == 200 && reply.body["queued"] == .int(1) && reply.body["waiting_for"] == .string(SemanticSetup.work), "\(reply.body)")
        try FileManager.default.removeItem(at: embedding.appending(path: "先别回.txt"))
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.segments.isEmpty == false)
    }

    @Test("内存不够、转文字在转：后台新存的一条排着建索引，「本地处理」里写在等转文字；转完马上卸掉语音识别，轮到建索引")
    func indexingWaitsForTranscribing() async throws {
        let (agent, servers) = try await Self.ready(memory: Self.tight)
        defer { agent.stop(); servers.stop() }
        let speech = agent.library.appending(path: "模型/Tiny-ASR")
        // 停在转文字上，下面几样都看完了才放行（原来是慢 3 秒：机器忙时还没看，它已经转完、轮到建索引了，2026-12-23 CI）
        let gate = speech.appending(path: "卡住-0.txt")
        try Data().write(to: gate)
        let before = try Self.lines(speech.appending(path: "calls.txt"))  // 下完试转的那一回也记在里面
        #expect(try await agent.startTranscribe().status == 200)
        try await Self.until { try Self.lines(speech.appending(path: "calls.txt")) > before }

        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "200", [FakeTweets.tweet("200", text: "新存的一条")]))
        try await Self.until { try await LocalQueueTests.queue(agent).waitingFor == SpeechSetup.work }
        #expect(try await !agent.model(.semantic).running, "防：转到一半就把向量模型装进内存")
        let process = try await agent.post(LocalModelAPI.process, .object(["ids": .array([.int(2)])]), origin: nil)
        #expect(process.status == 200 && process.body["waiting_for"] == .string(SpeechSetup.work), "点「现在处理」：网页照它弹提示条：\(process.body)")
        #expect(try await LocalQueueTests.change(agent, LocalModelAPI.QueueChange(running: true)).waitingFor == SpeechSetup.work, "点「现在开始」")

        try FileManager.default.removeItem(at: gate)
        await agent.agent.transcriber.idle()
        try await Self.until { try await agent.agent.library.semanticProgress().left == 0 }
        #expect(try await LocalQueueTests.queue(agent).waitingFor == nil)
        #expect(try await !agent.model(.asr).running, "有人排着：这个视频转完马上卸")
        #expect(try await agent.transcript()?.segments.isEmpty == false)
    }

    @Test("内存不够、别的程序在转一个音频文件：别的程序这时要算向量就排着，等这个文件整个转完才换（防：每 30 秒一小段就来回换一次模型，待定第 112 张）")
    func outsideFileWhole() async throws {
        let (agent, servers) = try await Self.ready(memory: Self.tight)
        defer { agent.stop(); servers.stop() }
        let speech = agent.library.appending(path: "模型/Tiny-ASR")
        try SpeechSharingTests.said.encoded().write(to: speech.appending(path: "说的话.json"))
        let key = try await agent.shareTo().key
        let audio = try await SpeechSharingTests.audio()
        let order = Finished()

        let gate = speech.appending(path: "卡住-0.txt")
        try Data().write(to: gate)
        let before = try Self.lines(speech.appending(path: "calls.txt"))
        let heard = Task {
            let reply = try await SpeechSharingTests.ask(agent, key, format: "json", audio)
            await order.add("转文字")
            return reply
        }
        try await Self.until { try Self.lines(speech.appending(path: "calls.txt")) > before }
        let vectors = Task {
            let reply = try await agent.outside("POST", "/v1/embeddings", json: ModelSharingTests.ask(["你好"]), key: key)
            await order.add("算向量")
            return reply
        }
        try await Self.until { await agent.agent.semantic.waitingFor() == SpeechSetup.work }
        try FileManager.default.removeItem(at: gate)

        let text = try await heard.value, vector = try await vectors.value
        #expect(text.status == 200 && text.body["text"].string == SpeechSharingTests.text, "\(text.body)")
        #expect(vector.status == 200 && vector.body["data"].array?.first?["embedding"].array?.count == 4, "\(vector.body)")
        #expect(try Self.lines(speech.appending(path: "calls.txt")) - before == 3, "检查自己的准备：这个文件交了 3 小段")
        let names = await order.names
        #expect(names == ["转文字", "算向量"], "这个文件三小段都转完才轮到算向量：\(names)")
    }

    @Test("内存怎么都不够、只有一个本地模型：照样转（防：永远轮不到）")
    func aloneAlwaysRuns() async throws {
        let (fake, images) = (try FakeModelServer.startSpeech(), try FakeImageServer.start())
        defer { fake.stop(); images.stop() }
        let agent = try await TestAgent.start(speechSources: fake.speechSources(), memory: .pretend(1_000_000_000))
        defer { agent.stop() }
        _ = try await agent.act(.download, .asr)
        _ = try await agent.modelUntil(.asr) { $0.state == .ready }
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        let reply = try await agent.startTranscribe()
        #expect(reply.status == 200 && reply.body["waiting_for"] == .null)
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.segments.isEmpty == false)
    }

    // MARK: - 小工具

    struct Servers {
        let semantic: FakeModelServer
        let speech: FakeModelServer
        let images: FakeImageServer
        func stop() { semantic.stop(); speech.stop(); images.stop() }
    }

    /// 两个本地模型都下好、开着（先下语音识别，再下语义搜索：语义搜索试算时语音识别闲着、被卸掉），「视频转写」选本机模型，
    /// 存好第 1 条（带一个 3 秒有声音的视频），建索引算完
    static func ready(memory: MemoryGate.Reading, searchHold: HoldTimer = .after(MemoryGate.searchHold)) async throws -> (TestAgent, Servers) {
        let servers = Servers(semantic: try FakeModelServer.start(), speech: try FakeModelServer.startSpeech(), images: try FakeImageServer.start())
        let agent = try await TestAgent.start(semanticSources: servers.semantic.sources(), speechSources: servers.speech.speechSources(), memory: memory,
                                              searchHold: searchHold)
        _ = try await agent.act(.download, .asr)
        _ = try await agent.modelUntil(.asr) { $0.state == .ready }
        _ = try await agent.act(.download)
        _ = try await agent.modelUntil(.semantic) { $0.state == .ready && $0.on }
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(servers.images)]))
        await agent.downloaded()
        try await until { try await agent.agent.library.semanticProgress().left == 0 }
        await agent.agent.semanticWorker.idle()
        return (agent, servers)
    }

    /// 几件活先后做完的顺序
    actor Finished {
        private(set) var names: [String] = []
        func add(_ name: String) { names.append(name) }
    }

    /// 文件有几行（没有是 0）
    static func lines(_ file: URL) throws -> Int {
        guard FileManager.default.fileExists(atPath: file.path) else { return 0 }
        return try String(contentsOf: file, encoding: .utf8).split(separator: "\n").count
    }

    /// 等到条件成立
    static func until(_ condition: @Sendable () async throws -> Bool) async throws {
        for _ in Patience() {
            if try await condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)")
        throw CancellationError()
    }
}
