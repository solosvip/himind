import Foundation
import Shared
import Testing
@testable import Agent

// 视频转文字（视频转文字第 01 张，规格 .scratch/视频转文字/spec.md）：用本机的假语音识别服务（FakeAIServer 的 /v1/audio/transcriptions，
// 第 n 回回「第 n 段」，从 0.25 秒到 0.75 秒）和一段真的、有 3 秒声音的视频（FakeTalk），每 1 秒切一段，
// 看设置怎么存（密钥只进钥匙串）、测试怎么说哪一项不对、转好的分段时间对不对、存在哪、内容.md 和要搜的字、没下的视频临时拿最小一档、
// 没转成说原因能重试、后台重开接着转、接口只给窗口。不调真的语音识别服务。
@Suite struct TranscribeTests {
    static let sizes = ["320x180", "640x360", "1280x720"]

    static func tweet(_ images: FakeImageServer, id: String = "100", kind: String = "talk") -> JSONValue {
        ListFixtures.tweet(id, media: [video(images, id: id, kind: kind)])
    }

    /// 一个视频：kind 是假图片服务回什么（talk 有声音、mute 没声音、gone 拿不到），clip 和 poster 不一样就是另一个视频
    static func video(_ images: FakeImageServer, id: String, kind: String = "talk", clip: String = "a", poster: String = "1280x720") -> JSONValue {
        let variants = zip(sizes, [256_000, 832_000, 2_176_000] as [Int64]).map { (url: images.url("/\(kind)/\($0)/\(clip).mp4"), bitrate: $1) }
        return ListFixtures.video(poster: images.url("/photo/\(poster).jpg"), variants: variants, link: "https://x.com/tester/status/\(id)/video/1")
    }

    /// 3 秒切成 3 段，假服务第 n 回回「第 n 段」（0.25～0.75 秒），时间戳加上这一段的起点
    static func segments(from first: Int = 1) -> [ItemDetail.TranscriptSegment] {
        (0..<3).map { ItemDetail.TranscriptSegment(start: Double($0) + 0.25, end: Double($0) + 0.75, text: "第 \(first + $0) 段") }
    }
    static let segments = segments()

    /// 用网上的假服务转好的样子：待定第 29 张起记着谁转的；整理过的还记着谁整理的（测试里分给整理视频文字的模型叫 TestAgent.tidyModel）
    static func done(_ segments: [ItemDetail.TranscriptSegment] = segments, tidied: String? = nil) -> ItemDetail.Transcript {
        ItemDetail.Transcript(state: .done, progress: 1, segments: segments, tidied: tidied,
                              models: .init(transcribed: FakeAIServer.model, tidied: tidied == nil ? nil : TestAgent.tidyModel))
    }

    @Test("时间戳：不到一小时 01:05，一小时以上 1:01:01；内容.md 只写转好了的视频，标它是第几个")
    func markdown() {
        #expect(Transcripts.stamp(65.9) == "01:05")
        #expect(Transcripts.stamp(3661) == "1:01:01")
        // 按视频的地址记（文件名会随先后挪）
        let (first, second) = ("https://video.twimg.com/a.mp4", "https://video.twimg.com/b.mp4")
        let transcripts = Transcripts.none.setting(second, [ItemDetail.TranscriptSegment(start: 61, end: 62, text: "你好")], by: FakeAIServer.model)
        #expect(transcripts.markdown(videos: [first, second]) == ["## 视频文字", "", "### 第 2 个视频", "", "[01:01] 你好"])
        #expect(transcripts.markdown(videos: [second]) == ["## 视频文字", "", "[01:01] 你好"], "只有一个视频不标第几个")
        #expect(transcripts.markdown(videos: [first]).isEmpty)
        #expect(transcripts.searchText(videos: [first, second]) == ["你好"])
        #expect(Transcripts.numbers([first]).isEmpty && Transcripts.numbers([first, second]) == [first: 1, second: 2])
    }

