import AVFoundation
import Foundation
import Shared
import Testing
@testable import Agent

// 哔哩哔哩的视频下到本机（哔哩哔哩这条线第 06 张）：网页带来的播放地址能用就直接下，不能用换下载工具；工具没下过的先问用户。
// 全在本机：假视频服务器和接口（FakeBiliServer）、假 GitHub 和假 yt-dlp（FakeYouTubeTools）；6 秒的画面配 3 秒的声音，合成一个 6 秒的。
// 防：多集的一下全下下来；换一集再存把前一集弄丢；播放地址（里面有账号编号）留在资料库里；地址失效了就算没下成；
// 没答应就下工具；只给看一段的试看当成整个视频存下；原网站没有了的一直重试。
@Suite struct BiliVideoFileTests {
    static let single = "https://www.bilibili.com/video/BV1Fake00001?p=1"
    static let partsFolder = "收藏/哔哩哔哩/@虚构的木匠/2026-11-08 虚构的木工入门课"

    struct Site {
        let bili: FakeBiliServer
        let tools: FakeYouTubeTools
        let agent: TestAgent

        func stop() {
            agent.stop()
            tools.stop()
            bili.stop()
        }

        /// 存一条；seconds 是页面上写每集多长，page 是在看第几集，play 是网页带来的播放地址
        @discardableResult
        func save(_ name: String, page: Int? = nil, seconds: Int = 6, play: JSONValue? = nil, action: String = "save") async throws -> String? {
            let reply = try await agent.post("/v1/collect", BiliVideoFileTests.request(name, page: page, seconds: seconds, play: play, action: action))
            await agent.downloaded()
            return reply.body["status"].string
        }

        /// 工具已经下好了的
        func installTools() async throws {
            _ = try await agent.agent.downloads.fetcher.bili?.tools.prepare()
        }

        /// 登记了的视频：「文件名 下没下 原因」
        func videos() throws -> [String] {
            try agent.rows("SELECT name, state, COALESCE(error, '') FROM files WHERE kind = 'video' ORDER BY item_id, name")
                .map { $0.compactMap(\.text).joined(separator: " ").trimmingCharacters(in: .whitespaces) }
        }

        func post(_ path: String, _ fields: [String: JSONValue]) async throws -> TestAgent.Reply {
            try await agent.send("POST", path, body: try JSONValue.object(fields).encoded(), origin: nil)
        }

        func detail(_ id: Int64 = 1) async throws -> MediaDetail.Video {
            try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=\(id)").data)
        }

        /// 整个资料库（数据库也在里面）里哪些文件写着这几个字
        func holding(_ words: String) throws -> [String] {
            let files = FileManager.default.enumerator(at: agent.library, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
            return files.filter { !$0.hasDirectoryPath && (try? Data(contentsOf: $0))?.firstRange(of: Data(words.utf8)) != nil }.map(\.lastPathComponent)
        }
    }

