import Foundation
import Shared
import Testing
@testable import Agent

// 语音识别共享给本机其他程序（docs/adr/0018，本地模型共享第 04 张）：别的程序照 OpenAI 的写法往 /v1/audio/transcriptions 交表单，拿回文字。
// 语音识别模型是假下载源下的（FakeModelServer.startSpeech，模型名 Tiny-ASR），语音识别服务是假的（工具/全链路检查/假语音识别服务.py：
// 照模型文件夹里的「说的话.json」一段一段回，每回交来的记进 calls.txt）。交的音频是 FakeTalk 那段 3 秒有声音的视频里抽出来的 m4a。
@Suite struct SpeechSharingTests {
    static let model = "Tiny-ASR"
    static let said: JSONValue = .array([
        .object(["start": .int(0), "end": .int(1), "text": .string("大家好，"), "language": .string("Chinese")]),
        .object(["start": .int(1), "end": .int(2), "text": .string("今天讲 Swift"), "language": .string("Chinese")]),
        .object(["start": .int(2), "end": .double(3.25), "text": .string("Swift 很好用"), "language": .string("Chinese")]),
    ])
    /// 三段拼起来：中文之间不加空格，两边都是英文字母的加一个
    static let text = "大家好，今天讲 Swift Swift 很好用"

    @Test("交一个音频文件拿回文字：五种回话格式照 OpenAI 的样子，带 model、version；language 写 zh 每段都换成模型认的 Chinese 交，不写先听再转；模型列表列出语音识别一类；用一回记几秒")
    func transcribes() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        let key = try await agent.shareTo().key
        let entry = try #require(try await agent.outside("GET", "/v1/models", key: key).body["data"].array?.first)
        #expect(entry["id"].string == Self.model && entry["kind"].string == "transcription" && entry["dimensions"] == .null, "\(entry)")
        let version = try #require(entry["version"].string)
        #expect(version.hasSuffix("-r\(SpeechSources.revision)"), "\(version)")
        #expect(try await agent.sharingState().models == [.init(name: Self.model, kind: .transcription)], "设置里列出来、写明是语音识别")

        let audio = try await Self.audio()
        var before = try ready.calls().count
        let json = try await agent.outsideForm(SharingServer.audioPath, fields: [("model", Self.model), ("language", "zh")], file: ("录音.m4a", audio), key: key)
        #expect(json.status == 200 && json.body["text"].string == Self.text, "\(json.body)")
        #expect(json.body["model"].string == Self.model && json.body["version"].string == version && json.body["usage"]["type"].string == "duration")
        let told = Array(try ready.calls().dropFirst(before))
        #expect(told.map(\.language) == ["Chinese", "Chinese", "Chinese"] && told.map(\.piece) == [0, 1, 2], "说了语言不先听：\(told)")
        #expect(told.allSatisfy { $0.outside && abs($0.seconds - 3) < 0.2 }, "交的是这 3 秒声音：\(told)")

        before = try ready.calls().count
        let fields = [("model", Self.model), ("response_format", "verbose_json"), ("timestamp_granularities[]", "segment")]
        let verbose = try await agent.outsideForm(SharingServer.audioPath, fields: fields, file: ("录音.m4a", audio), key: key)
        #expect(verbose.status == 200 && verbose.body["language"].string == "chinese" && verbose.body["task"].string == "transcribe", "\(verbose.body)")
        let duration = try #require(verbose.body["duration"].number)
        #expect(abs(duration - 3) < 0.2 && verbose.body["text"].string == Self.text)
        let segments = try #require(verbose.body["segments"].array)
        #expect(segments.map { $0["text"].string } == ["大家好，", "今天讲 Swift", "Swift 很好用"] && segments.map { $0["id"].int } == [0, 1, 2])
        #expect(segments[2]["start"].number == 2 && segments[2]["end"].number == 3.25)
        #expect(verbose.body["usage"]["seconds"].int == Int64(duration.rounded(.up)) && json.body["usage"]["seconds"] == verbose.body["usage"]["seconds"])
        let heard = Array(try ready.calls().dropFirst(before))
        #expect(heard.map(\.language) == [nil, "Chinese", "Chinese", "Chinese"] && heard.map(\.piece) == [0, 0, 1, 2], "没说语言：先听头一段：\(heard)")

