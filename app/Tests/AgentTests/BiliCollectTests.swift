import Foundation
import Shared
import Testing
@testable import Agent

// 哔哩哔哩的视频和图文从插件交给后台（哔哩哔哩这条线第 02 张）：一个 BV 号一条、内容.md、列表那张卡片、视频和图文的详情、作者主页。
// 样例在 app/Tests/Samples/BiliCollect.json（全是编的，插件的检查照同一份）。
// 防：收不进、多集的记成好几条、分集认错正在看哪一集、图床的 http 地址原样记下、番剧课程直播也收、没有图的动态让列表读不出来。
@Suite struct BiliCollectTests {
    static let videoFolder = "收藏/哔哩哔哩/@虚构的观星人/2026-11-08 山顶看一夜星星（延时）"
    static let opusFolder = "收藏/哔哩哔哩/@虚构的观星人/2026-11-08 想和星空合个影"

    static let samples: JSONValue = {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/BiliCollect.json")
        return (try? JSONValue.parse(Data(contentsOf: file))) ?? .null
    }()

    /// 样例里的一条请求，改掉点名的几样
    static func request(_ name: String, _ changes: [String: JSONValue] = [:]) -> JSONValue {
        guard case .object(var body) = samples[name] else { return .null }
        body.merge(changes) { _, new in new }
        return .object(body)
    }

    /// 样例里那一条的 raw，改掉 videoData 或 opus 里点名的几样
    static func raw(_ name: String, _ key: String, _ changes: [String: JSONValue]) -> JSONValue {
        guard case .object(var raw) = samples[name]["raw"], case .object(var inner) = raw[key] ?? .null else { return .null }
        inner.merge(changes) { _, new in new }
        raw[key] = .object(inner)
        return .object(raw)
    }

    static func collect(_ agent: TestAgent, _ name: String) async throws -> TestAgent.Reply {
        try await agent.post("/v1/collect", request(name))
    }

