import Foundation
import Shared
import Testing
@testable import Agent

// YouTube 视频从插件交给后台（YouTube这条线第 03 张）：收成一条、按视频编号认同一条、内容.md、列表那一行、频道主页、删评论、拒收。
// 防：存不进、存成两份、简介里的 Markdown 记号乱了、章节跳不到那一秒、评论挂错层、频道主回的没标出来、页面上没展开的回复不提、
// 视频被当成要下载的文件（点「下载」会把视频页当视频去下）。
@Suite struct YouTubeCollectTests {
    typealias F = FakeYouTube
    /// 文件夹名照规矩只取标题开头 20 个字
    static let folder = "收藏/YouTube/@made_up_channel/2026-12-15 Small models for not…"

    @Test("收成一条：来源 YouTube，作者编号是频道编号、名字是 @handle；原文链接是视频页；只有封面要下（不管设置都下），视频不算要下载的文件；头像各一份")
    func collects() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", F.collect())
        #expect(reply.status == 200 && reply.body["status"].string == "accepted", "\(reply.body)")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("youtube") && item["source_id"] == .text(F.videoId))
        #expect(item["author_id"] == .text(F.channelId) && item["author_handle"] == .text(F.handle))
        #expect(item["url"] == .text(F.url) && item["folder"] == .text(Self.folder), "\(item)")
        let files = try agent.rows("SELECT name, url, kind FROM files").map { $0.compactMap(\.text) }
        #expect(files == [["1.webp", F.thumbnail, "image"]], "\(files)")
        let avatars = try agent.rows("SELECT author_id FROM avatars WHERE source = 'youtube' ORDER BY author_id").compactMap { $0.first?.text }
        #expect(avatars == ["UCUgc1", "UCUgc1_r1", "UCUgc2", F.channelId])
        let raw = try agent.rawData(Self.folder)
        #expect(raw["source"] == .string("youtube") && raw["id"] == .string(F.videoId) && raw["raw"] == F.raw())
    }

    @Test("内容.md：开头频道、发布、时长、链接；标题、封面、视频页地址、简介（记号转义）、章节（点时间跳到那一秒）、字幕当视频文字；评论一层层缩，频道主标出来，没展开的写几条")
    func contents() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: YouTube
            频道: "Made Up Channel"
            发布: 2026-12-15 20:00
            保存: 2026-11-10 09:00
            时长: 12:34
            链接: \(F.url)
            ---

            # Small models for notes

            ![视频封面](\(F.thumbnail))

            ![视频](\(F.url))

            How I take notes with \\*tiny\\* models.

            \\# Links
            https://example.com/notes

            ## 章节

            - [00:00](\(F.url)&t=0s) Intro
            - [01:05](\(F.url)&t=65s) Why small

            ## 视频文字

            [00:00] Small models are fine for notes.
            [00:03] They run on a laptop.

            ## 评论

            - **@curious_viewer** · 1个月前 · 1000 赞
              Which model is it?
              - **@made_up_channel（频道主）** · 1个月前 · 152 赞
                The \\*tiny\\* one.
              - （还有 2 条回复，存的时候页面上没展开）
            - **@another_viewer** · 1个月前
              Thanks!
              Very clear.

            """)
    }

    @Test("同一个视频再存是存过了；重新抓取照这次的换掉（评论、播放数以最新的为准），还是一条")
    func refresh() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        #expect(try await agent.post("/v1/collect", F.collect()).body["status"].string == "already_collected")
        let refreshed = try await agent.post("/v1/collect", F.collect("refresh", raw: F.raw(comments: [])))
        #expect(refreshed.body["status"].string == "updated")
        #expect(try agent.items().count == 1)
        #expect(!(try agent.contents(Self.folder)).contains("## 评论"))
    }

    @Test("列表那一行：标题、简介开头一段当摘要（几行并一行）、频道名、封面当缩略图带时长、播放数和点赞数")
    func listRow() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=youtube&limit=10").data)
        let item = try #require(page.items.first)
        #expect(item.lead == "Small models for notes" && item.authorName == "Made Up Channel", "\(item)")
        #expect(item.summary == "How I take notes with *tiny* models. # Links https://example.com/notes")
        #expect(item.stats?.views == 12_345 && item.stats?.likes == 678 && item.duration == "12:34")
        #expect(item.media.map(\.kind) == [.video] && item.media.first?.width == 1280)
    }

    @Test("详情：视频照长文给（标题、简介按空行分段，纯文字不当 Markdown）；视频那一格是封面加视频页，视频文字是字幕；评论一层层，频道主标出来，没展开的写几条")
    func detail() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        let root = detail.root
        #expect(root.authorName == "Made Up Channel" && root.authorHandle == F.handle && root.url == F.url && root.stats?.views == 12_345)
        #expect(root.article?.title == "Small models for notes")
        #expect(root.article?.blocks.map(\.kind) == [.paragraph, .paragraph])
        #expect(root.article?.blocks.map(\.text) == ["How I take notes with *tiny* models.", "# Links\nhttps://example.com/notes"])
        let medium = try #require(root.media.first)
        #expect(root.media.count == 1 && medium.kind == .video && medium.link == F.url && medium.file == "1.webp" && medium.width == 1280)
        let video = try #require(medium.video)
        #expect(video.file == F.videoId && video.src == F.url && video.state == .remote)
        #expect(video.transcript?.state == .done && video.transcript?.segments.map(\.text) == ["Small models are fine for notes.", "They run on a laptop."])
        #expect(video.transcript?.models?.transcribed == "YouTube 人工字幕（en）")
        #expect(detail.comments.map(\.post.id) == ["Ugc1", "Ugc2"] && detail.comments[0].more == 2)
        #expect(detail.comments[0].replies.map(\.post.id) == ["Ugc1.r1"] && detail.comments[0].replies[0].byAuthor)
        #expect(detail.comments[0].replies[0].post.url == F.url + "&lc=Ugc1.r1")
    }

    @Test("视频详情（窗口的视频详情要的）：简介原样，放的地址是空的（不下），嵌着放的是这个后台端口上的中转页，文件写视频编号、没下，画面比例照插件交来的，文字稿是字幕")
    func media() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let reply = try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=1").data)
        #expect(reply.summary == F.description && reply.play.isEmpty && reply.file == F.videoId && reply.state == .remote)
        #expect(reply.embed == YouTubeEmbed.address(port: agent.agent.port, video: F.videoId), "防：写成 17861 或写 0，检查版、改过端口的嵌不进")
        #expect(reply.ratio == .init(width: 1280, height: 720))
        #expect(reply.transcript?.state == .done && reply.transcript?.segments.count == 2 && reply.transcript?.models?.transcribed == "YouTube 人工字幕（en）")
    }

    @Test("作者不许在别处放的：视频详情不给嵌着放的地址（窗口放封面、点了去 YouTube 看）")
    func notEmbeddable() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: F.raw(video: F.video(extra: ["embeddable": .bool(false)]))))
        let reply = try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=1").data)
        #expect(reply.embed == nil)
    }

    @Test("中转页：编号对的回一页网页，里面用官方播放器放这个视频、和窗口说话；编号不对、不是 GET 的不给")
    func relayPage() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let page = try await agent.get("\(YouTubeEmbed.path)?v=\(F.videoId)")
        let text = String(decoding: page.data, as: UTF8.self)
        #expect(page.status == 200 && page.headers["content-type"] == "text/html; charset=utf-8")
        #expect(text.contains("const video = \"\(F.videoId)\";") && text.contains("https://www.youtube.com/iframe_api"))
        #expect(text.contains("himind: \"youtube\"") && text.contains("message.type === \"seek\""), "防：和窗口说的话对不上（youtubeMessages.ts）")
        #expect(try await agent.get("\(YouTubeEmbed.path)?v=fakeVid000%22%3C").status == 404, "防：编号原样写进网页里的程序")
        #expect(try await agent.get(YouTubeEmbed.path).status == 404)
        #expect(try await agent.post("\(YouTubeEmbed.path)?v=\(F.videoId)", .object([:])).status == 405)
    }

    @Test("没有字幕的视频：插件说了没有的，视频文字那一节写「这个视频没有字幕」；没说的不写；能不能在别处放、Shorts 记对")
    func noCaptions() throws {
        let none = try YouTubeVideo(F.raw(video: F.video(extra: ["has_captions": .bool(false), "embeddable": .bool(false), "shorts": .bool(true)]),
                                          captions: nil))
        #expect(none.hasCaptions == false && !none.embeddable && none.shorts)
        let text = YouTubeContents.render(none, saved: Date(timeIntervalSince1970: 0), timeZone: .gmt).text
        #expect(text.contains("\n## 视频文字\n\n这个视频没有字幕。\n"))
        let unknown = try YouTubeVideo(F.raw(captions: nil))
        #expect(unknown.hasCaptions == nil && unknown.embeddable && !unknown.shorts)
        #expect(!YouTubeContents.render(unknown, saved: Date(timeIntervalSince1970: 0), timeZone: .gmt).text.contains("## 视频文字"))
    }

    @Test("频道资料卡的主页是 YouTube 的频道页（按频道编号，改了 @handle 也打得开）")
    func authorPage() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let profile = try await agent.get("\(AuthorAPI.profile)?source=youtube&id=\(F.channelId)")
        #expect(profile.body["url"].string == "https://www.youtube.com/channel/\(F.channelId)")
    }

    @Test("删评论只拿掉它自己：回它的挂不回去，当最外层留着；频道主写的算作者本人")
    func removeComment() throws {
        let adapter = YouTubeAdapter()
        let file: JSONValue = .object(["raw": F.raw()])
        #expect(adapter.comments(in: file)?.map(\.id) == ["Ugc1", "Ugc1.r1", "Ugc2"])
        #expect(adapter.comments(in: file)?.filter(\.byAuthor).map(\.id) == ["Ugc1.r1"])
        let left = try YouTubeVideo(adapter.removing(["Ugc1"], from: file)["raw"])
        #expect(left.comments.map(\.id) == ["Ugc1.r1", "Ugc2"])
    }

    @Test("拒收：种类不是视频、编号对不上、编号不像视频编号、没有标题、没有频道、没有发布时间；什么都不存")
    func refuses() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let bad: [(JSONValue, String)] = [
            (F.collect(kind: "post"), "只能是视频"),
            (F.collect(rootId: "fakeVid0002"), "对不上"),
            (F.collect(rootId: "short", raw: F.raw(video: F.video(extra: ["id": .string("short")]))), "编号"),
            (F.collect(raw: F.raw(video: F.video(title: " "))), "标题"),
            (F.collect(raw: F.raw(video: F.video(extra: ["channel_id": .string("")]))), "频道"),
            (F.collect(raw: F.raw(video: F.video(extra: ["published": .null]))), "发布时间"),
        ]
        for (body, reason) in bad {
            let reply = try await agent.post("/v1/collect", body)
            #expect(reply.body["status"].string == "rejected" && (reply.body["error"].string ?? "").contains(reason), "\(reply.body)")
        }
        #expect(try agent.items().isEmpty)
    }
}
