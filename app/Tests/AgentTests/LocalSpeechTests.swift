import Foundation
import Shared
import Testing
@testable import Agent

// 本地语音识别（视频转文字第 03 张）：设置「本地模型」里第二行的下载、打开、删掉，和「视频转写」选了本机模型时怎么转。
// 下载对着本机的假下载源（FakeModelServer.startSpeech），语音识别服务用假的（工具/全链路检查/假语音识别服务.py：照模型文件夹里的
// 「说的话.json」回，每回交来的记进 calls.txt），绝不连真的 PyPI、魔搭，不加载真模型。视频是 FakeTalk 那段 3 秒有声音的。
@Suite struct LocalSpeechTests {
    /// 假语音识别服务记下的一回：交来的正文，加上声音有几秒、文件在不在
    struct Call: Decodable, Equatable {
        var language: String?
        var chunk_seconds: Double
        var max_tokens: Int
        var repetition_penalty: Double
        var piece: Int
        var seconds: Double
        var exists: Bool
    }

    @Test("复读收成一回：1～20 个字连着重复 4 回以上、合起来超过 30 个字的只留一回；「谢谢谢谢」这种短的、重复不到 4 回的照留")
    func collapse() {
        let looped = String(repeating: "我们走吧，", count: 40)
        #expect(LocalSpeech.collapse("开头。" + looped + "结尾") == "开头。我们走吧，结尾", "防：有音乐、尖叫的段落复读出几万字")
        #expect(LocalSpeech.collapse("谢谢谢谢大家") == "谢谢谢谢大家")
        #expect(LocalSpeech.collapse("哈哈哈哈哈哈哈哈") == "哈哈哈哈哈哈哈哈", "8 个字不到 30：照留")
        #expect(LocalSpeech.collapse(String(repeating: "哈", count: 40)) == "哈")
        #expect(LocalSpeech.collapse("好的好的好的") == "好的好的好的", "只重复了 3 回")
        #expect(LocalSpeech.collapse("Go! " + String(repeating: "Go! ", count: 12)) == "Go! ", "英文一样")
        #expect(LocalSpeech.collapse(String(repeating: "哈哈哈哈好", count: 7) + "。") == "哈哈哈哈好。", "防：复读的那句里头有短叠字，先撞上叠字就跳过去、整句收不掉")
        #expect(LocalSpeech.collapse("嗯，" + String(repeating: "对对对对", count: 2)) == "嗯，对对对对对对对对", "8 个字的叠字照留")
    }

