import Foundation
import Shared
import Testing
@testable import Agent

// 哔哩哔哩的视频文字（哔哩哔哩这条线第 08 张）：登录着存的，在看的那一集的字幕当场就是视频文字；没带来的说清为什么；
// 没有字幕、没下到本机的，转写时只下声音那一份（网页带来的地址，或者下载工具），转完不留。
// 全在本机：假的视频服务器、假的下载工具、假的语音识别服务。样例在 app/Tests/Samples/BiliCollect.json。
// 防：真没有、没登录、没读到混成一句；换一集再存把前一集的字幕弄丢；平台字幕盖掉本机转好、校对过的；以前没转成的一直写着「转写失败」；
// 没答应就下工具；为了转写把整个画面也下一遍；播放地址写进资料库。
@Suite struct BiliCaptionsTests {
    typealias S = ItemDetail.TranscriptSegment
    static let folder = BiliVideoFileTests.partsFolder
    static func part(_ page: Int) -> String { "https://www.bilibili.com/video/BV1Fake00002?p=\(page)" }
    static let heard = [S(start: 0.5, end: 8.2, text: "这一集我们来开榫 先在木料上画线 画线的时候尺子要靠紧"), S(start: 12, end: 14.5, text: "锯的时候慢一点")]

    static func captions(_ page: Int, _ state: String, _ lines: [String] = [], uploader: Bool = false) -> JSONValue {
        let said = lines.enumerated().map { index, words in
            JSONValue.object(["from": .int(Int64(index * 5)), "to": .int(Int64(index * 5 + 2)), "content": .string(words)])
        }
        return .object(["page": .int(Int64(page)), "state": .string(state), "uploader": .bool(uploader), "lines": .array(said)])
    }

    /// 样例里的一条，换一集、换一份字幕；page 是 nil 就是在封面上存的
    static func request(_ name: String, page: Int?, captions: JSONValue?, action: String = "save", seconds: Int = 6, play: JSONValue? = nil) -> JSONValue {
        guard case .object(var body) = BiliVideoFileTests.request(name, page: page, seconds: seconds, play: play, action: action),
              case .object(var raw) = body["raw"] ?? .null else { return .null }
        if page == nil { raw["page"] = nil }
        raw["captions"] = captions
        body["raw"] = .object(raw)
        return .object(body)
    }

    static func transcripts(_ agent: TestAgent, _ folder: String = folder) -> Transcripts {
        Transcripts.read(in: agent.library.appending(path: folder, directoryHint: .isDirectory))
    }

    static func detail(_ agent: TestAgent, _ id: Int64 = 1) async throws -> MediaDetail.Video {
        try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=\(id)").data)
    }

    // MARK: 带来的字幕

    @Test("有字幕的：三四句并成一段、句子之间空一格，停久了断开；写明「哔哩哔哩自动字幕」；内容.md、搜索、详情都有；详情带着这一集的地址")
    func have() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        #expect(try await BiliCollectTests.collect(agent, "parts").body["status"].string == "accepted")
        let saved = Self.transcripts(agent)
        #expect(saved[Self.part(2)] == Self.heard && saved.models[Self.part(2)] == .init(transcribed: "哔哩哔哩自动字幕"), "\(saved)")
        #expect(try agent.contents(Self.folder).hasSuffix("""
            ## 视频文字

            [00:00] 这一集我们来开榫 先在木料上画线 画线的时候尺子要靠紧
            [00:12] 锯的时候慢一点