    @Test("取出声音每 1 秒切一段：3 秒切成 3 段，起点 0、1、2；没有声音的视频说「此视频没有声音」")
    func chunks() async throws {
        let folder = TestTemp.root.appending(path: "himind-chunks-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let video = folder.appending(path: "talk.mp4")
        try await FakeTalk.clip.value.write(to: video)
        let chunks = try await AudioChunks.split(video, every: 1, into: folder)
        #expect(chunks.map(\.offset) == [0, 1, 2])
        #expect(abs(chunks.reduce(0) { $0 + $1.duration } - 3) < 0.2)
        #expect(chunks.allSatisfy { FileManager.default.fileExists(atPath: $0.file.path) })

        let mute = try FakeImageServer.start()
        defer { mute.stop() }
        let silent = folder.appending(path: "mute.mp4")
        try await TestHTTP.session.data(from: URL(string: mute.url("/mute/1280x720/a.mp4"))!).0.write(to: silent)
        await #expect(throws: AudioChunks.Failure(description: "此视频没有声音")) { try await AudioChunks.split(silent, every: 1, into: folder) }
    }

    @Test("切点前面有停顿：在停顿里下刀，只往前挪（防：硬切在一句话中间，前后两段各剩半个词）；前面一直一样响的照原来的点切（待定第 13 张）")
    func cutsInPause() async throws {
        let folder = TestTemp.root.appending(path: "himind-chunks-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let video = folder.appending(path: "paused.mp4")
        try await FakeTalk.paused.value.write(to: video)
        // 每 4 秒一刀、在前 1 秒里找：第一刀前面（3～4 秒）一直一样响，照原来切在 4 秒；第二刀前面（7～8 秒）大半是停顿，挪进停顿里
        let chunks = try await AudioChunks.split(video, every: 4, quietWithin: 1, into: folder)
        #expect(chunks.count == 3, "\(chunks)")
        guard chunks.count == 3 else { return }
        #expect(abs(chunks[1].offset - 4) < 0.001, "没有停顿不挪：实际 \(chunks[1].offset)")
        #expect(FakeTalk.pause.contains(chunks[2].offset), "切在停顿里（7.2～7.9 秒），实际 \(chunks[2].offset)")
        #expect(zip(chunks, chunks.dropFirst()).allSatisfy { abs($0.offset + $0.duration - $1.offset) < 0.001 }, "一段接一段、不重不漏：\(chunks)")
        #expect(abs(chunks.reduce(0) { $0 + $1.duration } - 9) < 0.2 && chunks.allSatisfy { $0.duration <= 4.001 }, "每段不超过上限：\(chunks)")

        // 剩下的正好一段长：它就是最后一段，不再找停顿（防：结尾切出零点几秒的一小段，网上的服务可能不收；9 秒每 4.5 秒一刀，最后一截 7.875～9 秒里 8.4～8.7 秒停了一下）
        let again = folder.appending(path: "again", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: again, withIntermediateDirectories: true)
        let even = try await AudioChunks.split(video, every: 4.5, quietWithin: 2, into: again)
        #expect(even.map(\.offset) == [0, 4.5], "\(even)")
    }

    @Test("设置：密钥只进钥匙串、不回给网页；不写密钥不动，写空删掉；选本机模型存得进、没下好不算设好；不是网址、多写了别的都拒收；带 Origin 的不收")
    func settings() async throws {
        let speech = MemorySecrets()
        let agent = try await TestAgent.start(speechSecrets: speech)
        defer { agent.stop() }
        #expect(try await agent.transcribeSettings() == TranscribeAPI.Settings(engine: nil, url: "", model: "", hasKey: false, ready: false, missing: TranscribeAPI.noEngine))

        let saved = try await agent.saveTranscribe(url: " http://127.0.0.1:9/v1 ", key: "sk-secret-1")
        #expect(saved.status == 200, "\(saved.body)")
        #expect(try await agent.transcribeSettings() == TranscribeAPI.Settings(engine: .online, url: "http://127.0.0.1:9/v1", model: FakeAIServer.model, hasKey: true, ready: true))
        #expect(speech.all == [SpeechSettings.account: "sk-secret-1"])
        #expect(!String(decoding: saved.data, as: UTF8.self).contains("sk-secret-1"))
        #expect(try agent.rows("SELECT value FROM settings WHERE key = 'transcribe'").first?.first?.text?.contains("sk-secret") == false)

        _ = try await agent.saveTranscribe(url: "http://127.0.0.1:9/v1", key: nil)
        #expect(speech.all == [SpeechSettings.account: "sk-secret-1"])
        _ = try await agent.saveTranscribe(url: "http://127.0.0.1:9/v1", key: "")
        let cleared = try await agent.transcribeSettings()
        #expect(speech.all.isEmpty && !cleared.hasKey)

        let local = try await agent.send("POST", TranscribeAPI.settings, body: Data(#"{"engine":"local","url":"","model":""}"#.utf8), origin: nil)
        #expect(local.status == 200, "\(local.body)")
        let picked = try await agent.transcribeSettings()
        #expect(picked.engine == .local && !picked.ready && picked.missing == TranscribeAPI.noLocal, "防：本地语音识别还没下好就说设好了、说「先选用什么转」：\(picked)")
        let early = try await agent.startTranscribe()
        #expect(early.status == TranscribeAPI.noEngineStatus && early.body["error"].string == TranscribeAPI.noLocal, "没下好时点「转文字」：说本机模型还没下：\(early.body)")

        for (body, status) in [(#"{"engine":"online","url":"ftp://x","model":"m"}"#, 400),
                               (#"{"engine":"online","url":"","model":"","extra":1}"#, 400), (#"{"engine":"cloud","url":"","model":""}"#, 400)] {
            let reply = try await agent.send("POST", TranscribeAPI.settings, body: Data(body.utf8), origin: nil)
            #expect(reply.status == status, "\(body)：\(reply.body)")
        }
        #expect(try await agent.get(TranscribeAPI.settings, origin: "chrome-extension://abc").status == 403)
    }

    @Test("测试：通的说通；密钥、模型名、接口地址不对的各标出是哪一项；交的是要分段时间戳的回法")
    func trial() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        func test(_ url: String, _ model: String, _ key: String?) async throws -> TranscribeAPI.Tested {
            let body = try JSONEncoder().encode(TranscribeAPI.Trial(url: url, model: model, key: key))
            return try WindowAPI.decoder.decode(TranscribeAPI.Tested.self, from: try await agent.send("POST", TranscribeAPI.test, body: body, origin: nil).data)
        }
        #expect(try await test(ai.base, FakeAIServer.model, FakeAIServer.key).ok)
        let badKey = try await test(ai.base, FakeAIServer.model, "sk-wrong")
        #expect(!badKey.ok && badKey.field == .key && badKey.message.contains("密钥无效"))
        let badModel = try await test(ai.base, "no-such-model", FakeAIServer.key)
        #expect(!badModel.ok && badModel.field == .model && badModel.message.contains("no-such-model"))
        let badURL = try await test("http://127.0.0.1:9/v1", FakeAIServer.model, FakeAIServer.key)
        #expect(!badURL.ok && badURL.field == .url)
        let heard = try #require(ai.heard.first)
        #expect(heard.format == "verbose_json" && heard.file == "test.wav" && heard.model == FakeAIServer.model)
    }

    @Test("存好的视频：点了排进去，每秒一段交出去，时间戳加上段的起点；存进 .视频文字.json，内容.md 末尾多「视频文字」，搜得到；再抓一遍、删评论都不丢")
    func transcribesLocal() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        let comment = FakeTweets.tweet("101", handle: "bob", text: "@tester 一条评论", replyTo: "100")
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images), comment]))
        await agent.downloaded()

        let early = try await agent.startTranscribe()
        #expect(early.status == 428 && early.body["error"].string == "请先在设置中选择识别方式")
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await search(agent, "第 2 段").isEmpty)
        let queued = try await agent.startTranscribe()
        #expect(queued.status == 200, "\(queued.body)")
        #expect(try [.queued, .running].contains(WindowAPI.decoder.decode(ItemDetail.Transcript.self, from: queued.data).state))
        await agent.agent.transcriber.idle()