    @Test("视频收成一条：来源哔哩哔哩、编号是 BV 号、作者编号是 UP 主的 mid；链接照 BV 号拼；头像换成 https 记下要下；原始数据原样留着")
    func collects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await Self.collect(agent, "single")
        #expect(reply.status == 200 && reply.body["status"].string == "accepted", "\(reply.body)")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("bili") && item["source_id"] == .text("BV1Fake00001"))
        #expect(item["author_id"] == .text("100000001") && item["author_handle"] == .text("虚构的观星人"))
        #expect(item["url"] == .text("https://www.bilibili.com/video/BV1Fake00001") && item["folder"] == .text(Self.videoFolder))
        #expect(try agent.rows("SELECT source, author_id, url FROM avatars")
            == [[.text("bili"), .text("100000001"), .text("https://i0.hdslb.com/bfs/face/fake-face-1.jpg")]])
        let raw = try agent.rawData(Self.videoFolder)
        #expect(raw["source"] == .string("bili") && raw["id"] == .string("BV1Fake00001") && raw["raw"] == Self.samples["single"]["raw"])
    }

    @Test("内容.md：开头作者、发布、时长、链接、标签、几个数；标题、封面、视频、简介（记号转义）；一集的不写分集")
    func videoContents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await Self.collect(agent, "single")
        #expect(try agent.contents(Self.videoFolder) == """
            ---
            来源: 哔哩哔哩
            作者: "虚构的观星人"
            发布: 2026-11-08 20:00
            保存: 2026-11-10 09:00
            时长: 03:49
            链接: https://www.bilibili.com/video/BV1Fake00001
            标签: "星空、延时摄影"
            数据: 播放 123456 · 点赞 8000 · 投币 2000 · 收藏 3000
            ---

            # 山顶看一夜星星（延时）

            ![视频封面](https://i0.hdslb.com/bfs/archive/fake-cover-1.jpg)

            ![视频](https://www.bilibili.com/video/BV1Fake00001?p=1)

            第一次拍 \\*星轨\\*，
            在山顶守了一整夜。

            """)
    }

    @Test("多集的一个 BV 一条：分集一集一行带地址和时长，标出存的时候在看第几集；记号照样转义")
    func parts() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await Self.collect(agent, "parts")
        let text = try agent.contents("收藏/哔哩哔哩/@虚构的木匠/2026-11-08 虚构的木工入门课")
        #expect(text.hasSuffix("""
            ## 分集

            1. [认识刨子](https://www.bilibili.com/video/BV1Fake00002) 10:00
            2. [开榫 \\[上\\]](https://www.bilibili.com/video/BV1Fake00002?p=2) 08:20（存的时候在看）
            3. [开榫 \\[下\\]](https://www.bilibili.com/video/BV1Fake00002?p=3) 06:40

            ## 视频文字

            [00:00] 这一集我们来开榫 先在木料上画线 画线的时候尺子要靠紧
            [00:12] 锯的时候慢一点

            """), "\(text)")
        #expect(try agent.items().count == 1)
    }

    @Test("在封面上存的多集视频（没说在看第几集）：分集照列，哪一集都不标「存的时候在看」")
    func partsFromCover() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        guard case .object(var raw) = Self.samples["parts"]["raw"] else { throw Rejection.badRequest("样例里没有 parts") }
        raw["page"] = nil
        let reply = try await agent.post("/v1/collect", Self.request("parts", ["raw": .object(raw)]))
        #expect(reply.body["status"].string == "accepted", "\(reply.body)")
        let text = try agent.contents("收藏/哔哩哔哩/@虚构的木匠/2026-11-08 虚构的木工入门课")
        #expect(text.contains("1. [认识刨子](https://www.bilibili.com/video/BV1Fake00002) 10:00\n"), "\(text)")
        #expect(!text.contains("存的时候在看"), "\(text)")
    }

    @Test("合集里的一条：和别的视频一样各存各的，开头记下是哪个合集")
    func inSeason() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await Self.collect(agent, "season")
        let text = try agent.contents("收藏/哔哩哔哩/@虚构的铁道迷/2026-11-08 高铁为什么这么稳")
        #expect(text.contains("\n合集: \"虚构的高铁科普\"\n") && !text.contains("## 分集"), "\(text)")
    }

    @Test("图文：开头链接和几个数；标题、照页面先后的字和图，@ 人和表情照字写；图地址换成 https；第一张不管设置都下，别的没下的记原地址")
    func opus() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let reply = try await Self.collect(agent, "opus")
        #expect(reply.body["status"].string == "accepted", "\(reply.body)")
        #expect(try agent.contents(Self.opusFolder) == """
            ---
            来源: 哔哩哔哩
            作者: "虚构的观星人"
            发布: 2026-11-08 20:00
            保存: 2026-11-10 09:00
            链接: https://www.bilibili.com/opus/900000000000000001
            数据: 点赞 4 · 投币 0 · 收藏 2
            ---

            # 想和星空合个影

            一、拍摄时间：凌晨两点

            ![图片 1](https://i0.hdslb.com/bfs/article/fake-pic-1.jpg)

            @虚构的朋友 借的三脚架 \\[笑哭\\]

            ![图片 2](https://i0.hdslb.com/bfs/article/fake-pic-2.jpg)

            """)
        let files = Dictionary(uniqueKeysWithValues: try agent.rows("SELECT name, state FROM files").map { ($0[0].text ?? "", $0[1]) })
        #expect(files["1.webp"] != .text("remote") && files["2.webp"] == .text("remote"), "\(files)")
    }

    @Test("列表那张卡片：视频带时长、播放数、点赞数、封面宽高；图文记几张图")
    func listCards() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await Self.collect(agent, "single")
        _ = try await Self.collect(agent, "opus")
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=bili&limit=10").data)
        let video = try #require(page.items.first { $0.duration != nil })
        #expect(video.lead == "山顶看一夜星星（延时）" && video.duration == "3:49" && video.noteCount == nil && video.authorName == "虚构的观星人")
        #expect(video.stats?.likes == 8000 && video.stats?.views == 123_456 && video.stats?.replies == 321 && video.stats?.reposts == 500)
        #expect(video.media.map { "\($0.kind) \($0.width)x\($0.height)" } == ["video 3840x2160"])
        let note = try #require(page.items.first { $0.duration == nil })
        #expect(note.lead == "想和星空合个影" && note.noteCount == 2 && note.stats?.likes == 4)
    }

    @Test("视频详情：简介、画面比例，没下到本机的没有能放的地址；图文没有视频详情")
    func details() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await Self.collect(agent, "single")
        _ = try await Self.collect(agent, "opus")
        let ids = try agent.rows("SELECT id, source_id FROM items")
        let video = try #require(ids.first { $0[1] == .text("BV1Fake00001") }?[0].integer)
        let opus = try #require(ids.first { $0[1] != .text("BV1Fake00001") }?[0].integer)
        let reply = try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=\(video)").data)
        var wanted = MediaDetail.Video(id: video, summary: "第一次拍 *星轨*，\n在山顶守了一整夜。", play: "",
                                       ratio: .init(width: 3840, height: 2160), file: "1.mp4", state: .remote)
        wanted.player = "https://player.bilibili.com/player.html?bvid=BV1Fake00001&p=1&autoplay=1&danmaku=0"
        wanted.counts = .init(views: 123_456, likes: 8000, coins: 2000, favorites: 3000)
        #expect(reply == wanted, "只有一集的不写有哪几集：\(reply)")
        #expect(try await agent.get("\(MediaDetail.path)?id=\(opus)").status == 404)
        #expect(try await agent.get("\(NoteAPI.path)?id=\(video)").status == 404)
        let note = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(opus)").data)
        #expect(note.text == "一、拍摄时间：凌晨两点\n@虚构的朋友 借的三脚架 [笑哭]")
        #expect(note.images.map { "\($0.width)x\($0.height)" } == ["3314x2480", "1080x1440"])
    }

    @Test("没有图的动态收得下，列表记 0 张（照图文画）；详情只有字")
    func textOnly() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let words = JSONValue.object(["para_type": .int(1), "text": .object(["nodes": .array([.object(["word": .object(["words": .string("只有一句话")])])])])])
        let content = JSONValue.object(["module_type": .string("MODULE_TYPE_CONTENT"), "module_content": .object(["paragraphs": .array([words])])])
        let author = try #require(Self.samples["opus"]["raw"]["opus"]["modules"].array?[1])
        let raw = Self.raw("opus", "opus", ["modules": .array([author, content])])
        let reply = try await agent.post("/v1/collect", Self.request("opus", ["raw": raw]))
        #expect(reply.body["status"].string == "accepted", "\(reply.body)")
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=bili&limit=10").data)
        #expect(page.items.map(\.noteCount) == [0] && page.items.first?.lead == "只有一句话")
    }

    @Test("同一条再存是存过了；重新抓取照这次的换掉（换了在看的那一集）")
    func again() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await Self.collect(agent, "parts")
        #expect(try await Self.collect(agent, "parts").body["status"].string == "already_collected")
        var raw = Self.samples["parts"]["raw"]
        if case .object(var fields) = raw {
            fields["page"] = .int(3)
            raw = .object(fields)
        }
        let refreshed = try await agent.post("/v1/collect", Self.request("parts", ["action": .string("refresh"), "raw": raw]))
        #expect(refreshed.body["status"].string == "updated", "\(refreshed.body)")
        #expect(try agent.items().count == 1)
        let text = try agent.contents("收藏/哔哩哔哩/@虚构的木匠/2026-11-08 虚构的木工入门课")
        #expect(text.contains("06:40（存的时候在看）"), "\(text)")
    }

    @Test("作者资料卡的主页是 UP 主的空间")
    func authorPage() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await Self.collect(agent, "single")
        let profile = try await agent.get("\(AuthorAPI.profile)?source=bili&id=100000001")
        #expect(profile.body["url"].string == "https://space.bilibili.com/100000001")
    }

    @Test("拒收：番剧、课程、直播，种类不对、编号对不上、读不出编号标题作者、内容是空的；什么都不存")
    func refuses() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        func bad(_ changes: [String: JSONValue], _ name: String = "single") -> JSONValue { Self.request(name, changes) }
        let cases: [(JSONValue, String)] = [
            (bad(["page_url": .string("https://www.bilibili.com/bangumi/play/ep1")]), "番剧"),
            (bad(["page_url": .string("https://www.bilibili.com/cheese/play/ep1")]), "番剧"),
            (bad(["page_url": .string("https://live.bilibili.com/100")]), "番剧"),
            (bad(["raw": Self.raw("single", "videoData", ["redirect_url": .string("https://www.bilibili.com/bangumi/play/ep1")])]), "番剧"),
            (bad(["root": .object(["kind": .string("tweet"), "id": .string("BV1Fake00001")])]), "只能是视频或图文"),
            (bad(["root": .object(["kind": .string("video"), "id": .string("BV1Fake00009")])]), "对不上"),
            (bad(["raw": Self.raw("single", "videoData", ["bvid": .string("av170001")])]), "编号"),
            (bad(["raw": Self.raw("single", "videoData", ["title": .string("  ")])]), "标题"),
            (bad(["raw": Self.raw("single", "videoData", ["owner": .object([:])])]), "UP 主"),
            (bad(["raw": Self.raw("opus", "opus", ["modules": .array([])])], "opus"), "作者"),
        ]
        for (body, reason) in cases {
            let reply = try await agent.post("/v1/collect", body)
            #expect(reply.body["status"].string == "rejected" && (reply.body["error"].string ?? "").contains(reason), "\(reason) \(reply.body)")
        }
        #expect(try agent.items().isEmpty)
    }
}