        let text = try await Self.ask(agent, key, format: "text", audio)
        #expect(text.status == 200 && text.headers["content-type"]?.hasPrefix("text/plain") == true)
        #expect(String(decoding: text.data, as: UTF8.self) == Self.text + "\n")
        let srt = try await Self.ask(agent, key, format: "srt", audio)
        #expect(String(decoding: srt.data, as: UTF8.self) == """
            1\n00:00:00,000 --> 00:00:01,000\n大家好，\n\n2\n00:00:01,000 --> 00:00:02,000\n今天讲 Swift\n\n\
            3\n00:00:02,000 --> 00:00:03,250\nSwift 很好用\n\n
            """)
        let vtt = try await Self.ask(agent, key, format: "vtt", audio)
        #expect(String(decoding: vtt.data, as: UTF8.self) == """
            WEBVTT\n\n00:00:00.000 --> 00:00:01.000\n大家好，\n\n00:00:01.000 --> 00:00:02.000\n今天讲 Swift\n\n\
            00:00:02.000 --> 00:00:03.250\nSwift 很好用\n\n
            """)

        let used = try #require(try await agent.sharingState().programs.first?.today)
        #expect(used.requests == 5 && used.seconds == 5 * Int(duration.rounded(.up)) && used.texts == 0, "记了几回、几秒：\(used)")
    }

    @Test("用不了的说清楚：没下载回 404 model_not_downloaded；在 himind 里关着回 404 model_off；转到一半关掉回 model_off，不当成 himind 出错")
    func unavailable() async throws {
        let ready = try await Ready.start(download: false)
        defer { ready.stop() }
        let agent = ready.agent
        let key = try await agent.shareTo().key
        let audio = try await Self.audio()
        let missing = try await Self.ask(agent, key, format: "json", audio)
        #expect(missing.status == 404 && missing.body["error"]["code"].string == "model_not_downloaded", "\(missing.body)")

        try await ready.download()
        _ = try await agent.act(.off, .asr)
        let off = try await Self.ask(agent, key, format: "json", audio)
        #expect(off.status == 404 && off.body["error"]["code"].string == "model_off", "\(off.body)")

        _ = try await agent.act(.on, .asr)
        try Data().write(to: ready.model.appending(path: "卡住-1.txt"))
        let before = try ready.calls().count
        let halfway = Task { try await Self.ask(agent, key, format: "json", audio) }
        try await LocalMemoryTests.until { try ready.calls().dropFirst(before).contains { $0.piece == 1 } }
        _ = try await agent.act(.off, .asr)
        try FileManager.default.removeItem(at: ready.model.appending(path: "卡住-1.txt"))
        let stopped = try await halfway.value
        #expect(stopped.status == 404 && stopped.body["error"]["code"].string == "model_off", "\(stopped.body)")
        #expect(try ready.calls().dropFirst(before).allSatisfy { $0.piece < 2 }, "关掉以后后面的段不交")
    }

    @Test("交得不对的照 OpenAI 的样子回 400、说清楚：不是表单、没交文件、没写模型、认不出的语言、不认的格式、要每个词的时间、要一边转一边回、读不出声音的文件；向量接口叫语音识别模型")
    func badRequests() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        let key = try await agent.shareTo().key
        let audio = try await Self.audio()
        let json = try await agent.outside("POST", SharingServer.audioPath, json: .object(["model": .string(Self.model)]), key: key)
        #expect(json.status == 400 && json.body["error"]["message"].string?.contains("multipart/form-data") == true, "\(json.body)")
        let cases: [(fields: [(name: String, value: String)], file: Bool, says: String)] = [
            ([("model", Self.model)], false, "file"),
            ([], true, "model"),
            ([("model", Self.model), ("language", "xx")], true, "en、"),
            ([("model", Self.model), ("response_format", "pdf")], true, "verbose_json"),
            ([("model", Self.model), ("timestamp_granularities[]", "word")], true, "segment"),
            ([("model", Self.model), ("stream", "true")], true, "不一边转一边回"),
        ]
        for one in cases {
            let reply = try await agent.outsideForm(SharingServer.audioPath, fields: one.fields, file: one.file ? ("录音.m4a", audio) : nil, key: key)
            #expect(reply.status == 400 && reply.body["error"]["message"].string?.contains(one.says) == true, "\(one.fields)：\(reply.body)")
        }
        let broken = try await agent.outsideForm(SharingServer.audioPath, fields: [("model", Self.model)], file: ("坏的.mp3", Data("不是声音".utf8)), key: key)
        #expect(broken.status == 400 && broken.body["error"]["code"].string == "invalid_audio", "\(broken.body)")
        #expect(broken.body["error"]["message"].string?.contains("音频文件") == true, "说的是音频文件、不是视频：\(broken.body)")
        let wrongKind = try await agent.outside("POST", "/v1/embeddings", json: ModelSharingTests.ask(["你好"], model: Self.model), key: key)
        #expect(wrongKind.status == 400 && wrongKind.body["error"]["message"].string?.contains("不是向量模型") == true, "\(wrongKind.body)")
    }

    @Test("别的程序的文件转到一半，himind 自己转视频插进来：排着的别的程序的段让 himind 的先交（防：别的程序交一串长音频把 himind 堵住）")
    func himindFirst() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        let key = try await agent.shareTo().key
        let audio = try await Self.audio()
        _ = try await agent.saveTranscribe(url: "", model: "", key: nil, engine: .local)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [TranscribeTests.tweet(ready.images)]))
        await agent.downloaded()

        let gate = ready.model.appending(path: "卡住-0.txt")
        try Data().write(to: gate)
        let before = try ready.calls().count
        let first = Task { try await Self.ask(agent, key, format: "json", audio) }
        try await LocalMemoryTests.until { try ready.calls().count > before }
        let second = Task { try await Self.ask(agent, key, format: "json", audio) }
        try await LocalMemoryTests.until { await agent.agent.speech.queued == 1 }
        #expect(try await agent.startTranscribe().status == 200)
        try await LocalMemoryTests.until { await agent.agent.speech.queued == 2 }
        try FileManager.default.removeItem(at: gate)

        for reply in [try await first.value, try await second.value] {
            #expect(reply.status == 200 && reply.body["text"].string == Self.text, "\(reply.body)")
        }
        await agent.agent.transcriber.idle()
        #expect(try await agent.transcript()?.segments.map(\.text) == ["大家好，", "今天讲 Swift", "Swift 很好用"])
        let order = try ready.calls().dropFirst(before).map(\.outside)
        #expect(order.prefix(2) == [true, false], "卡住的那段交完，先交 himind 的，再交先排上的别的程序的：\(order)")
        #expect(order.filter { $0 }.count == 6 && order.filter { !$0 }.count == 4, "两个文件各 3 段，himind 先听 1 回再转 3 段：\(order)")
    }

    // MARK: - 小工具

    struct Ready {
        let agent: TestAgent
        let fake: FakeModelServer
        let images: FakeImageServer

        /// 语音识别下好、开着（download 是 false 时没下），「说的话.json」写好
        static func start(download: Bool = true) async throws -> Ready {
            let (fake, images) = (try FakeModelServer.startSpeech(), try FakeImageServer.start())
            let agent = try await TestAgent.start(transcribeChunk: 600, speechSources: fake.speechSources())
            let ready = Ready(agent: agent, fake: fake, images: images)
            do {
                if download { try await ready.download() }
            } catch {
                ready.stop()
                throw error
            }
            return ready
        }

        func download() async throws {
            _ = try await agent.act(.download, .asr)
            _ = try await agent.modelUntil(.asr) { $0.state == .ready && $0.on }
            try SpeechSharingTests.said.encoded().write(to: model.appending(path: "说的话.json"))
        }

        var model: URL { agent.library.appending(path: "模型/Tiny-ASR") }

        /// 假语音识别服务记下的每一回：第几段、带的语言、声音几秒、是不是别的程序交来的（声音放在「外来转写」临时文件夹里）
        func calls() throws -> [Call] {
            let file = model.appending(path: "calls.txt")
            guard FileManager.default.fileExists(atPath: file.path) else { return [] }
            return try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map { try JSONDecoder().decode(Call.self, from: Data($0.utf8)) }
        }

        func stop() {
            agent.stop()
            fake.stop()
            images.stop()
        }
    }

    struct Call: Decodable, CustomStringConvertible {
        var audio: String
        var piece: Int
        var language: String?
        var seconds: Double
        var outside: Bool { audio.contains("外来转写") }
        var description: String { "\(outside ? "外" : "himind")#\(piece)(\(language ?? "-"))" }
    }

    static func ask(_ agent: TestAgent, _ key: String, format: String, _ audio: Data) async throws -> TestAgent.Reply {
        try await agent.outsideForm(SharingServer.audioPath, fields: [("model", model), ("language", "zh"), ("response_format", format)],
                                    file: ("录音.m4a", audio), key: key)
    }

    /// 3 秒有声音的 m4a（照 himind 切视频那样从 FakeTalk 里抽出来）
    static func audio() async throws -> Data {
        let folder = TestTemp.root.appending(path: "himind-外来音频-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let video = folder.appending(path: "talk.mp4")
        try await FakeTalk.clip.value.write(to: video)
        let chunk = try #require(try await AudioChunks.split(video, every: 600, into: folder).first)
        return try Data(contentsOf: chunk.file)
    }
}