    @Test("声音转成语音识别要的样子：16000 Hz、单声道、float32 的裸数据，3 秒的声音 3 秒")
    func audio() async throws {
        let folder = TestTemp.root.appending(path: "himind-pcm-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let video = folder.appending(path: "talk.mp4")
        try await FakeTalk.clip.value.write(to: video)
        let chunk = try #require(try await AudioChunks.split(video, every: 600, into: folder).first)
        let pcm = folder.appending(path: "1.f32")
        let seconds = try SpeechAudio.write(chunk.file, to: pcm)
        #expect(abs(seconds - 3) < 0.2, "\(seconds)")
        let data = try Data(contentsOf: pcm)
        #expect(data.count == Int((seconds * 16000).rounded()) * 4)
        let samples = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        #expect(samples.contains { abs($0) > 0.01 } && samples.allSatisfy { abs($0) <= 1.01 }, "有声音、没溢出")
        #expect(throws: SpeechAudio.Failure.self) { try SpeechAudio.write(folder.appending(path: "没有.m4a"), to: pcm) }
    }

    @Test("下载本地语音识别：装 MLX 和库、下模型、起语音识别服务试转一秒钟静音，成了自动打开；选本机模型转文字：先判断语言再带上它转，复读收掉、没人说话的段不要")
    func downloadsAndTranscribes() async throws {
        let (fake, images) = (try FakeModelServer.startSpeech(), try FakeImageServer.start())
        defer { fake.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 600, speechSources: fake.speechSources())
        defer { agent.stop() }
        #expect(try await agent.model(.asr).state == .none)
        #expect(try await agent.model(.semantic).state == .none, "两行都列着")

        _ = try await agent.act(.download, .asr)
        let ready = try await agent.modelUntil(.asr) { $0.state == .ready }
        #expect(ready.on && ready.progress == 100 && ready.bytes > 0)
        #expect(fake.calls.contains { $0.hasPrefix("pip install") && $0.contains(FakeModelServer.pinned(FakeModelServer.speechPackages)) }, "\(fake.calls)")
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: "运行环境/语音识别/bin/python").path), "库装在它自己的 venv 里")
        let model = agent.library.appending(path: "模型/Tiny-ASR")
        #expect(try Data(contentsOf: model.appending(path: "model.safetensors")) == fake.files["model.safetensors"])
        let checked = try calls(model)
        #expect(checked.count == 1 && checked[0].language == "Chinese" && abs(checked[0].seconds - 1) < 0.01, "试转的是一秒钟静音：\(checked)")
        #expect(try await agent.model(.semantic).state == .none, "只下了这一个")

        // 选本机模型：下好、开着就算设好
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        let picked = try await agent.transcribeSettings()
        #expect(picked.ready && picked.missing == nil, "\(picked)")
        // 头一段是音乐（没人说话），第二段复读，第三段照常
        let said: [[String: Any]] = [
            ["start": 0, "end": 1, "text": "", "language": NSNull()],
            ["start": 1, "end": 2, "text": String(repeating: "大家好，", count: 12), "language": "Chinese"],
            ["start": 2, "end": 3, "text": " 谢谢谢谢 ", "language": "Chinese"],
        ]
        try JSONSerialization.data(withJSONObject: said).write(to: model.appending(path: "说的话.json"))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()

        let done = try await agent.transcript()
        #expect(done == ItemDetail.Transcript(state: .done, progress: 1, segments: [
            .init(start: 1, end: 2, text: "大家好，"), .init(start: 2, end: 3, text: "谢谢谢谢"),
        ], models: .init(transcribed: LocalSpeech.label)), "记着是本机模型转的（待定第 29 张）：\(String(describing: done))")
        let heard = try calls(model).dropFirst()
        #expect(heard.map(\.language) == [nil, nil, "Chinese", "Chinese", "Chinese"], "防：不告诉语言就转全片（会把中文翻成英文）：\(heard)")
        #expect(heard.map(\.piece) == [0, 1, 0, 1, 2], "一回交一段：先听到头一段有人说话的（第 2 段），再带上语言从头一段一段转：\(heard)")
        #expect(heard.allSatisfy { $0.max_tokens == 400 && $0.repetition_penalty == 1.1 && $0.chunk_seconds == 30 }, "每段限字数、加少重复：\(heard)")
        #expect(heard.allSatisfy { $0.exists && abs($0.seconds - 3) < 0.2 }, "交的是这 3 秒声音：\(heard)")
    }

    @Test("报不出语言（开头 2 分钟都没人说话）：转全片时不带语言；语音识别服务出错：说原因、能重试")
    func noLanguage() async throws {
        let (fake, images) = (try FakeModelServer.startSpeech(), try FakeImageServer.start())
        defer { fake.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 600, speechSources: fake.speechSources())
        defer { agent.stop() }
        _ = try await agent.act(.download, .asr)
        _ = try await agent.modelUntil(.asr) { $0.state == .ready }
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        let model = agent.library.appending(path: "模型/Tiny-ASR")
        let said: [[String: Any]] = (0..<6).map { ["start": $0, "end": $0 + 1, "text": $0 == 5 ? "嗯" : "", "language": NSNull()] }
        try JSONSerialization.data(withJSONObject: said).write(to: model.appending(path: "说的话.json"))
        try Data().write(to: model.appending(path: "转不成.txt"))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()

        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        let failed = try await agent.transcript()
        #expect(failed?.state == .failed && failed?.error?.hasPrefix("语音识别失败") == true, "\(String(describing: failed))")

        try FileManager.default.removeItem(at: model.appending(path: "转不成.txt"))
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.segments == [.init(start: 5, end: 6, text: "嗯")])
        let heard = try calls(model).dropFirst()
        #expect(heard.allSatisfy { $0.language == nil }, "防：报不出来时乱带一个：\(heard)")
        #expect(heard.map(\.piece) == [0, 1, 2, 3, 0, 1, 2, 3, 4, 5], "听语言最多看 \(LocalSpeech.lookForSpeech) 段，转的时候每段都交：\(heard)")
    }

    @Test("关掉、删掉本地语音识别：选着本机模型的不算设好、点「转写」说它关着或没下、排着的等着；再打开，排着的接着转")
    func offAndBack() async throws {
        let (fake, images) = (try FakeModelServer.startSpeech(), try FakeImageServer.start())
        defer { fake.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 600, speechSources: fake.speechSources())
        defer { agent.stop() }
        _ = try await agent.act(.download, .asr)
        _ = try await agent.modelUntil(.asr) { $0.state == .ready }
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, when: .downloaded, engine: .local)
        _ = try await agent.act(.off, .asr)
        #expect(try await agent.transcribeSettings().missing == TranscribeAPI.localOff)
        #expect(try await agent.startTranscribe().body["error"].string == TranscribeAPI.localOff, "关着时点「转文字」：说它关着")

        // 关着时下好的视频：照样排上，等着
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.state == .queued)

        _ = try await agent.act(.on, .asr)
        try await until { try await agent.transcript()?.state == .done }
        #expect(try await agent.transcript()?.segments.map(\.text) == ["你好"])

        let bytes = try await agent.model(.asr).bytes
        let deleted = try await agent.act(.delete, .asr)
        #expect(deleted.state == .none && deleted.bytes == 0 && bytes > 0)
        #expect(try await agent.transcribeSettings().missing == TranscribeAPI.noLocal)
        #expect(try await agent.startTranscribe().body["error"].string == TranscribeAPI.noLocal, "删了以后点「转文字」：说本机模型还没下")
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "运行环境/uv").path), "只有它一个：共用的也删")
    }

    @Test("两个本地模型共用一份 uv 和 Python：一起点下载，两个都下好、Python 只装一回；删掉一个，另一个照常能用，最后一个删掉才删共用的")
    func sharedRuntime() async throws {
        let (semantic, speech) = (try FakeModelServer.start(), try FakeModelServer.startSpeech())
        defer { semantic.stop(); speech.stop() }
        let agent = try await TestAgent.start(semanticSources: semantic.sources(), speechSources: speech.speechSources())
        defer { agent.stop() }
        async let one = agent.act(.download)
        async let two = agent.act(.download, .asr)
        _ = try await (one, two)
        _ = try await agent.modelUntil(.semantic) { $0.state == .ready }
        _ = try await agent.modelUntil(.asr) { $0.state == .ready }
        let installs = (semantic.calls + speech.calls).filter { $0.hasPrefix("python install") && !$0.contains("dead") }
        #expect(installs.count == 1, "防：两个一起往同一个文件夹装 Python：\(semantic.calls + speech.calls)")

        let runtime = agent.library.appending(path: "运行环境")
        let shared = [runtime.appending(path: "uv"), runtime.appending(path: "python")]
        let speechBytes = try await agent.model(.asr).bytes
        _ = try await agent.act(.delete)
        #expect(shared.allSatisfy { FileManager.default.fileExists(atPath: $0.path) }, "语音识别还要用")
        #expect(!FileManager.default.fileExists(atPath: runtime.appending(path: "向量服务").path))
        #expect(try await agent.model(.asr).state == .ready)
        let after = try await agent.model(.asr).bytes
        #expect(after > speechBytes, "语义搜索删了：共用的那两样（uv 是单个文件，以前量成 0）算到它头上了")
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        #expect(try await agent.transcribeSettings().ready)

        _ = try await agent.act(.delete, .asr)
        #expect(shared.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) }, "都删了：共用的也删")
    }

    @Test("应用里带的那份语音识别服务脚本：Python 读得懂（防：打包进去、真下好了模型才发现跑不起来）")
    func bundledScript() throws {
        let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/Agent/Transcribe/speech_service.py").standardizedFileURL
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["python3", "-I", "-c", "import ast, sys; ast.parse(open(sys.argv[1], encoding='utf-8').read())", script.path]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    @Test("一个视频只听一回语言：切成两段时，头一段听出来的语言第二段照用，不再先听一回（防：中间某段开头引了一句英文，那十分钟整段按英文转）")
    func languageOncePerVideo() async throws {
        let (fake, images) = (try FakeModelServer.startSpeech(), try FakeImageServer.start())
        defer { fake.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1.5, speechSources: fake.speechSources())
        defer { agent.stop() }
        _ = try await agent.act(.download, .asr)
        _ = try await agent.modelUntil(.asr) { $0.state == .ready }
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.segments.map(\.text) == ["你好", "你好"])
        let heard = try calls(agent.library.appending(path: "模型/Tiny-ASR")).dropFirst()
        #expect(heard.map(\.language) == [nil, "Chinese", "Chinese"] && heard.map(\.piece) == [0, 0, 0], "\(heard)")
    }

    @Test("转到一半关掉本地语音识别：这个视频停下、说关掉了没转完，不把语音识别服务又拉起来接着转；打开以后点重试转得完")
    func offWhileTranscribing() async throws {
        let (fake, images) = (try FakeModelServer.startSpeech(), try FakeImageServer.start())
        defer { fake.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1.5, speechSources: fake.speechSources())
        defer { agent.stop() }
        _ = try await agent.act(.download, .asr)
        _ = try await agent.modelUntil(.asr) { $0.state == .ready }
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        let model = agent.library.appending(path: "模型/Tiny-ASR")
        let gate = model.appending(path: "卡住-0.txt")  // 停在转文字上，关掉、看完了才放行
        try Data().write(to: gate)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(images)]))
        await agent.downloaded()
        let starts = { try String(contentsOf: model.appending(path: "starts.txt"), encoding: .utf8).split(separator: "\n").count }
        let before = try starts()

        #expect(try await agent.startTranscribe().status == 200)
        try await until { try calls(model).count >= 2 }
        _ = try await agent.act(.off, .asr)
        await agent.agent.transcriber.idle()
        let stopped = try await agent.transcript()
        #expect(stopped?.state == .failed && stopped?.error == LocalSpeech.off.description, "\(String(describing: stopped))")
        #expect(try starts() == before, "防：关掉了，下一段又把服务拉起来")

        try FileManager.default.removeItem(at: gate)
        _ = try await agent.act(.on, .asr)
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.segments.map(\.text) == ["你好", "你好"])
    }

    /// 假语音识别服务记下的每一回
    func calls(_ model: URL) throws -> [Call] {
        try String(contentsOf: model.appending(path: "calls.txt"), encoding: .utf8).split(separator: "\n")
            .map { try JSONDecoder().decode(Call.self, from: Data($0.utf8)) }
    }

    /// 等到条件成立
    func until(_ condition: @Sendable () async throws -> Bool) async throws {
        for _ in Patience() {
            if try await condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)")
        throw CancellationError()
    }
}