    /// on：开着「下载媒体」、勾着哔哩哔哩的视频
    static func site(on: Bool = true) async throws -> Site {
        let bili = try FakeBiliServer.start(), tools = try await FakeYouTubeTools.start()
        let agent = try await TestAgent.start(downloadMedia: false, youtubeTools: tools, bili: bili)
        if on { try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.bili.id])) }
        return Site(bili: bili, tools: tools, agent: agent)
    }

    static func request(_ name: String, page: Int?, seconds: Int, play: JSONValue?, action: String) -> JSONValue {
        guard case .object(var raw) = BiliCollectTests.samples[name]["raw"], case .object(var video) = raw["videoData"] ?? .null else { return .null }
        video["duration"] = .int(Int64(seconds))
        video["pages"] = .array((video["pages"]?.array ?? []).map { part in
            guard case .object(var fields) = part else { return part }
            fields["duration"] = .int(Int64(seconds))
            return .object(fields)
        })
        raw["videoData"] = .object(video)
        if let page { raw["page"] = .int(Int64(page)) }
        var changes: [String: JSONValue] = ["raw": .object(raw), "action": .string(action)]
        if let play { changes["play"] = play }
        return BiliCollectTests.request(name, changes)
    }

    @Test("网页带来播放地址：带着来路一段段直接下，画面声音合成 视频/1.mp4，不用下载工具；详情放本机那份；播放地址在资料库里哪都找不到")
    func straight() async throws {
        let site = try await Self.site()
        defer { site.stop() }
        #expect(try await site.save("single", play: site.bili.play(page: 1, cid: 1001)) == "accepted")
        #expect(try site.videos() == ["1.mp4 done"])
        #expect(site.tools.ran().isEmpty && site.tools.requests(YouTubeTranscribeTests.api) == 0, "防：直接下得了还去下工具")
        #expect(site.bili.asked().allSatisfy { $0.hasPrefix("bytes=") }, "\(site.bili.asked())")

        let file = site.agent.library.appending(path: BiliCollectTests.videoFolder + "/视频/1.mp4")
        let asset = AVURLAsset(url: file)
        let kinds = try await asset.load(.tracks).map(\.mediaType)
        #expect(kinds.contains(.video) && kinds.contains(.audio), "\(kinds)")
        #expect(try site.agent.contents(BiliCollectTests.videoFolder).contains("\n![视频](视频/1.mp4)\n"))
        let detail = try await site.detail()
        #expect(detail.play.hasPrefix("himind://files/item/1/1.mp4") && detail.file == "1.mp4" && detail.state == .done && detail.error == nil, "\(detail)")
        #expect(try await site.agent.get("\(ListImage.prefix)/item/1/1.mp4").data == Data(contentsOf: file), "防：窗口不认这个文件名，下好了放不了")

        #expect(try site.holding("BV1Fake00001").contains("内容.md"), "（检查自己的准备）翻得到资料库里的字")
        let leaked = try site.holding(FakeBiliServer.secret) + site.holding(".m4s")
        #expect(leaked.isEmpty, "防：带着账号编号的播放地址写进资料库：\(leaked)")
        #expect(try site.agent.rows("SELECT url FROM files WHERE kind = 'video'") == [[.text(Self.single)]])
    }

    @Test("最清楚的那档只有 HEVC、没有声音的：照下，文件头里的记号换成苹果认的（防：下好了打不开）")
    func hevc() async throws {
        let site = try await Self.site()
        defer { site.stop() }
        let play = site.bili.play(page: 1, cid: 1001, quality: 120, codecs: "hev1.1.6.L153.90", sound: false)
        #expect(try await site.save("single", play: play) == "accepted")
        #expect(try site.videos() == ["1.mp4 done"] && site.tools.ran().isEmpty)
        let file = try Data(contentsOf: site.agent.library.appending(path: BiliCollectTests.videoFolder + "/视频/1.mp4"))
        #expect(file.range(of: Data("hvc1".utf8)) != nil && file.range(of: Data("hev1".utf8)) == nil)
    }

    @Test("没勾哔哩哔哩的视频：只登记不下，内容.md 写视频页的地址；单独下载、删除已下载的都行")
    func onDemand() async throws {
        let site = try await Self.site(on: false)
        defer { site.stop() }
        try await site.save("single", play: site.bili.play(page: 1, cid: 1001))
        #expect(try site.videos() == ["1.mp4 remote"] && site.bili.asked().isEmpty)
        #expect(try site.agent.contents(BiliCollectTests.videoFolder).contains("\n![视频](\(Self.single))\n"))
        var detail = try await site.detail()
        #expect(detail.play.isEmpty && detail.file == "1.mp4" && detail.state == .remote, "\(detail)")

        let started = try await site.post(MediaAPI.download, ["ids": .array([.int(1)]), "file": .string("1.mp4")])
        #expect(started.status == 200, "带着播放地址的不用问工具：\(started.body)")
        await site.agent.downloaded()
        #expect(try site.videos() == ["1.mp4 done"] && site.tools.ran().isEmpty)
        #expect(try await site.post(MediaAPI.remove, ["ids": .array([.int(1)]), "file": .string("1.mp4")]).status == 200)
        detail = try await site.detail()
        #expect(try site.videos() == ["1.mp4 remote"] && detail.play.isEmpty)
    }

    @Test("多集的只下存的时候在看的那一集；换一集再存两集都在，下好的不重下；再存一次什么都不变")
    func parts() async throws {
        let site = try await Self.site()
        defer { site.stop() }
        try await site.save("parts", page: 2, play: site.bili.play(page: 2, cid: 2002))
        #expect(try site.videos() == ["2.mp4 done"])
        #expect(try site.agent.contents(Self.partsFolder).contains("\n![视频 P2](视频/2.mp4)\n"))
        let second = site.agent.library.appending(path: Self.partsFolder + "/视频/2.mp4"), bytes = try Data(contentsOf: second)

        #expect(try await site.save("parts", page: 3, play: site.bili.play(page: 3, cid: 2003), action: "refresh") == "updated")
        #expect(try site.videos() == ["2.mp4 done", "3.mp4 done"])
        #expect(try Data(contentsOf: second) == bytes && site.bili.requests(FakeBiliServer.file(2002, 30_080)) == 1, "防：换一集把下好的重下、弄丢")
        let detail = try await site.detail()
        #expect(detail.file == "3.mp4" && detail.state == .done, "详情放最近存的那一集：\(detail)")
        for name in ["2.mp4", "3.mp4"] {
            let place = try await site.agent.agent.library.semanticHitPlace(item: 1, media: .init(kind: .video, path: "视频/\(name)"))
            #expect(place.tile == 0, "按意思搜到哪一集，给的都是那一张封面：\(name) \(place)")
        }

        try await site.save("parts", page: 2, action: "refresh")
        #expect(try site.videos() == ["2.mp4 done", "3.mp4 done"])
        #expect(site.bili.asked().count == 4, "两集各一份画面一份声音，不多要：\(site.bili.asked())")
    }

    @Test("35 集的：整条下载、补下载都只下存的那一集")
    func manyParts() async throws {
        let site = try await Self.site(on: false)
        defer { site.stop() }
        try await site.installTools()
        guard case .object(var body) = Self.request("parts", page: 7, seconds: 6, play: nil, action: "save"), case .object(var raw) = body["raw"] ?? .null,
              case .object(var video) = raw["videoData"] ?? .null else { throw Rejection.badRequest("样例里没有 parts") }
        video["pages"] = .array((1...35).map { page in
            .object(["cid": .int(Int64(5000 + page)), "page": .int(Int64(page)), "part": .string("第 \(page) 课"), "duration": .int(6)])
        })
        raw["videoData"] = .object(video)
        body["raw"] = .object(raw)
        #expect(try await site.agent.post("/v1/collect", .object(body)).body["status"].string == "accepted")
        await site.agent.downloaded()

        let choice: [String: JSONValue] = ["images": .array([]), "videos": .array([.string("bili")])]
        let plan = try WindowAPI.decoder.decode(BackfillAPI.Plan.self, from: try await site.post(BackfillAPI.plan, choice).data)
        #expect(plan.videos == 1, "防：整门课三十五集都算进去：\(plan)")
        #expect(try await site.post(MediaAPI.download, ["ids": .array([.int(1)])]).status == 200)
        await site.agent.downloaded()
        #expect(try site.videos() == ["7.mp4 done"])
        #expect(site.tools.ran().count == 1 && site.tools.ran()[0].hasSuffix("-- https://www.bilibili.com/video/BV1Fake00002?p=7"), "\(site.tools.ran())")
    }

    @Test("地址失效（403）、带来的是别的视频的：工具下过就换工具下，一回取画面和声音，不借 Chrome 的登录")
    func switchesToTool() async throws {
        let site = try await Self.site()
        defer { site.stop() }
        try await site.installTools()
        site.bili.refuse(FakeBiliServer.file(1001, 30_080))
        try await site.save("single", play: site.bili.play(page: 1, cid: 1001))
        #expect(try site.videos() == ["1.mp4 done"])
        #expect(site.bili.requests(FakeBiliServer.file(1001, 30_080)) == 2, "先试过直接下")

        // 网页没刷新就换了一条：页面上那份还是上一条的（cid 对不上），不能拿来下
        try await site.save("parts", page: 1, play: site.bili.play(page: 1, cid: 1001))
        #expect(try site.videos() == ["1.mp4 done", "1.mp4 done"])
        let ran = site.tools.ran()
        #expect(ran.count == 2 && ran[1].hasSuffix("-- https://www.bilibili.com/video/BV1Fake00002?p=1"), "防：存的是这一条、下的是上一条：\(ran)")
        #expect(ran.allSatisfy { $0.contains("-S quality,res,fps,vcodec:h264") && !$0.contains("--cookies-from-browser") })
        #expect(site.bili.requests(FakeBiliServer.file(1001, 30_080)) == 2)
    }

    @Test("网页没登录、只给到低清：工具下过就用工具拿更清楚的，没下过就先用网页给的")
    func limited() async throws {
        let site = try await Self.site()
        defer { site.stop() }
        try await site.save("single", play: site.bili.play(page: 1, cid: 1001, quality: 32))
        #expect(try site.videos() == ["1.mp4 done"] && site.tools.ran().isEmpty)
        try await site.installTools()
        try await site.save("parts", page: 2, play: site.bili.play(page: 2, cid: 2002, quality: 32))
        #expect(site.tools.ran().count == 1 && site.bili.requests(FakeBiliServer.file(2002, 30_032)) == 0)
    }

    @Test("工具没下过：自动下的记成没下成、写明缺什么，不自己去下工具；点下载先回 412，答应了下工具，以前因为没工具没下成的一起下好")
    func asksForTool() async throws {
        let site = try await Self.site()
        defer { site.stop() }
        try await site.save("single")
        try await site.save("parts", page: 2)
        #expect(try site.videos() == ["1.mp4 failed \(BiliVideoFile.noTool)", "2.mp4 failed \(BiliVideoFile.noTool)"])
        #expect(site.tools.requests(YouTubeTranscribeTests.api) == 0, "防：没答应就下工具")
        let detail = try await site.detail()
        #expect(detail.state == .failed && detail.error == BiliVideoFile.noTool && detail.play.isEmpty, "\(detail)")
        let state = try WindowAPI.decoder.decode(MediaAPI.State.self, from: try await site.post(MediaAPI.state, ["ids": .array([.int(1)])]).data)
        #expect(state.videos.failed == 1 && state.reason == BiliVideoFile.noTool, "\(state)")

        let wanted: [String: JSONValue] = ["ids": .array([.int(1)]), "file": .string("1.mp4")]
        let asked = try await site.post(MediaAPI.download, wanted)
        #expect(asked.status == YouTubeToolsAPI.needStatus && asked.body["error"].string == YouTubeToolsAPI.needForBili, "\(asked.body)")
        let choice: [String: JSONValue] = ["images": .array([]), "videos": .array([.string("bili")])]
        #expect(try await site.post(BackfillAPI.start, choice).status == YouTubeToolsAPI.needStatus)
        #expect(site.tools.requests(YouTubeTranscribeTests.api) == 0 && site.tools.ran().isEmpty)
        #expect(try await site.post(MediaAPI.download, wanted.merging(["tools": .string("好")]) { $1 }).status == 400)

        #expect(try await site.post(MediaAPI.download, wanted.merging(["tools": .bool(true)]) { $1 }).status == 200)
        await site.agent.downloaded()
        #expect(try site.videos() == ["1.mp4 done", "2.mp4 done"])
        #expect(try await site.post(MediaAPI.download, wanted).status == 200, "下过一回以后不再问")
    }

    @Test("补下载：没答应先回 412、一件都不排；答应了下工具、补好，以前因为没工具没下成的也下好")
    func backfill() async throws {
        let site = try await Self.site(on: false)
        defer { site.stop() }
        try await site.save("single")
        try await site.agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.bili.id]))
        try await site.save("parts", page: 1)
        let choice: [String: JSONValue] = ["images": .array([]), "videos": .array([.string("bili")])]
        #expect(try await site.post(BackfillAPI.start, choice).status == YouTubeToolsAPI.needStatus)
        #expect(try site.videos() == ["1.mp4 remote", "1.mp4 failed \(BiliVideoFile.noTool)"])
        #expect(try await site.post(BackfillAPI.start, choice.merging(["tools": .bool(true)]) { $1 }).status == 200)
        await site.agent.backfilled()
        await site.agent.downloaded()
        #expect(try site.videos() == ["1.mp4 done", "1.mp4 done"])
    }

    @Test("导出：没下的现下，要工具的先问；导成一个 mp4，资料库里不多东西")
    func exports() async throws {
        let site = try await Self.site(on: false)
        defer { site.stop() }
        try await site.save("single")
        let out = TestTemp.root.appending(path: "himind-bili-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out) }
        func export(_ agreed: Bool?) async throws -> TestAgent.Reply {
            let video = ExportAPI.Video(file: "1.mp4", lines: 0, name: "山顶")
            let request = ExportAPI.Request(ids: [1], format: .video, folder: out.path, video: video, tools: agreed)
            return try await site.agent.send("POST", ExportAPI.start, body: try JSONEncoder().encode(request), origin: nil)
        }
        let asked = try await export(nil)
        #expect(asked.status == YouTubeToolsAPI.needStatus && asked.body["error"].string == YouTubeToolsAPI.needForBili, "\(asked.body)")
        #expect(try await export(true).status == 200)
        await site.agent.agent.exporter.idle()
        let state = await site.agent.agent.exporter.state()
        #expect(state.phase == .done && state.failures.isEmpty, "\(state)")
        #expect(FileManager.default.fileExists(atPath: out.appending(path: "山顶.mp4").path))
        #expect(try site.videos() == ["1.mp4 remote"], "导出不写资料库")
    }

    @Test("只给看一段的试看：下来比页面上写的短很多，算没下成、写明多长，不存半截")
    func trial() async throws {
        let site = try await Self.site()
        defer { site.stop() }
        try await site.save("single", seconds: 600, play: site.bili.play(page: 1, cid: 1001))
        let wanted = ["1.mp4 failed 只能下载 00:06 的试看片段，完整视频 10:00，未保存"]
        #expect(try site.videos() == wanted, "防：写成缺工具，用户白下一回")
        try await site.installTools()
        await site.agent.agent.downloads.fetcher.bili?.plays.drop(BiliPart(id: "BV1Fake00001", page: 1))
        #expect(try await site.post(MediaAPI.download, ["ids": .array([.int(1)])]).status == 200)
        await site.agent.downloaded()
        #expect(try site.videos() == wanted)
        #expect(!FileManager.default.fileExists(atPath: site.agent.library.appending(path: BiliCollectTests.videoFolder + "/视频/1.mp4").path))
    }

    @Test("工具没下成的先问哔哩哔哩还在不在：没有了的记成拿不到、不再试；在审核、没连上的各写各的")
    func gone() async throws {
        let site = try await Self.site()
        defer { site.stop() }
        try await site.installTools()
        site.tools.said("ERROR: BV1Fake00001: An extractor error has occurred. (caused by KeyError('bvid'))")
        site.bili.say(62002, about: "BV1Fake00001")
        try await site.save("single")
        #expect(try site.videos() == ["1.mp4 gone \(Library.videoGone)"])
        site.bili.say(62004, about: "BV1Fake00002")
        try await site.save("parts", page: 1)
        #expect(try site.videos().last == "1.mp4 failed 视频正在审核，暂时无法下载")
        site.bili.say(0, about: "BV1Fake00002")
        site.tools.said("ERROR: [BiliBili] 1Fake00002: This is a supporter-only video, only the preview will be extracted")
        #expect(try await site.post(MediaAPI.download, ["ids": .array([.int(2)])]).status == 200)
        await site.agent.downloaded()
        #expect(try site.videos().last == "1.mp4 failed 此视频需要充电或开通大会员才能观看，无法下载")
    }

    @Test("工具说的话认成给用户看的原因；认不出的不瞎猜")
    func reasons() {
        let cases = [
            ("ERROR: This video is for premium members only", "此视频需要充电或开通大会员才能观看，无法下载", false),
            ("ERROR: This video may be deleted or geo-restricted. You might want to try a VPN", "哔哩哔哩限制了可观看此视频的地区，无法下载", false),
            ("ERROR: Unable to download JSON metadata: HTTP Error 412: Precondition Failed", "哔哩哔哩暂时限制下载，请稍后重试", true),
            ("ERROR: Unable to download webpage: The read operation timed out", "无法连接网络", true),
        ]
        for (said, wanted, again) in cases {
            let found = BiliVideoFile.reason(said)
            #expect(found?.description == wanted && (found?.kind == .retryLater) == again, "\(said) → \(String(describing: found))")
        }
        #expect(BiliVideoFile.reason("ERROR: something nobody has seen") == nil)
    }

    @Test("以前存的（没登记视频）：开后台补记一遍，只记不下；换一台后台接着认得")
    func recordsOld() async throws {
        let site = try await Self.site()
        defer { site.stop() }
        try await site.save("single", play: site.bili.play(page: 1, cid: 1001))
        let folder = site.agent.library.appending(path: BiliCollectTests.videoFolder)
        // 装回这一版以前的样子：原始数据里没有登记哪几集，库里没有这个视频
        let rawFile = folder.appending(path: Library.rawDataFile)
        guard case .object(var raw) = try JSONValue.parse(Data(contentsOf: rawFile)) else { throw Rejection.badRequest("读不出原始数据") }
        #expect(raw.removeValue(forKey: BiliAdapter.filedKey) == .array([.int(1)]))
        try JSONValue.object(raw).encoded().write(to: rawFile)
        try site.agent.sql("DELETE FROM files WHERE kind = 'video'")
        try site.agent.sql("DELETE FROM settings WHERE key = 'bili-videos-recorded'")
        await site.agent.agent.library.recordOldVideos()
        #expect(try site.videos() == ["1.mp4 remote"], "防：升级一下就把以前存的全下下来")
        #expect(try site.agent.contents(BiliCollectTests.videoFolder).contains("\n![视频](\(Self.single))\n"))
    }
}
