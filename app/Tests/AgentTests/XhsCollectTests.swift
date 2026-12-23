import Foundation
import Shared
import Testing
@testable import Agent

// 小红书笔记从插件交给后台（小红书这条线第 02 张）：收成一条、按笔记编号认同一篇、内容.md、列表那张卡片、图文详情（图、正文、评论）、作者主页。
// 防：存不进、存成两份、图片记成过一阵就失效的带签名地址、话题写成「[话题]」的原样、作者自己回的没标出来、点赞数「3.4万」读不懂、
// 视频笔记存成一条没有视频的（视频笔记在 XhsVideoTests）、拿别的种类和对不上的编号来也收。
@Suite struct XhsCollectTests {
    typealias F = FakeXhs
    static let folder = "收藏/小红书/@虚构的博主/2026-12-15 虚构的海边日落"

    @Test("收成一条：来源小红书，作者编号是用户编号、名字是昵称；头像记下要下；原始数据原样留着")
    func collects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", F.collect())
        #expect(reply.status == 200 && reply.body["status"].string == "accepted")
        let item = try #require(try agent.items().first)
        #expect(item["source"] == .text("xhs") && item["source_id"] == .text(F.noteId))
        #expect(item["author_id"] == .text(F.userId) && item["author_handle"] == .text("虚构的博主"))
        #expect(item["url"] == .text(F.noteUrl) && item["folder"] == .text(Self.folder))
        #expect(try agent.rows("SELECT source, author_id, url FROM avatars")
            == [[.text("xhs"), .text(F.userId), .text("https://sns-avatar-qc.xhscdn.com/avatar/me")]])
        let raw = try agent.rawData(Self.folder)
        #expect(raw["source"] == .string("xhs") && raw["id"] == .string(F.noteId) && raw["raw"] == F.note())
    }

    @Test("内容.md：开头作者、发布、地点、链接、话题；标题、正文（话题读成 #名字，记号转义）、原图转 JPG 的地址；评论连回复，作者回的标出来")
    func contents() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: 小红书
            作者: "虚构的博主"
            发布: 2026-12-15 20:00
            地点: "山东"
            保存: 2026-11-10 09:00
            链接: \(F.noteUrl)
            话题: "海边日落、周末去哪"
            ---

            # 虚构的海边日落

            周末去海边拍日落。
            第二行 \\*不是加粗\\*
            \\#海边日落 #周末去哪

            ![](\(F.original(F.fileIds[0]))\(XhsImageLink.jpeg))
            ![](\(F.original(F.fileIds[1]))\(XhsImageLink.jpeg))

            ## 评论

            - **看海的人** · 2026-12-15 上海
              在哪个海边？
              - **虚构的博主（作者）** · 2026-12-15 上海
                青岛的，傍晚去
            - **路人** · 2026-12-15 上海
              好看

            """)
    }

    @Test("同一篇再存是存过了；重新抓取照这次的换掉")
    func sameNote() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        #expect(try await agent.post("/v1/collect", F.collect()).body["status"].string == "already_collected")
        let refreshed = try await agent.post("/v1/collect", F.collect("refresh", raw: F.note(title: "虚构的海边日落", location: nil, comments: [])))
        #expect(refreshed.body["status"].string == "updated")
        #expect(try agent.items().count == 1)
        let text = try agent.contents(Self.folder)
        #expect(!text.contains("地点:") && !text.contains("## 评论"), "\(text)")
    }

    @Test("原文链接带这一篇的分享凭证（+ / = 转码）；以前存的没带凭证，重新抓取时换成带的；凭证写法不对、没有的只写编号")
    func shareLink() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let bare = "https://www.xiaohongshu.com/explore/\(F.noteId)"
        _ = try await agent.post("/v1/collect", F.collect(raw: F.note(token: nil)))
        #expect(try agent.items()[0]["url"] == .text(bare), "以前存的（插件去掉了凭证）")
        _ = try await agent.post("/v1/collect", F.collect("refresh"))
        #expect(try agent.items()[0]["url"] == .text(F.noteUrl), "防：重新抓取以后「查看原文」还是要扫码")
        #expect(try agent.contents(Self.folder).contains("链接: \(F.noteUrl)\n"))
        for odd in ["短", "带 空格的凭证不认", "\"><script>x</script>"] {
            #expect(try XhsNote(F.note(token: odd)).url == bare, "防：凭证写法不对也拼进链接（\(odd)）")
        }
    }

    @Test("列表那张卡片：标题、第一张图带宽高、几张图、点赞数（「3.4万」读成 34000）、评论数")
    func listCard() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: F.note(images: [F.image(F.fileIds[0], width: 1080, height: 1350), F.image(F.fileIds[1])])))
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=xhs&limit=10").data)
        let item = try #require(page.items.first)
        #expect(item.lead == "虚构的海边日落" && item.noteCount == 2 && item.authorName == "虚构的博主")
        #expect(item.stats?.likes == 34_000 && item.stats?.replies == 2)
        #expect(item.media.map { [$0.width, $0.height] } == [[1080, 1350]])
    }

    @Test("图文详情：原图地址带宽高、正文、评论连回复排成一串（日期和地点、点赞数、作者回的）")
    func note() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        let reply = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
        #expect(reply.text == "周末去海边拍日落。\n第二行 *不是加粗*\n#海边日落 #周末去哪")
        #expect(reply.images == F.fileIds.enumerated().map { n, id in
            NoteAPI.Image(src: F.original(id), width: 1080, height: 1440, file: "\(n + 1).webp", state: .remote)
        })
        let avatar = { (id: String) in "https://sns-avatar-qc.xhscdn.com/avatar/\(id)" }
        #expect(reply.comments == [
            .init(name: "看海的人", avatar: avatar("c1"), text: "在哪个海边？", time: "2026-12-15 上海", likes: 12_000, byAuthor: false),
            .init(name: "虚构的博主", avatar: avatar("c2"), text: "青岛的，傍晚去", time: "2026-12-15 上海", likes: 12, byAuthor: true),
            .init(name: "路人", avatar: avatar("c3"), text: "好看", time: "2026-12-15 上海", likes: 12, byAuthor: false),
        ])
    }

    @Test("作者资料卡的主页是小红书的用户页")
    func authorPage() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let profile = try await agent.get("\(AuthorAPI.profile)?source=xhs&id=\(F.userId)")
        #expect(profile.body["url"].string == "https://www.xiaohongshu.com/user/profile/\(F.userId)")
    }

    @Test("拒收：种类不是笔记、编号对不上、读不出视频的视频笔记、没有图、没有编号；什么都不存")
    func refuses() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let bad: [(JSONValue, String)] = [
            (F.collect(kind: "article"), "只能是笔记"),
            (F.collect(rootId: "6a0000000000000000000002"), "对不上"),
            (F.collect(raw: F.note(type: "video")), "没有读到视频"),
            (F.collect(raw: F.note(type: "video", video: F.video(["EF4": .array([F.stream(720, 1280, size: 1, name: "a", backup: false)])]))), "没有读到视频"),
            (F.collect(raw: F.note(type: "video", images: [], video: F.video())), "没有读到封面"),
            (F.collect(raw: F.note(images: [])), "没有读到图片"),
            (F.collect(raw: .object(["note": .object(["title": .string("x")])])), "编号"),
        ]
        for (body, reason) in bad {
            let reply = try await agent.post("/v1/collect", body)
            #expect(reply.body["status"].string == "rejected" && (reply.body["error"].string ?? "").contains(reason), "\(reply.body)")
        }
        #expect(try agent.items().isEmpty)
    }
}

// 读页面数据的几样小规矩：原图地址、数的写法、话题
@Suite struct XhsNoteTests {
    @Test("原图地址：有 fileId 用它；没有从带签名的地址里取；认不出的不要")
    func original() {
        let file = FakeXhs.fileIds[0]
        #expect(XhsNote.originalImage(fileId: file, signed: nil) == XhsNote.imageHost + file)
        #expect(XhsNote.originalImage(fileId: nil, signed: FakeXhs.signed(file)) == XhsNote.imageHost + file)
        #expect(XhsNote.originalImage(fileId: "../x?y", signed: "https://example.com/a") == nil)
    }

    @Test("数：「1.2万」「10万+」「1,234」「890」读得懂，空的不算")
    func counts() {
        let read = { (text: String) in XhsNote.count(.string(text)) }
        #expect(read("1.2万") == 12_000 && read("10万+") == 100_000 && read("1,234") == 1234 && read("890") == 890)
        #expect(read("") == nil && read("赞") == nil && XhsNote.count(.int(7)) == 7)
    }

    @Test("话题「#名字[话题]#」读成「#名字」，别的 # 不动")
    func topics() {
        #expect(XhsNote.readable("看海 #海边日落[话题]# #不是话题") == "看海 #海边日落 #不是话题")
    }
}
