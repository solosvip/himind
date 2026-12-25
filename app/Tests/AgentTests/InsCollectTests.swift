import Foundation
import Shared
import Testing
@testable import Agent

// Instagram 的帖子从插件交给后台（Instagram这条线第 02 张）：收成一条、内容.md、列表那张卡片、图文详情、作者主页；下图下视频在 InsMediaTests。
// 防：存不进、存成两份、把几天就失效的地址当成文件的记号、看的人赞没赞过也写进资料库、有一张没读到照样存成缺图的、快拍也收。
@Suite struct InsCollectTests {
    typealias F = FakeIns
    static let folder = "收藏/Instagram/@madeup_harbor/2026-12-15 港口的清晨。"
    let taken = F.Taken()

    /// 去掉下载的勾：这里只看收进来的样子，不等下载（第一张图照旧去下，检查里不上网、下不成；下载在 InsMediaTests）
    private func start() async throws -> TestAgent {
        let agent = try await TestAgent.start(downloadMedia: false)
        try await agent.agent.library.setMediaDownload(.init(enabled: false, sources: []))
        return agent
    }

    @Test("收成一条：作者编号、账号；原文链接是帖子页；图和视频记不会变的编号，视频排在全部图后面")
    func collects() async throws {
        let agent = try await start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", F.collect(raw: taken.mixed()))
        #expect(reply.status == 200 && reply.body["status"].string == "accepted", "\(reply.body)")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("ins") && item["source_id"] == .text(F.code))
        #expect(item["author_id"] == .text(F.userId) && item["author_handle"] == .text(F.handle))
        #expect(item["url"] == .text("https://www.instagram.com/p/\(F.code)/"))
        #expect(item["folder"]?.text?.hasPrefix("收藏/Instagram/@madeup_harbor/2026-12-15 港口的清晨") == true, "\(item)")
        #expect(try agent.rows("SELECT name, kind, url, poster FROM files ORDER BY name").map { $0.map { $0.text ?? String($0.integer ?? 0) } } == [
            ["1.webp", "image", F.address("7000000000000000011"), "0"], ["2.webp", "image", F.address("7000000000000000012"), "1"],
            ["3.webp", "image", F.address("7000000000000000013"), "0"], ["4.mp4", "video", F.address("7000000000000000012", video: true), "0"],
        ])
        #expect(try await agent.post("/v1/collect", F.collect(raw: taken.mixed())).body["status"].string == "already_collected")
        #expect(try await agent.get("\(AuthorAPI.profile)?source=ins&id=\(F.userId)").body["url"].string == "https://www.instagram.com/\(F.handle)/")
    }

    @Test("和看的人有关的不存：赞没赞过、存没存过、关没关注作者、统计记号、分享的人的记号（防：资料库里留下账号的痕迹）")
    func keepsOnlyThePost() async throws {
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: taken.mixed()))
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let raw = try agent.rawData(folder)
        let text = String(decoding: try raw.encoded(), as: UTF8.self)
        for word in ["has_liked", "has_viewer_saved", "friendship_status", "tracking", "igsh", "has_liked_comment"] { #expect(!text.contains(word), "\(word)") }
        #expect(raw["raw"]["media"]["carousel_media"].array?.count == 3 && raw["raw"]["comments"].array?.count == 3, "要的都在")
    }

    @Test("内容.md：作者连账号、地点、合作的账号、话题一个只写一遍；图和视频照先后；评论连回复，作者回的标出来，没展开的几条写明")
    func contents() async throws {
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: taken.mixed()))
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try agent.contents(folder) == """
            ---
            来源: Instagram
            作者: "虚构的港口（@madeup_harbor）"
            发布: 2026-12-15 20:00
            地点: "虚构港"
            合作: "@madeup_boat"
            保存: 2026-11-10 09:00
            链接: https://www.instagram.com/p/\(F.code)/
            话题: "海边日落、周末去哪"
            ---

            港口的清晨。
            第二行 \\*不是加粗\\*
            \\#海边日落 #周末去哪 #海边日落

            ![](\(F.address("7000000000000000011")))
            ![视频封面](\(F.address("7000000000000000012")))
            ![视频](\(F.address("7000000000000000012", video: true)))
            ![](\(F.address("7000000000000000013")))

            ## 评论

            - **madeup_reader** · 2026-12-15
              在哪个港口？
              - **madeup_harbor（作者）** · 2026-12-15
                虚构港，早上去
              - （还有 2 条回复，存的时候页面上没展开）
            - **madeup_passer** · 2026-12-15
              好看

            """)
    }

    @Test("列表那张卡片：第一张图、几张、点赞和评论数；短视频是封面、时长（从分轨清单里读）、播放数，原文链接是 /reel/")
    func listCard() async throws {
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: taken.mixed()))
        func first() async throws -> WindowAPI.Item {
            try #require(try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=ins&limit=10").data).items.first)
        }
        let card = try await first()
        #expect(card.lead == F.text && card.noteCount == 3 && card.authorName == "虚构的港口")
        #expect(card.stats?.likes == 3_400 && card.stats?.replies == 12 && card.duration == nil)
        #expect(card.media.map { [$0.width, $0.height] } == [[1080, 1350]])

        _ = try await agent.post("/v1/collect", F.collect("refresh", raw: taken.reel()))
        let reel = try await first()
        #expect(reel.media.first?.kind == .video && reel.noteCount == 1 && reel.duration == "1:05" && reel.stats?.views == 56_000, "\(reel)")
        #expect(reel.url == "https://www.instagram.com/reel/\(F.code)/")
        let folder = try #require(try agent.items().first?["folder"]?.text)
        #expect(try agent.contents(folder).contains("音乐: \"虚构的浪 - 虚构乐队\"\n"))
    }

    @Test("图文详情：没下的图给带签名的地址（防：给了帖子网址，一张都看不见）；短视频另给视频；评论连回复")
    func note() async throws {
        let agent = try await start()
        defer { agent.stop() }
        func note() async throws -> NoteAPI.Reply {
            let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
            return try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
        }
        _ = try await agent.post("/v1/collect", F.collect(raw: taken.mixed()))
        let several = try await note()
        #expect(several.text == F.text && several.video == nil)
        // 夹着的视频（第 03 张）：在它自己那一张上，图是封面
        #expect(several.images.map { $0.video?.file } == [nil, "4.mp4", nil], "防：夹着的视频只剩一张不会动的封面")
        #expect(several.images[1].video?.src == taken.url("/vid/720x1280/a.mp4") && several.images[1].video?.state == .remote)
        #expect(several.images.map(\.src) == ["/photo/1080x1350.jpg", "/photo/720x1280.jpg", "/photo/1080x1080.jpg"].map { taken.url($0) })
        #expect(several.images.map(\.file) == ["1.webp", "2.webp", "3.webp"] && several.images.dropFirst().allSatisfy { $0.state == .remote })
        #expect(several.total == 12 && several.comments.map(\.name) == ["madeup_reader", "madeup_passer"])
        let asked = try #require(several.comments.first), answer = try #require(asked.replies?.first)
        #expect(asked.more == 2 && asked.likes == 3 && !asked.byAuthor && answer.byAuthor && answer.likes == nil && answer.text == "虚构港，早上去")

        _ = try await agent.post("/v1/collect", F.collect("refresh", raw: taken.reel()))
        let reel = try await note()
        let video = try #require(reel.video)
        #expect(video.src == taken.url("/vid/720x1280/a.mp4") && video.file == "2.mp4" && [video.width, video.height] == [720, 1280] && video.state == .remote)
        #expect(reel.images.count == 1 && reel.images[0].video == nil)
    }

    @Test("重新抓取照这次的换；评论一条都没显示出来的留着上一回的（防：没往下翻就点了更新，存过的评论没了）")
    func refresh() async throws {
        let agent = try await start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: taken.mixed()))
        let edited = taken.post([taken.photo("7000000000000000011", "/photo/1080x1350.jpg")], text: "改过的正文", comments: [])
        #expect(try await agent.post("/v1/collect", F.collect("refresh", raw: edited)).body["status"].string == "updated")
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let text = try agent.contents(folder)
        #expect(text.contains("改过的正文") && !text.contains("港口的清晨") && text.contains("在哪个港口？"), "\(text)")
        #expect(try agent.rows("SELECT name FROM files") == [[.text("1.webp")]])
    }

    @Test("拒收：快拍、广告、种类不对、编号对不上、有一张没读到、短视频没读到视频、没有作者；什么都不存")
    func refuses() async throws {
        let agent = try await start()
        defer { agent.stop() }
        let photo = taken.photo("7000000000000000011", "/photo/1080x1350.jpg")
        var blank = photo, still = taken.video("7000000000000000012", cover: "/photo/720x1280.jpg", "/vid/720x1280/a.mp4")
        blank["image_versions2"] = nil
        still["video_versions"] = .array([])
        let bad: [(JSONValue, String)] = [
            (F.collect(raw: taken.post([photo], type: "story")), "快拍"),
            (F.collect(raw: taken.post([photo], type: "ad")), "广告"),
            (F.collect(kind: "note", raw: taken.mixed()), "只能是帖子"),
            (F.collect(rootId: "Dmadeup0002", raw: taken.mixed()), "对不上"),
            (F.collect(raw: taken.post([photo, blank])), "没有读到"),
            (F.collect(raw: taken.post([photo, still])), "没有读到"),
            (F.collect(raw: taken.post([still], type: "clips")), "没有读到视频"),
            (F.collect(raw: taken.post([photo], extra: ["user": .null])), "缺了作者"),
            (F.collect(raw: taken.post([photo], extra: ["code": .null])), "没有读到这条 Instagram 帖子的编号"),
        ]
        for (body, reason) in bad {
            let reply = try await agent.post("/v1/collect", body)
            #expect(reply.status == 400 && reply.body["error"].string?.contains(reason) == true, "\(reason)：\(reply.body)")
        }
        #expect(try agent.items().isEmpty)
    }

    @Test("读得懂别的写法：写了每一档多大的挑最大的图、最接近 720p 的视频；编号写成数；作者藏起点赞数的不写；自己的原声不当配乐")
    func otherShapes() throws {
        var video = taken.video("0", cover: "/photo/720x1280.jpg", "/vid/a.mp4", sound: false)
        video["pk"] = .int(7_000_000_000_000_000_021)
        video["image_versions2"] = .object(["candidates": .array([
            .object(["url": .string(taken.url("/small.jpg")), "width": .int(320)]),
            .object(["url": .string(taken.url("/large.jpg")), "width": .int(1080)]),
        ])])
        video["video_versions"] = .array([("/1080.mp4", 1080, 1920), ("/720.mp4", 720, 1280), ("/480.mp4", 480, 852)].map { path, width, height in
            .object(["url": .string(taken.url(path)), "width": .int(width), "height": .int(height)])
        })
        video["video_duration"] = .double(12.6)
        let mine = JSONValue.object(["username": .string(F.handle)])
        let sound = JSONValue.object(["original_sound_info": .object(["original_audio_title": .string("原声"), "ig_artist": mine])])
        let extra: [String: JSONValue] = ["like_and_view_counts_disabled": .bool(true), "clips_metadata": sound]
        let post = try InsPost(InsKeep.trimmed(taken.post([video], type: "clips", extra: extra)))
        let one = try #require(post.media.first), clip = try #require(one.video)
        #expect(one.key == "7000000000000000021" && one.picture == taken.url("/large.jpg"))
        #expect(clip.url == taken.url("/720.mp4") && [clip.width, clip.height] == [720, 1280] && clip.seconds == 13 && clip.silent)
        #expect(post.likes == nil && post.views == nil && post.music.isEmpty)
        // 防：指着本机、局域网的地址也收，后台替别人去访问家里的设备
        for odd in ["http://scontent.example.com/a.jpg", "https://192.168.1.1/a.jpg", "https://localhost/a.jpg", "file:///etc/hosts"] {
            var photo = taken.photo("1", "/a.jpg")
            photo["image_versions2"] = .object(["candidates": .array([.object(["url": .string(odd)])])])
            #expect(try InsPost(taken.post([photo])).media.isEmpty, "\(odd)")
        }
    }

    @Test("候选图写了宽高的，照拿到的那一档记多大，不照原图（防：网页只给 1080×1440，写成 3072×4096，看大图时以为还有更清楚的）")
    func sizeOfTheTakenPicture() throws {
        var photo = taken.photo("1", "/photo/1080x1440.jpg", width: 3072, height: 4096)
        let steps: [(String, Int64, Int64)] = [("/photo/480x640.jpg", 480, 640), ("/photo/1080x1440.jpg", 1080, 1440)]
        photo["image_versions2"] = .object(["candidates": .array(steps.map { path, width, height in
            .object(["url": .string(taken.url(path)), "width": .int(width), "height": .int(height)])
        })])
        let one = try #require(try InsPost(taken.post([photo])).media.first)
        #expect(one.picture == taken.url("/photo/1080x1440.jpg") && one.width == 1080 && one.height == 1440)
        // 没写每一档多大的照旧用原图的
        let plain = try #require(try InsPost(taken.post([taken.photo("1", "/a.jpg", width: 3072, height: 4096)])).media.first)
        #expect(plain.width == 3072 && plain.height == 4096)
    }

    @Test("记在库里的地址认得回来，别的地址不认；过期时间读得出；头像照文件名认是不是同一张")
    func media() {
        let photo = InsMedia(code: F.code, key: "7000000000000000011")
        let video = InsMedia(code: F.code, key: "7000000000000000011", video: true)
        #expect(InsMedia(photo.address) == photo && InsMedia(video.address) == video && photo.address != video.address)
        for odd in ["https://www.instagram.com/p/\(F.code)/", taken.url("/photo/1x1.jpg"), "https://www.instagram.com/p/a/b/#1", ""] {
            #expect(InsMedia(odd) == nil, "\(odd)")
        }
        let later = TestAgent.now.addingTimeInterval(5 * 86_400)
        #expect(!InsMedia.isExpired(taken.url("/a.jpg"), at: TestAgent.now) && InsMedia.isExpired(taken.url("/a.jpg"), at: later))
        #expect(!InsMedia.isExpired("https://scontent.example.com/a.jpg", at: later))
        #expect(InsMedia.isSamePicture(taken.url("/v/one_n.jpg"), F.signed("/v/one_n.jpg", host: "https://scontent-abc.cdninstagram.com", round: 2)))
        #expect(!InsMedia.isSamePicture(taken.url("/v/one_n.jpg"), taken.url("/v/two_n.jpg")))
    }
}
