import Foundation
import Shared
import Testing
@testable import Agent

// 电脑上的视频接上现成的转文字、画面搜索、用默认程序打开（第 01 张第二步）。假的语音识别服务、现造的 3 秒会说话的视频。
// 防：点「转写」说此来源不支持、转好了 内容.md 里没有也搜不到、画面搜不到、放不了的打不开原件、系统读不出声音的格式装了 ffmpeg 也转不了。
@Suite struct LocalVideoTests {
    private static func added(_ agent: TestAgent, _ name: String, _ data: Data) async throws -> Int64 {
        let token = UUID().uuidString
        let folder = agent.agent.library.staging.appending(path: token)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appending(path: name))
        let body = try JSONEncoder().encode(LocalFilesAPI.Add(staged: token + "/" + name, bytes: Int64(data.count)))
        let reply = try await agent.send("POST", LocalFilesAPI.add, body: body, origin: nil)
        return try JSONDecoder().decode(LocalFilesAPI.Added.self, from: reply.data).id
    }

    private static func detail(_ agent: TestAgent, _ id: Int64) async throws -> MediaDetail.Video {
        try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get(MediaDetail.path + "?id=\(id)").data)
    }

    @Test("点「转写」照现成那一套转：声音取自收进来的那份；内容.md 写「视频文字」、搜得到、详情带着")
    func transcribes() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 1)
        defer { agent.stop() }
        let id = try await Self.added(agent, "访谈.mp4", try await FakeTalk.clip.value)
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await Self.detail(agent, id).file == "访谈.mp4")

        let queued = try await agent.startTranscribe(id: id, file: "访谈.mp4")
        #expect(queued.status == 200, "防：点了说「此来源暂不支持转写」：\(queued.body)")
        await agent.agent.transcriber.idle()
        #expect(ai.heard.map(\.file) == ["1.m4a", "2.m4a", "3.m4a"])
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = \(id)").first?.first?.text)
        #expect(try agent.contents(folder).hasSuffix(TranscribeSourcesTests.section))
        #expect(try await TranscribeTests().search(agent, "第 3 段") == [id])
        let after = try await Self.detail(agent, id).transcript
        #expect(after?.state == .done && after?.segments.map(\.text) == ["第 1 段", "第 2 段", "第 3 段"])
        #expect(try await agent.agent.library.stats().ai.transcribed == 1, "防：设置「统计」里本机视频转的文字不算数")
    }

    @Test("画面搜索：放得了的视频占一段画面（收进来的那份，不在 视频/ 里）；放不了的不占；转出来的话也进按意思搜的正文")
    func passages() throws {
        var reading = LocalFileReading()
        reading.plays = true
        var record = LocalFileRecord(source: "video", id: "a1", file: "旅行.mov", bytes: 9, reading: reading)
        let said = Transcripts.none.setting(record.address, [.init(start: 0, end: 1, text: "海边的灯塔很高很高，走了很久才走到")], by: "假模型")
        let with = LocalContents.render(record, saved: Date(), timeZone: .current, transcripts: said)
        #expect(with.passages.compactMap(\.media) == [.init(kind: .video, path: "旅行.mov")])
        #expect(with.passages.contains { $0.media == nil && $0.text.contains("灯塔") } && with.search.contains("灯塔"))
        record.reading.plays = false
        #expect(LocalContents.render(record, saved: Date(), timeZone: .current).passages.allSatisfy { $0.media == nil })
        record.source = "file"
        record.reading.plays = nil
        #expect(LocalContents.render(record, saved: Date(), timeZone: .current).passages.allSatisfy { $0.media == nil })
    }

    @Test("设置选了下好就自动转：拖进来的自己排上、几个按先后；手动时不排；转过的再拖一回不重转")
    func auto() async throws {
        let ai = try FakeAIServer.start()
        defer { ai.stop() }
        let agent = try await TestAgent.start(transcribeChunk: 10)
        defer { agent.stop() }
        let talk = try await FakeTalk.clip.value
        // 内容不一样才不会被当成同一个文件：后面接一段播放器不理的空白盒子
        let box = Data([0, 0, 0, 8]) + Data("free".utf8)
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        _ = try await Self.added(agent, "手动.mp4", talk)
        await agent.agent.transcriber.idle()
        #expect(ai.heard.isEmpty, "防：选的是手动，拖进来却自己花钱转了")

        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, when: .downloaded)
        ai.hold = 2 // 压着第一个不回，好看排队的先后
        let first = try await Self.added(agent, "一.mp4", talk + box)
        let second = try await Self.added(agent, "二.mp4", talk + box + box)
        let queued = try agent.rows("SELECT item FROM transcriptions ORDER BY rowid").compactMap { $0.first?.integer }
        #expect(queued == [first, second], "防：拖进来没排上，或先后乱了")
        ai.hold = 0
        await agent.agent.transcriber.idle()
        for id in [first, second] { #expect(try await Self.detail(agent, id).transcript?.state == .done) }

        let heard = ai.heard.count
        #expect(try await Self.added(agent, "又一份.mp4", talk + box) == first)
        await agent.agent.transcriber.idle()
        #expect(ai.heard.count == heard, "防：同一个视频再拖一回又转一遍")
    }

    @Test("开机补排：第一步那一版收进来的本机视频补进画面搜索的队伍，只做一回")
    func scenesOnce() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let library = agent.agent.library
        _ = try await Self.added(agent, "一.mp4", Data("视频一".utf8)) // 语义搜索关着：没排
        try await library.setStoredModel(.semantic, Library.StoredModel(on: true))
        try agent.sql("DELETE FROM settings WHERE key = '\(Library.localScenesKey)'")
        await library.queueLocalScenesOnce()
        #expect(try await library.semanticProgress().left == 1, "防：之前收进来的永远搜不到画面")

        try await library.setStoredModel(.semantic, Library.StoredModel(on: false))
        _ = try await Self.added(agent, "二.mp4", Data("视频二".utf8))
        try await library.setStoredModel(.semantic, Library.StoredModel(on: true))
        await library.queueLocalScenesOnce()
        #expect(try await library.semanticProgress().left == 1, "防：每回开机把所有视频重排一遍")
    }

    @Test("用默认程序打开：后台说原件在哪；不在了、别的来源、没有这一条都说找不到，插件要不到")
    func original() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let id = try await Self.added(agent, "老录像.avi", Data("不是真的视频".utf8))
        let found = try await agent.get(LocalFilesAPI.original + "?id=\(id)")
        let path = try JSONDecoder().decode(LocalFilesAPI.Original.self, from: found.data).path
        #expect(path.hasSuffix("老录像.avi") && FileManager.default.fileExists(atPath: path))
        #expect(try await agent.get(LocalFilesAPI.original + "?id=\(id)", origin: "chrome-extension://abc").status == 403)
        #expect(try await agent.get(LocalFilesAPI.original + "?id=999").status == 404)
        #expect(try await agent.get(LocalFilesAPI.original).status == 400)
        try FileManager.default.removeItem(atPath: path)
        #expect(try await agent.get(LocalFilesAPI.original + "?id=\(id)").status == 404)
    }

    @Test("系统读不出声音的格式：装了 ffmpeg 借它取声音；没装、它也取不出照系统的原因说")
    func ffmpeg() async throws {
        let folder = TestTemp.root.appending(path: "himind-ffmpeg-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appending(path: "切"), withIntermediateDirectories: true)
        let video = folder.appending(path: "录像.mkv"), sound = folder.appending(path: "真声音.mp4"), script = folder.appending(path: "ffmpeg")
        try Data("不是系统认得的格式".utf8).write(to: video)
        try await FakeTalk.clip.value.write(to: sound)
        // 假的 ffmpeg：记下交给它的参数，把备好的声音放到最后一个参数说的地方
        let asked = folder.appending(path: "参数")
        try Data("#!/bin/sh\nprintf '%s\\n' \"$@\" > '\(asked.path)'\nfor last; do :; done\ncp '\(sound.path)' \"$last\"\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        let out = folder.appending(path: "切")
        let chunks = try await VideoConverter(candidates: [script]).chunks(video, every: 600, into: out)
        #expect(chunks.count == 1 && (chunks.first?.duration ?? 0) > 2)
        let arguments = try String(contentsOf: asked, encoding: .utf8).split(separator: "\n").map(String.init)
        let limit = try #require(arguments.firstIndex(of: "-protocol_whitelist"), "防：改了后缀的播放列表让 ffmpeg 照里面的网址去联网")
        let input = try #require(arguments.firstIndex(of: "-i"))
        #expect(arguments[limit + 1] == "file" && limit < input, "只许读本机文件，要写在 -i 前面才管得到输入")
        await #expect(throws: AudioChunks.Failure.self) { try await VideoConverter(candidates: []).chunks(video, every: 600, into: out) }
        try Data("#!/bin/sh\nexit 1\n".utf8).write(to: script)
        try? FileManager.default.removeItem(at: out.appending(path: "声音.m4a"))
        await #expect(throws: AudioChunks.Failure.self) { try await VideoConverter(candidates: [script]).chunks(video, every: 600, into: out) }
    }

    @Test("真的 ffmpeg：改名成 .avi、写着网址的播放列表取不出声音，一个请求也不发；正常的 mkv 照样取得出", .enabled(if: VideoConverter.live.program != nil))
    func ffmpegLocalOnly() async throws {
        let server = try FakeImageServer.start()
        defer { server.stop() }
        let folder = TestTemp.root.appending(path: "himind-ffmpeg-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let list = folder.appending(path: "假视频.avi")
        let lines = ["#EXTM3U", "#EXT-X-TARGETDURATION:10", "#EXT-X-MEDIA-SEQUENCE:0", "#EXTINF:10.0,", server.url("/seg.ts"), "#EXT-X-ENDLIST"]
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: list)
        // 输出文件夹先建好：不建的话 ffmpeg 根本起不来，下面两条就什么也没验到
        let first = folder.appending(path: "一")
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        await #expect(throws: AudioChunks.Failure.self) { try await VideoConverter.live.chunks(list, every: 600, into: first) }
        #expect(server.requests("/seg.ts") == 0, "防：拖进来一个假视频，这台电脑就照它写的网址联网")

        // 文件名带冒号也当本机文件读
        let video = folder.appending(path: "会议:第一场.mkv")
        let program = try #require(VideoConverter.live.program)
        let made = await ProgramRun.run(program, ["-nostdin", "-loglevel", "error", "-f", "lavfi", "-i", "sine=duration=2", "-f", "lavfi",
                                                  "-i", "color=black:s=64x64:d=2", "-shortest", video.path],
                                        environment: ["PATH": "/usr/bin:/bin"], in: folder, patience: VideoConverter.soundPatience) { _ in .nothing }
        #expect(made.status == 0)
        let out = folder.appending(path: "二")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let chunks = try await VideoConverter.live.chunks(video, every: 600, into: out)
        #expect(chunks.count == 1 && (chunks.first?.duration ?? 0) > 1)
    }
}
