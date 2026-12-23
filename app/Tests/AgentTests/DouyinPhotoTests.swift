import Foundation
import Shared
import Testing
@testable import Agent

// 抖音的图文作品（抖音这条线第 06 张）：插件说 note，收成一条；内容.md 一张张图和背景音乐名；图不管设置都下（原地址一个月左右失效）；
// 列表卡片第一张图、几张图；详情走图文详情（一次翻一张）。第一张图带一小段会动的（实况图，小红书这条线第 07 张）：存成 视频/4.mp4，照设置下。
// 防：图文作品拼的那段视频当成视频存、图没下一个月后裂图、只存了第一张、原文链接写成视频页、详情打开是空的视频、说错种类也收。
@Suite struct DouyinPhotoTests {
    typealias F = FakeDouyin
    static let folder = "收藏/抖音/@虚构的博主/2026-12-15 虚构的周末书店"

    @Test("收成一条：原文链接是图文页（/note/），开头的字是标题；拼图的那段视频不记成视频，第一张图会动的那段记成 视频/4.mp4")
    func collects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", F.collectPhotos())
        #expect(reply.status == 200 && reply.body["status"].string == "accepted", "\(reply.body)")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("douyin") && item["source_id"] == .text(F.photoId) && item["folder"] == .text(Self.folder))
        #expect(item["url"] == .text("https://www.douyin.com/note/\(F.photoId)"))
        #expect(try agent.rows("SELECT name, kind FROM files ORDER BY name").map { $0.compactMap(\.text) } == [
            ["1.webp", "image"], ["2.webp", "image"], ["3.webp", "image"], ["4.mp4", "video"],
        ])
    }

    @Test("内容.md：开头多一行音乐；标题、文字，三张图按先后，会动的那段紧跟在第一张下面（没下写原地址），评论连回复")
    func contents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collectPhotos())
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: 抖音
            作者: "虚构的博主"
            发布: 2026-12-15 20:00
            保存: 2026-11-10 09:00
            链接: https://www.douyin.com/note/\(F.photoId)
            话题: "露营、带猫出门"
            音乐: "虚构的午后 - 虚构乐队"
            ---

            # 虚构的周末书店

            三家小店，一家比一家安静
            第二行 #书店 #周末去哪

            ![](\(F.photos[0]))
            ![实况](\(DouyinAweme.playHost)\(F.clipId))
            ![](\(F.photos[1]))
            ![](\(F.photos[2]))

            ## 评论

            - **看山的人** · 2026-12-15 湖南
              在哪个营地？
              - **虚构的博主（作者）** · 2026-12-15 湖南
                浙江安吉的
            - **路人** · 2026-12-15 湖南
              猫好乖

            """)
    }

    @Test("图不管设置「下载媒体」勾没勾都下（原地址带签名、一个月左右失效）；会动的那段照视频那一格，没勾只记地址")
    func photosAlwaysDownload() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collectPhotos())
        let files = try agent.rows("SELECT name, url, state FROM files WHERE kind = 'image' ORDER BY name")
        #expect(files.map { $0[1].text ?? "" } == F.photos, "\(files)")
        #expect(files.allSatisfy { $0[2] != .text("remote") }, "\(files)")
        #expect(try agent.rows("SELECT url, state FROM files WHERE kind = 'video'").map { $0.compactMap(\.text) } == [
            [DouyinAweme.playHost + F.clipId, "remote"],
        ])
    }

    @Test("列表那张卡片：标题、第一张图带宽高、三张图、没有时长；点赞、评论、转发数")
    func listCard() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collectPhotos())
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=douyin&limit=10").data)
        let item = try #require(page.items.first)
        #expect(item.lead == "虚构的周末书店" && item.noteCount == 3 && item.duration == nil)
        #expect(item.media.map { "\($0.kind) \($0.width)x\($0.height)" } == ["image 2560x1440"])
        #expect(item.stats?.likes == 34_000 && item.stats?.replies == 2_637 && item.stats?.reposts == 55)
    }

    @Test("图文详情：文字是标题后面那些，三张图带宽高和文件名，评论排成一串；没有视频；视频作品不走图文详情、图文作品不给视频详情")
    func detail() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collectPhotos())
        _ = try await agent.post("/v1/collect", F.collect())
        let photo = try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(F.photoId)'").first?.first?.integer)
        let video = try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(F.awemeId)'").first?.first?.integer)
        let reply = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(photo)").data)
        #expect(reply.text == "三家小店，一家比一家安静\n第二行 #书店 #周末去哪" && reply.video == nil)
        #expect(reply.images.map { "\($0.file ?? "-") \($0.width)x\($0.height)" } == ["1.webp 2560x1440", "2.webp 1080x1440", "3.webp 1080x1440"])
        #expect(reply.images.map(\.live) == [NoteAPI.Live(src: DouyinAweme.playHost + F.clipId, file: "4.mp4", state: .remote), nil, nil])
        #expect(reply.comments.map(\.name) == ["看山的人", "虚构的博主", "路人"] && reply.comments.map(\.byAuthor) == [false, true, false])
        #expect(try await agent.get("\(NoteAPI.path)?id=\(video)").status == 404)
        #expect(try await agent.get("\(MediaDetail.path)?id=\(photo)").status == 404)
    }

    @Test("拒收：图文作品说成视频、有一张图读不出地址；什么都不存")
    func refuses() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        var asVideo = F.collectPhotos()
        if case .object(var whole) = asVideo, case .object(var root) = whole["root"] {
            root["kind"] = .string("video")
            whole["root"] = .object(root)
            asVideo = .object(whole)
        }
        let broken = F.photoPost(images: [.object(["url_list": .array([.string(F.photos[0])]), "width": .int(10), "height": .int(10)]),
                                          .object(["url_list": .array([]), "width": .int(10), "height": .int(10)])])
        for (body, reason) in [(asVideo, "这条是抖音的图文作品"), (F.collectPhotos(raw: broken), "有图没读到")] {
            let reply = try await agent.post("/v1/collect", body)
            #expect(reply.body["status"].string == "rejected" && (reply.body["error"].string ?? "").contains(reason), "\(reply.body)")
        }
        #expect(try agent.items().isEmpty)
    }

    @Test("读作品：图一张张认、音乐写「歌名 - 作者」（只有歌名的只写歌名）；拼图的视频、封面不读；视频作品没有音乐行；图里会动的那段认两种写法")
    func reading() throws {
        let photos = try DouyinAweme(F.photoPost())
        #expect(photos.isPhotos && photos.images.map(\.url) == F.photos && photos.video == nil && photos.cover == nil)
        #expect(photos.music == "虚构的午后 - 虚构乐队" && photos.url == "https://www.douyin.com/note/\(F.photoId)")
        #expect(try DouyinAweme(F.photoPost(music: .object(["title": .string("只有歌名")]))).music == "只有歌名")
        #expect(try DouyinAweme(F.photoPost(music: .null)).music == "")
        let video = try DouyinAweme(F.aweme())
        #expect(!video.isPhotos && video.music == "" && video.video != nil)
        #expect(photos.images.map(\.live) == [DouyinAweme.playHost + F.clipId, nil, nil])
        // 插件从页面流改写来的：play_addr 是一串 { src }，编号在 video.uri；编号不像样的不认
        let stream = F.photoPost(images: [F.photo(0, clip: .object(["uri": .string("v0d00fg10000streamclip000000001"), "play_addr": .array([])])),
                                          F.photo(1, clip: .object(["uri": .string("../../etc")]))])
        #expect(try DouyinAweme(stream).images.map(\.live) == [DouyinAweme.playHost + "v0d00fg10000streamclip000000001", nil])
    }
}