            """))
        let words = try #require("尺子".addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        let found = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?q=\(words)&limit=10").data)
        #expect(found.items.map(\.url) == ["https://www.bilibili.com/video/BV1Fake00002"])
        let detail = try await Self.detail(agent)
        #expect(detail.transcript?.state == .done && detail.transcript?.segments == Self.heard && detail.uncaptioned == nil, "\(detail)")
        #expect(detail.link == Self.part(2) && detail.file == "2.mp4")
    }

    @Test("没带来的分开说：真没有的不说，没登录、没读到、封面上存的各说各的，照样存；以前存的（没有这一样）算没读到；带来了就不再说")
    func missing() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await BiliCollectTests.collect(agent, "single")
        _ = try await BiliCollectTests.collect(agent, "season")
        let none = try await Self.detail(agent, 1), login = try await Self.detail(agent, 2)
        #expect(none.transcript == nil && none.uncaptioned == nil && none.link == nil, "\(none)")
        #expect(login.transcript == nil && login.uncaptioned == .login, "\(login)")
        #expect(try !agent.contents(BiliCollectTests.videoFolder).contains("## 视频文字"))

        let cases: [(page: Int?, captions: JSONValue?, want: MediaDetail.Uncaptioned?)] = [
            (nil, nil, .unopened), (2, nil, .unread), (2, Self.captions(2, "unread"), .unread), (2, Self.captions(2, "没见过的"), .unread),
            (2, Self.captions(1, "have", ["上一集的"]), .unread), (2, Self.captions(2, "have"), nil),
        ]
        for one in cases {
            let own = try await TestAgent.start(downloadMedia: false)
            defer { own.stop() }
            let reply = try await own.post("/v1/collect", Self.request("parts", page: one.page, captions: one.captions))
            #expect(reply.body["status"].string == "accepted", "\(reply.body)")
            #expect(try await Self.detail(own).uncaptioned == one.want, "\(one)")
        }

        let again = Self.request("season", page: 1, captions: Self.captions(1, "have", ["这一集讲高铁"]), action: "refresh")
        #expect(try await agent.post("/v1/collect", again).body["status"].string == "updated")
        let now = try await Self.detail(agent, 2)
        #expect(now.transcript?.segments.map(\.text) == ["这一集讲高铁"] && now.uncaptioned == nil, "\(now)")
    }

    @Test("两集各存一次：各是各的，内容.md 里写着是第几集；详情放最近存的那一集；UP 主自己传的写「UP 主字幕」")
    func twoParts() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", Self.request("parts", page: 1, captions: Self.captions(1, "have", ["先看刨子的刃口"], uploader: true)))
        #expect(try await Self.detail(agent).link == nil, "第 1 集的地址就是这条收藏的地址")
        _ = try await agent.post("/v1/collect", BiliCollectTests.request("parts", ["action": .string("refresh")]))
        let saved = Self.transcripts(agent)
        #expect(saved[Self.part(1)]?.map(\.text) == ["先看刨子的刃口"] && saved[Self.part(2)] == Self.heard, "\(saved)")
        #expect(saved.models[Self.part(1)]?.transcribed == "哔哩哔哩 UP 主字幕")
        let text = try agent.contents(Self.folder)
        #expect(text.contains("## 视频文字\n\n### P1 认识刨子\n\n[00:00] 先看刨子的刃口\n\n### P2 开榫 \\[上\\]\n\n[00:00] 这一集我们来开榫"), "\(text)")
        #expect(try await Self.detail(agent).transcript?.segments == Self.heard)
    }

    @Test("本机转好、校对过的，再存一次带来平台字幕也不换；带来的字幕变了照新的换；这回没带来的留着上回的")
    func keepsOwn() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", Self.request("parts", page: 2, captions: Self.captions(2, "login")))
        let dir = agent.library.appending(path: Self.folder, directoryHint: .isDirectory)
        let own = [S(start: 0, end: 3, text: "本机转出来的一句。")]
        try Self.transcripts(agent).setting(Self.part(2), own, by: "Qwen3-ASR").settingTidied(Self.part(2), "校对过的一句。", by: "假模型").write(to: dir)
        _ = try await agent.post("/v1/collect", BiliCollectTests.request("parts", ["action": .string("refresh")]))
        let kept = Self.transcripts(agent)
        #expect(kept[Self.part(2)] == own && kept.tidied[Self.part(2)] == "校对过的一句。" && kept.models[Self.part(2)]?.transcribed == "Qwen3-ASR", "\(kept)")

        _ = try await agent.post("/v1/collect", Self.request("parts", page: 1, captions: Self.captions(1, "have", ["旧的"]), action: "refresh"))
        _ = try await agent.post("/v1/collect", Self.request("parts", page: 1, captions: Self.captions(1, "have", ["新的"]), action: "refresh"))
        _ = try await agent.post("/v1/collect", Self.request("parts", page: 1, captions: Self.captions(1, "unread"), action: "refresh"))
        #expect(Self.transcripts(agent)[Self.part(1)]?.map(\.text) == ["新的"])
        #expect(try await Self.detail(agent).uncaptioned == nil, "有文字稿的不说没读到")
    }

    @Test("有字幕的不另转写；没转成的、正在转的碰上重新抓取带来字幕：不再写「转写失败」，转好的也不盖掉字幕")
    func replacesFailed() async throws {
        let site = try await BiliVideoFileTests.site(on: false), ai = try FakeAIServer.start()
        defer { site.stop(); ai.stop() }
        let agent = site.agent
        _ = try await agent.post("/v1/collect", Self.request("parts", page: 2, captions: Self.captions(2, "login")))
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        site.tools.brokenDeno(true)
        #expect(try await agent.startTranscribe(file: "2.mp4", tools: true).status == 200)
        await agent.agent.transcriber.idle()
        #expect(try await Self.detail(agent).transcript?.state == .failed)

        _ = try await agent.post("/v1/collect", BiliCollectTests.request("parts", ["action": .string("refresh")]))
        #expect(try await Self.detail(agent).transcript?.state == .done && agent.rows("SELECT item FROM transcriptions").isEmpty)
        let asked = try await agent.startTranscribe(file: "2.mp4", tools: true)
        #expect(asked.status == 409 && (asked.body["error"].string ?? "").contains("平台字幕"), "\(asked.body)")
        try await agent.agent.library.saveTranscript(.init(item: 1, video: Self.part(2)), [S(start: 0, end: 1, text: "晚到的")], by: "Qwen3-ASR")
        #expect(Self.transcripts(agent)[Self.part(2)] == Self.heard)
    }

    // MARK: 转写时声音从哪来

    @Test("没下到本机的：网页带来的地址还在，只下声音那一份来转，不下画面、不用下载工具；资料库里不多文件、找不到播放地址；下到本机的用本机那份")
    func fromPage() async throws {
        let site = try await BiliVideoFileTests.site(on: false), ai = try FakeAIServer.start()
        defer { site.stop(); ai.stop() }
        _ = try await site.agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        try await site.save("single", play: site.bili.play(page: 1, cid: 1001))
        #expect(try await site.agent.startTranscribe(file: "1.mp4").status == 200, "手上有地址，用不着问要不要下工具")
        await site.agent.agent.transcriber.idle()
        let sound = FakeBiliServer.file(1001, 30_280), picture = FakeBiliServer.file(1001, 30_080)
        #expect(ai.heard.count == 1 && site.bili.requests(sound) > 0 && site.bili.requests(picture) == 0, "\(site.bili.asked())")
        #expect(Self.transcripts(site.agent, BiliCollectTests.videoFolder).models[BiliVideoFileTests.single]?.transcribed == FakeAIServer.model)
        #expect(try site.videos() == ["1.mp4 remote"] && site.tools.ran().isEmpty)
        let leaked = try site.holding(FakeBiliServer.secret) + site.holding(".m4s")
        #expect(leaked.isEmpty, "\(leaked)")

        #expect(try await site.post(MediaAPI.download, ["ids": .array([.int(1)])]).status == 200)
        await site.agent.downloaded()
        #expect(try site.videos() == ["1.mp4 done"])
        let before = site.bili.requests(sound)
        #expect(try await site.agent.startTranscribe(file: "1.mp4").status == 200)
        await site.agent.agent.transcriber.idle()
        #expect(ai.heard.count == 2 && site.bili.requests(sound) == before, "防：下好了的还去网上再下一回")
    }

    @Test("手上没有地址、工具没下过：先问（412）、什么都不排，几条一起转也一样；答应了下工具、只要声音；原视频没有了、只给试看的写清原因")
    func byTool() async throws {
        let site = try await BiliVideoFileTests.site(on: false), ai = try FakeAIServer.start()
        defer { site.stop(); ai.stop() }
        _ = try await site.agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        try await site.save("single")
        try await site.save("season", seconds: 60)
        let many: [String: JSONValue] = ["ids": .array([.int(1)])]
        for reply in [try await site.agent.startTranscribe(file: "1.mp4"), try await site.post(TranscribeAPI.startMany, many)] {
            #expect(reply.status == YouTubeToolsAPI.needStatus && reply.body["error"].string == YouTubeToolsAPI.needToTranscribeBili, "\(reply.body)")
        }
        #expect(try await site.post(TranscribeAPI.startMany, many.merging(["tools": .string("好")]) { $1 }).status == 400)
        #expect(try site.agent.rows("SELECT item FROM transcriptions").isEmpty && site.tools.requests(YouTubeTranscribeTests.api) == 0)

        let agreed = try await site.post(TranscribeAPI.startMany, many.merging(["tools": .bool(true)]) { $1 })
        #expect(agreed.body["queued"].int == 1, "\(agreed.body)")
        await site.agent.agent.transcriber.idle()
        #expect(Self.transcripts(site.agent, BiliCollectTests.videoFolder)[BiliVideoFileTests.single] == TranscribeTests.segments(from: 1).prefix(1).map { $0 })
        let ran = site.tools.ran()
        #expect(ran.count == 1 && ran[0].contains("-f ba[acodec^=mp4a]/b[ext=mp4]") && ran[0].hasSuffix("-- \(BiliVideoFileTests.single)"), "\(ran)")
        #expect(try site.videos() == ["1.mp4 remote", "1.mp4 remote"])

        #expect(try await site.agent.startTranscribe(id: 2, file: "1.mp4").status == 200, "工具下过了不再问")
        await site.agent.agent.transcriber.idle()
        #expect(try await Self.detail(site.agent, 2).transcript?.error == "只能下载 00:03 的试看片段，完整视频 01:00，无法转写")
        site.tools.said("ERROR: BV1Fake00003: An extractor error has occurred. (caused by KeyError('bvid'))")
        site.bili.say(-404, about: "BV1Fake00003")
        #expect(try await site.agent.startTranscribe(id: 2, file: "1.mp4").status == 200)
        await site.agent.agent.transcriber.idle()
        #expect(try await Self.detail(site.agent, 2).transcript?.error == Library.videoGone)
    }
}
