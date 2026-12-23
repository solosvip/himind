import Foundation
import Shared
import Testing
@testable import Agent

// 抖音作品从插件交给后台（抖音这条线第 02 张）：收成一条、按作品编号认同一条、内容.md、列表那张卡片、视频详情（简介、能放的地址、画面比例）、作者主页。
// 防：存不进、存成两份、视频记成过一阵就失效的带签名地址、封面没下两周后卡片没图、作者自己回的没标出来、
// 读不出视频的存成一条看不了的、拿别的种类和对不上的编号来也收（图文作品见 DouyinPhotoTests）。
@Suite struct DouyinCollectTests {
    typealias F = FakeDouyin
    static let folder = "收藏/抖音/@虚构的博主/2026-12-15 虚构的山里露营"

    @Test("收成一条：来源抖音，作者编号是作者主页那个、名字是昵称；原文链接只带作品编号；头像记下要下；原始数据原样留着")
    func collects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", F.collect())
        #expect(reply.status == 200 && reply.body["status"].string == "accepted", "\(reply.body)")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("douyin") && item["source_id"] == .text(F.awemeId))
        #expect(item["author_id"] == .text(F.secUid) && item["author_handle"] == .text("虚构的博主"))
        #expect(item["url"] == .text("https://www.douyin.com/video/\(F.awemeId)") && item["folder"] == .text(Self.folder))
        #expect(try agent.rows("SELECT source, author_id, url FROM avatars") == [[.text("douyin"), .text(F.secUid), .text(F.avatar)]])
        let raw = try agent.rawData(Self.folder)
        #expect(raw["source"] == .string("douyin") && raw["id"] == .string(F.awemeId) && raw["raw"] == F.aweme())
    }

    @Test("内容.md：开头作者、发布、链接、话题；标题、文字（标题不写两遍，记号转义）、封面和视频；评论连回复，作者回的标出来")
    func contents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: 抖音
            作者: "虚构的博主"
            发布: 2026-12-15 20:00
            保存: 2026-11-10 09:00
            链接: https://www.douyin.com/video/\(F.awemeId)
            话题: "露营、带猫出门"
            ---

            # 虚构的山里露营

            第一次带猫去露营，\\*它\\* 比我还兴奋。
            第二行 #露营 #带猫出门

            ![视频封面](\(F.cover))
            ![视频](\(F.play))

            ## 评论

            - **看山的人** · 2026-12-15 湖南
              在哪个营地？
              - **虚构的博主（作者）** · 2026-12-15 湖南
                浙江安吉的
            - **路人** · 2026-12-15 湖南
              猫好乖

            """)
    }

    @Test("封面不管设置「下载媒体」勾没勾都下（原地址两周就失效）；视频没勾只记只带视频编号的地址、不下（勾了的见 DouyinDownloadTests）")
    func coverAlwaysDownloads() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let files = Dictionary(uniqueKeysWithValues: try agent.rows("SELECT name, url, state FROM files").map { ($0[0].text ?? "", $0) })
        #expect(files["1.webp"]?[1] == .text(F.cover) && files["1.webp"]?[2] != .text("remote"), "\(files)")
        #expect(files["2.mp4"]?[1] == .text(F.play) && files["2.mp4"]?[2] == .text("remote"), "\(files)")
    }

    @Test("同一条再存是存过了；重新抓取照这次的换掉")
    func sameAweme() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        #expect(try await agent.post("/v1/collect", F.collect()).body["status"].string == "already_collected")
        let refreshed = try await agent.post("/v1/collect", F.collect("refresh", raw: F.aweme(comments: [])))
        #expect(refreshed.body["status"].string == "updated")
        #expect(try agent.items().count == 1)
        #expect(!(try agent.contents(Self.folder)).contains("## 评论"))
    }

    @Test("列表那张卡片：标题、封面带宽高、时长、点赞数、评论数、转发数")
    func listCard() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=douyin&limit=10").data)
        let item = try #require(page.items.first)
        #expect(item.lead == "虚构的山里露营" && item.duration == "12:29" && item.noteCount == nil && item.authorName == "虚构的博主")
        #expect(item.stats?.likes == 34_000 && item.stats?.replies == 2_637 && item.stats?.reposts == 55)
        #expect(item.media.map { "\($0.kind) \($0.width)x\($0.height)" } == ["video 720x720"])
    }

    @Test("视频详情：简介是标题后面那些，放只带视频编号的地址，画面比例照视频，视频叫 2.mp4、没下；不是视频的、没有的这一条回 404")
    func media() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        let reply = try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=\(id)").data)
        #expect(reply == MediaDetail.Video(id: id, summary: "第一次带猫去露营，*它* 比我还兴奋。\n第二行 #露营 #带猫出门", play: F.play,
                                           ratio: .init(width: 1080, height: 1920), file: "2.mp4", state: .remote))
        _ = try await agent.post("/v1/collect", FakeXhs.collect())
        let note = try #require(try agent.rows("SELECT id FROM items WHERE source = 'xhs'").first?.first?.integer)
        #expect(try await agent.get("\(MediaDetail.path)?id=\(note)").status == 404)
        #expect(try await agent.get("\(MediaDetail.path)?id=999").status == 404)
    }

    @Test("作者资料卡的主页是抖音的作者页（作者主页那个编号）")
    func authorPage() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let profile = try await agent.get("\(AuthorAPI.profile)?source=douyin&id=\(F.secUid)")
        #expect(profile.body["url"].string == "https://www.douyin.com/user/\(F.secUid)")
    }

    @Test("拒收：种类不是视频和图文作品、视频说成图文作品、编号对不上、读不出视频、没有封面、没有编号；什么都不存")
    func refuses() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let bad: [(JSONValue, String)] = [
            (F.collect(kind: "tweet"), "只能是视频或图文作品"),
            (F.collect(kind: "note"), "这条是抖音的视频"),
            (F.collect(rootId: "7700000000000000002"), "对不上"),
            (F.collect(raw: F.aweme(video: F.video(uri: nil))), "没有读到视频"),
            (F.collect(raw: F.aweme(video: F.video(covers: false))), "没有读到封面"),
            (F.collect(raw: .object(["aweme": .object(["desc": .string("x")])])), "编号"),
        ]
        for (body, reason) in bad {
            let reply = try await agent.post("/v1/collect", body)
            #expect(reply.body["status"].string == "rejected" && (reply.body["error"].string ?? "").contains(reason), "\(reply.body)")
        }
        #expect(try agent.items().isEmpty)
    }
}

// 读作品数据的几样小规矩：标题从哪来、简介不重复标题、封面先要哪张、时长
@Suite struct DouyinAwemeTests {
    typealias F = FakeDouyin

    @Test("没写标题的取文字第一行话题前面那段；一开头就是话题的取整个第一行；简介去掉开头的标题")
    func title() throws {
        let plain = try DouyinAweme(F.aweme(title: nil, text: "小伙下班去镇上吃顿快餐#日本生活 #美食\n第二行"))
        #expect(plain.title == "小伙下班去镇上吃顿快餐" && plain.summary == "#日本生活 #美食\n第二行")
        let tags = try DouyinAweme(F.aweme(title: "", text: "#vlog #上学日记"))
        #expect(tags.title == "#vlog #上学日记" && tags.summary.isEmpty)
        let other = try DouyinAweme(F.aweme(title: "另起的标题", text: "文字"))
        #expect(other.title == "另起的标题" && other.summary == "文字")
    }

    @Test("封面先要作者挑的那张（dynamic_cover）；时长照毫秒四舍五入、至少 1 秒；视频地址只带编号")
    func pieces() throws {
        let aweme = try DouyinAweme(F.aweme())
        #expect(aweme.cover?.url == F.cover && aweme.video?.url == F.play && aweme.video?.seconds == 749)
        let short = try DouyinAweme(F.aweme(video: F.video(millis: 300)))
        #expect(short.video?.seconds == 1)
    }
}