        #expect(try await agent.transcript() == Self.done())
        #expect(ai.heard.map(\.file) == ["1.m4a", "2.m4a", "3.m4a"] && ai.heard.allSatisfy { $0.format == "verbose_json" })
        #expect(Self.sizes.map { images.requests("/talk/\($0)/a.mp4") } == [0, 0, 1])
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: folder).appending(path: Transcripts.file).path))
        let section = "\n## 视频文字\n\n[00:00] 第 1 段\n[00:01] 第 2 段\n[00:02] 第 3 段\n"
        #expect(try agent.contents(folder).hasSuffix(section))
        #expect(try await search(agent, "第 2 段") == [1])
        #expect(try agent.rows("SELECT COUNT(*) FROM transcriptions") == [[.integer(0)]])

        // 重写 内容.md 的两条路：再抓一遍（收件）、删评论（照原始数据重算）
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images), comment]))
        await agent.downloaded()
        #expect(try agent.contents(folder).hasSuffix(section))
        let deleted = try await agent.send("POST", CommentAPI.delete, body: Data(#"{"id": 1, "comments": ["101"]}"#.utf8), origin: nil)
        #expect(deleted.status == 200, "\(deleted.body)")
        #expect(try !agent.contents(folder).contains("一条评论") && agent.contents(folder).hasSuffix(section))
        #expect(try await agent.transcript()?.state == .done)
    }

    @Test("几个视频各标第几个（照 内容.md 的先后）；删掉前面带图的评论、视频挪了编号，转好的文字还跟着它；翻译重写 内容.md 也不丢")
    func renumbered() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        let root = Self.tweet(images).setting(["legacy", "full_text"], .string("Hello from the video")).setting(["legacy", "lang"], .string("en"))
        let pictured = FakeTweets.tweet("101", handle: "bob", text: "@tester 带图的评论", replyTo: "100")
            .setting(["legacy", "extended_entities", "media"], .array([ListFixtures.photo(images.url("/photo/600x400.jpg"), width: 600, height: 400)]))
        let talking = FakeTweets.tweet("102", handle: "carol", text: "@tester 会说话的评论", replyTo: "100")
            .setting(["legacy", "extended_entities", "media"], .array([Self.video(images, id: "102", clip: "b", poster: "640x360")]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [root, pictured, talking]))
        await agent.downloaded()
        let before = try await agent.videos()
        #expect(before.map(\.number) == [1, 2], "防：网页按一叠媒体数，和 内容.md 标的第几个对不上")
        let name = try #require(before.last?.file)
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await agent.startTranscribe(file: name).status == 200)
        await agent.agent.transcriber.idle()
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let section = "\n## 视频文字\n\n### 第 2 个视频\n\n[00:00] 第 1 段\n[00:01] 第 2 段\n[00:02] 第 3 段\n"
        #expect(try agent.contents(folder).hasSuffix(section))
        #expect(try await agent.videos().map { $0.transcript?.state } == [nil, .done])

        // 删掉带图的那条评论：评论里的视频挪了编号（防：按文件名记的文字丢了，或者挂到别的视频下面）
        let deleted = try await agent.send("POST", CommentAPI.delete, body: Data(#"{"id": 1, "comments": ["101"]}"#.utf8), origin: nil)
        #expect(deleted.status == 200, "\(deleted.body)")
        let after = try await agent.videos()
        #expect(after.count == 2 && after.last?.file != name, "检查自己的准备：评论里的视频要挪了编号")
        #expect(after.first?.transcript == nil && after.last?.transcript == Self.done())
        #expect(try agent.contents(folder).hasSuffix(section))

        // 翻译也重写 内容.md：视频文字照旧在
        ai.reply = { asked in
            let items = (try? JSONValue.parse(Data(asked.utf8)))?.array ?? []
            let out = JSONValue.array(items.map { .object(["id": $0["id"], "text": .string("译：" + ($0["text"].string ?? ""))]) })
            return String(data: (try? out.encoded()) ?? Data(), encoding: .utf8) ?? ""
        }
        let added = try await agent.send("POST", AIModelAPI.models, body: try JSONValue.object([
            "name": .string("假模型"), "url": .string(ai.base), "model": .string(FakeAIServer.model), "key": .string(FakeAIServer.key)]).encoded(), origin: nil)
        let model = try #require(added.body["models"].array?.first?["id"].string)
        _ = try await agent.send("POST", AIModelAPI.use, body: try JSONValue.object(["feature": .string("translate"), "model": .string(model)]).encoded(), origin: nil)
        let translated = try await agent.send("POST", TranslateAPI.path, body: Data(#"{"id": 1, "part": "main"}"#.utf8), origin: nil)
        #expect(translated.status == 200, "\(translated.body)")
        #expect(try agent.contents(folder).contains("译：Hello from the video") && agent.contents(folder).contains(section))
        #expect(try await agent.videos().last?.transcript?.state == .done)
    }

    @Test("一次转一个：两条一起点，后一条排着，前一条转完才转它")
    func oneAtATime() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        ai.hold = 0.1
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "200", [ListFixtures.tweet("200", media: [Self.video(images, id: "200", clip: "b")])]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await agent.startTranscribe(id: 1).status == 200)
        #expect(try await agent.startTranscribe(id: 2).status == 200)
        #expect(try await agent.transcript(id: 2)?.state == .queued, "前一条转着时后一条排着")
        await agent.agent.transcriber.idle()
        #expect(ai.peak == 1, "防：几个视频一起往服务那边送，网慢、按次收费的服务一下子压上去")
        #expect(try await agent.transcript(id: 1) == Self.done())
        #expect(try await agent.transcript(id: 2) == Self.done(Self.segments(from: 4)), "前一条的三段问完才问它")
    }

    @Test("没下的视频：临时从原网站拿最小的一档来转，转完不留在收藏里")
    func transcribesRemote() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false, transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await agent.downloaded()
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()

        #expect(try await agent.transcript() == Self.done())
        #expect(Self.sizes.map { images.requests("/talk/\($0)/a.mp4") } == [1, 0, 0])
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: folder).appending(path: "视频").path))
        #expect(try await agent.detailVideo()?.state == .remote)
    }

    @Test("没转成：说原因（服务回错、连不上、视频没有声音、原视频拿不到），改好设置点「重试」接着转")
    func failures() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "200", [Self.tweet(images, id: "200", kind: "mute")]))
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "300", [Self.tweet(images, id: "300", kind: "gone")]))
        await agent.downloaded()

        _ = try await agent.saveTranscribe(url: ai.base, model: "no-such-model", key: FakeAIServer.key)
        for id in [1, 2, 3] as [Int64] { #expect(try await agent.startTranscribe(id: id).status == 200) }
        await agent.agent.transcriber.idle()
        let model = try #require(try await agent.transcript())
        #expect(model.state == .failed && model.error?.contains("no-such-model") == true && model.segments.isEmpty)
        #expect(try await agent.transcript(id: 2) == ItemDetail.Transcript(state: .failed, error: "此视频没有声音"))
        #expect(try await agent.transcript(id: 3) == ItemDetail.Transcript(state: .failed, error: "原视频已不可访问"))

        // 服务那边没开着：说连不上（本机 9 号端口没人听）
        _ = try await agent.saveTranscribe(url: "http://127.0.0.1:9/v1", key: nil)
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        let refused = try #require(try await agent.transcript())
        #expect(refused.state == .failed && refused.error?.hasPrefix("无法连接 127.0.0.1") == true, "\(refused)")

        _ = try await agent.saveTranscribe(url: ai.base, key: nil)
        #expect(try await agent.startTranscribe().status == 200)
        await agent.agent.transcriber.idle()
        // 假服务照问了第几回编号：没转成的那回算第 1 回，重试的三段是第 2～4 段
        #expect(try await agent.transcript() == Self.done(Self.segments(from: 2)))
    }

    @Test("后台重开：上回在转的接着转")
    func resumes() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let speech = MemorySecrets()
        let first = try await TestAgent.start(speechSecrets: speech, transcribeChunk: 1)
        _ = try await first.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        await first.downloaded()
        _ = try await first.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        try first.sql("INSERT INTO transcriptions (item, video, state, permille) VALUES (1, '\(images.url("/talk/1280x720/a.mp4"))', 'running', 500)")
        first.stop(keepLibrary: true)

        let again = try await TestAgent.start(library: first.library, speechSecrets: speech, transcribeChunk: 1)
        defer { again.stop() }
        var state = try await again.transcript()
        for _ in Patience() {
            guard state?.state != .done else { break }
            try await Task.sleep(for: .milliseconds(100))
            state = try await again.transcript()
        }
        #expect(state == Self.done())
    }

    @Test("转文字的接口只给窗口；正文写错、没有这条、没有这个视频都拒收")
    func rejects() async throws {
        let (ai, images) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [Self.tweet(images)]))
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        let cases: [(String, Int)] = [(#"{"id":1}"#, 400), (#"{"id":1,"file":"../2.mp4"}"#, 400), (#"{"id":1,"file":"2.mp4","x":1}"#, 400),
                                      (#"{"id":9,"file":"2.mp4"}"#, 404), (#"{"id":1,"file":"9.mp4"}"#, 404)]
        for (body, status) in cases {
            let reply = try await agent.send("POST", TranscribeAPI.start, body: Data(body.utf8), origin: nil)
            #expect(reply.status == status, "\(body)：\(reply.body)")
        }
        #expect(try await agent.send("POST", TranscribeAPI.start, body: Data(#"{"id":1,"file":"2.mp4"}"#.utf8), origin: "chrome-extension://abc").status == 403)
        #expect(try await agent.get(TranscribeAPI.start).status == 405)
        #expect(ai.heard.isEmpty)
    }

    @Test("样例（app/Tests/Samples/WindowMessages.json）：后台写出的转文字的样子和设置照它；网页发的几条请求后台都读得懂")
    func samples() async throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
        let written = try #require(samples["transcripts"] as? [Any])
        let states = try written.map { try WindowAPI.decoder.decode(ItemDetail.Transcript.self, from: JSONSerialization.data(withJSONObject: $0)) }
        #expect(states.map(\.state) == [.queued, .running, .done, .failed, .done, .done, .done, .running, .running, .running])
        #expect(states.map(\.tidying?.state) == [nil, nil, nil, nil, nil, .running, .failed, nil, nil, nil] && states[4].tidied?.contains("\n\n") == true, "整理好了、在整理、没整理成（第 05 张）")
        #expect(states.map(\.waitingFor) == [nil, nil, nil, nil, nil, nil, nil, "建立索引", SemanticSetup.searchWork, nil],
                "因为内存不够排着等建索引做完（本地模型统一管理第 03 张）；给按意思搜让路，网页照这两个字写「让搜索先用」（第 04 张）")
        #expect(states.map(\.updating) == [nil, nil, nil, nil, nil, nil, nil, nil, nil, true], "先等本机模型补装库（本地模型统一管理第 02 张）")
        #expect(states[2].models == .init(transcribed: LocalSpeech.label) && states[4].models == .init(transcribed: "whisper-1", tidied: "DeepSeek-V3")
                && states.indices.filter { states[$0].models != nil } == [2, 4], "转好的记着谁转的、整理好的记着谁整理的（待定第 29 张）；以前转好的没记就不写")
        // 防：后台改了字段名、空的写不写，网页读不出转到哪了
        let again = try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(states)) as? NSArray
        #expect(again == written as NSArray)
        // 翻过的外文（待定第 29 张）：网页照 foreign 出「翻译」，照 translation 换上中文、卡片底下写谁翻的
        let translatedSample = try #require(samples["translatedTranscript"])
        let translated = try WindowAPI.decoder.decode(ItemDetail.Transcript.self, from: JSONSerialization.data(withJSONObject: translatedSample))
        #expect(translated.foreign == true && translated.translation == .init(segments: ["大家好，今天聊聊笔记。", ""])
                && translated.models == .init(transcribed: "whisper-1", translated: "Gemini 轻量"))
        #expect(try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(translated)) as? NSDictionary == translatedSample as? NSDictionary)
        // 翻到一半的：网页照 draft 先画、照 draft_progress 写翻到几成
        let halfSample = try #require(samples["halfTranslatedTranscript"])
        let half = try WindowAPI.decoder.decode(ItemDetail.Transcript.self, from: JSONSerialization.data(withJSONObject: halfSample))
        #expect(half.draftProgress == .init(done: 42, total: 60, pieces: 3, running: true) && half.draft?.segments.count == 3 && half.translation == nil)
        #expect(try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(half)) as? NSDictionary == halfSample as? NSDictionary)
        // 开着「外文的转完翻成中文」、自己翻没成（待定第 29 张）：网页照 translating 写「重试翻译」
        let failedSample = try #require(samples["translateFailedTranscript"])
        let failed = try WindowAPI.decoder.decode(ItemDetail.Transcript.self, from: JSONSerialization.data(withJSONObject: failedSample))
        #expect(failed.translating == .init(state: .failed, error: TranslateAPI.noModel) && failed.translation == nil)
        #expect(try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(failed)) as? NSDictionary == failedSample as? NSDictionary)
        for name in ["transcribeSettings", "transcribeSettingsLocal", "transcribeTestFailed", "transcribeQueued"] {
            let sample = try #require(samples[name])
            let raw = try JSONSerialization.data(withJSONObject: sample)
            let decoded: Data = switch name {
            case "transcribeSettings", "transcribeSettingsLocal": try WindowAPI.encoder.encode(WindowAPI.decoder.decode(TranscribeAPI.Settings.self, from: raw))
            case "transcribeQueued": try WindowAPI.encoder.encode(WindowAPI.decoder.decode(TranscribeAPI.Queued.self, from: raw))
            default: try WindowAPI.encoder.encode(WindowAPI.decoder.decode(TranscribeAPI.Tested.self, from: raw))
            }
            #expect(try JSONSerialization.jsonObject(with: decoded) as? NSDictionary == sample as? NSDictionary, "\(name)")
        }

        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let web = try #require(samples["webToShell"] as? [String: [String: Any]])
        // 空的后台：没有第 7 条，点「转写」回 404，几条一起转回 200、排上 0 个，点「校对」回 428（没分模型）（都是读懂了正文，不是 400）
        for (name, status) in [("requestTranscribeSettings", 200), ("saveTranscribeSettings", 200), ("testTranscribe", 200), ("startTranscribe", 404),
                               ("saveTranscribeWhen", 200), ("startManyTranscribe", 200), ("saveTranscribeTidy", 200), ("tidyTranscript", 428)] {
            let sample = try #require(web[name], "样例里没有 \(name)")
            let reply = try await agent.send(try #require(sample["method"] as? String), try #require(sample["path"] as? String),
                                             body: Data((sample["body"] as? String ?? "").utf8), origin: nil)
            #expect(reply.status == status, "\(name)：\(reply.body)")
        }
    }

    // MARK: - 帮手

    func search(_ agent: TestAgent, _ query: String) async throws -> [Int64] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? query
        return (try await agent.get("/v1/items?q=\(encoded)").body["items"].array ?? []).compactMap { $0["id"].int }
    }
}
