import Foundation
import Shared
import Testing
@testable import Shell

// 图文的消息样例：公众号小绿书（公众号这条线第 08 张）、小红书的笔记（小红书这条线第 02 张）。图文详情每张图带文件名和下没下、
// 只在备份里的那份（待定第 167 张）。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件过了 500 行）。
extension WindowMessageSamplesTests {
    @Test("公众号小绿书照图文显示（公众号这条线第 08 张）：列表那一条带几张图、图文详情，后台写出来的和样例一样；网页问的外框转得过去") func note() throws {
        var item = WindowAPI.Item(id: 12, source: "wechat", url: "https://mp.weixin.qq.com/s/FakePicture01", authorHandle: "fakeaccount", lead: "周末",
                                  savedAt: Date(timeIntervalSince1970: 1_797_296_400), publishedAt: Date(timeIntervalSince1970: 1_796_176_800),
                                  authorId: "MzkxMjM0NTY3OA==", authorName: "虚构公众号",
                                  media: [.init(kind: .image, width: 1080, height: 1440, thumb: "himind://files/thumb/12/1.webp?v=9")],
                                  summary: "周末去看海。 第二行")
        item.noteCount = 2
        #expect(try written(item) == json(sample("noteItem")))
        let note = NoteAPI.Reply(id: 12, text: "周末去看海。\n第二行",
                                 images: [.init(src: "himind://files/item/12/1.webp?v=9", width: 1080, height: 1440, file: "1.webp", state: .done),
                                          .init(src: "https://mmbiz.qpic.cn/fake/pic-2.jpg", width: 1080, height: 1440, file: "2.webp", state: .remote)])
        #expect(try written(note) == json(sample("note")))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestNote")) == .request(id: 931, method: "GET", path: "/v1/items/note?id=12", body: nil))
        #expect(WindowAPI.forwarded.contains(NoteAPI.path))
    }

    @Test("小红书的笔记（小红书这条线第 02 张）：列表那一条带几张图和点赞数、图文详情带评论（作者回的标 self）、实况图带会动的那段，后台写出来的和样例一样") func xhsNote() throws {
        var item = WindowAPI.Item(id: 13, source: "xhs", url: "https://www.xiaohongshu.com/explore/6a0000000000000000000001", authorHandle: "虚构的博主",
                                  lead: "虚构的海边日落", savedAt: Date(timeIntervalSince1970: 1_797_382_800),
                                  publishedAt: Date(timeIntervalSince1970: 1_797_336_000), authorId: "5f0000000000000000000001",
                                  media: [.init(kind: .image, width: 1080, height: 1350, thumb: "https://sns-img-qc.xhscdn.com/notes_pre_post/1040g0000000000000000001")],
                                  stats: .init(replies: 2, reposts: nil, likes: 34_000, views: nil))
        item.noteCount = 2
        #expect(try written(item) == json(sample("xhsNoteItem")))
        let note = NoteAPI.Reply(id: 13, text: "周末去海边拍日落。\n#海边日落 #周末去哪",
                                 images: [.init(src: "https://sns-img-qc.xhscdn.com/notes_pre_post/1040g0000000000000000001", width: 1080, height: 1350,
                                                file: "1.webp", state: .remote),
                                          // 第二张是实况图（小红书这条线第 07 张）：带会动的那一段
                                          .init(src: "https://sns-img-qc.xhscdn.com/notes_pre_post/1040g0000000000000000002", width: 1080, height: 1440,
                                                file: "2.webp", state: .remote,
                                                live: .init(src: "https://sns-bak-v1.xhscdn.com/stream/fake/live-2.mp4", file: "3.mp4", state: .remote))],
                                 comments: [.init(name: "看海的人", avatar: "https://sns-avatar-qc.xhscdn.com/avatar/c1", text: "在哪个海边？",
                                                  time: "2026-12-15 上海", likes: 12_000, byAuthor: false),
                                            .init(name: "虚构的博主", avatar: nil, text: "青岛的，傍晚去", time: "2026-12-15 上海", likes: nil, byAuthor: true)],
                                 // 在 himind 里删了已下载的这张（只在备份里，待定第 163 张）
                                 backup: .init(folder: "收藏/小红书/虚构的博主/2026-12-15 虚构的海边日落", kinds: [.only], images: ["1.webp"], videos: [],
                                               places: ["t7"], restoring: false))
        #expect(try written(note) == json(sample("xhsNote")))
    }

    @Test("Instagram 几张里夹着一段视频（Instagram这条线第 03 张）：那一张带着放哪个地址、叫什么、下没下、有没有声音（第 07 张），图是它的封面，后台写出来的和样例一样")
    func insNote() throws {
        let at = "https://scontent.cdninstagram.com/v/"
        let clip = NoteAPI.Video(src: at + "fake-2.mp4?oe=6A000000", width: 720, height: 900, file: "3.mp4", state: .pending, silent: true)
        let note = NoteAPI.Reply(id: 14, text: "港口的清晨。",
                                 images: [.init(src: at + "fake-1.jpg?oe=6A000000", width: 1080, height: 1350, file: "1.webp", state: .remote),
                                          .init(src: "himind://files/item/14/2.webp?v=9", width: 720, height: 900, file: "2.webp", state: .done, video: clip)])
        #expect(try written(note) == json(sample("insNote")))
    }

    @Test("哔哩哔哩的动态、专栏（哔哩哔哩这条线第 09 张）：一共多少条评论、置顶、评论里的图、下面的回复、还有几条没存，后台写出来的和样例一样；没有的都不写")
    func biliNote() throws {
        let owner = "虚构的木匠", at = "https://i0.hdslb.com/bfs/"
        let answer = NoteAPI.Comment(name: owner, avatar: nil, text: "第一次做成这样很好了", time: "2026-11-09 浙江", likes: nil, byAuthor: true)
        let note = NoteAPI.Reply(
            id: 21, text: "小凳子做完了",
            images: [.init(src: at + "article/fake-pic-11.jpg", width: 1080, height: 1440, file: "1.webp", state: .remote)],
            comments: [.init(name: owner, avatar: nil, text: "木料尺寸写在第三张图里 [doge]", time: "2026-11-08 浙江", likes: 126, byAuthor: true, pinned: true),
                       .init(name: "刨花飞舞", avatar: at + "face/fake-face-11.jpg", text: "照着做了一个，\n泡了一夜才敲进去。", time: "2026-11-09 上海",
                             likes: 34, byAuthor: false,
                             images: [.init(src: at + "new_dyn/fake-reply-1.jpg", width: 1200, height: 1600, file: "3.webp", state: .remote)],
                             replies: [answer], more: 1)],
            total: 9)
        #expect(try written(note) == json(sample("biliNote")))
        // 专栏（第 07 张）：正文里图夹在段落中间，地址就是那张图的
        let picture = at + "article/fake-pic-21.jpg"
        var column = NoteAPI.Reply(id: 22, text: "三脚架要重。\n快门线要带。",
                                   images: [.init(src: picture, width: 1600, height: 900, file: "1.webp", state: .remote)])
        column.body = "## 要带的\n\n三脚架要重。\n\n![图片](\(picture))\n\n快门线要带。"
        #expect(try written(column) == json(sample("biliColumn")))
        // 转发的动态（第 11 张）：原动态是谁哪天发的、字、图、里面那条视频；已经删了的只说一声
        var original = NoteAPI.Original(name: "虚构的观星人", text: "剪了三天",
                                        images: [.init(src: at + "article/fake-pic-11.jpg", width: 1440, height: 1080, file: "1.webp", state: .remote)])
        original.avatar = at + "face/fake-face-1.jpg"
        original.published = "2026-11-08T12:00:00.000Z"
        original.url = "https://t.bilibili.com/900000000000000002"
        original.title = "终于能看了"
        original.card = .init(title: "山顶看一夜星星（延时）", url: "https://www.bilibili.com/video/BV1Fake00001",
                              cover: .init(src: at + "archive/fake-cover-9.jpg", width: 1280, height: 720, file: "2.webp", state: .remote), duration: "03:49")
        var forward = NoteAPI.Reply(id: 23, text: "三分四十九秒那里有流星", images: [])
        forward.original = original
        #expect(try written(forward) == json(sample("biliForward")))
        var gone = NoteAPI.Reply(id: 24, text: "可惜", images: [])
        gone.original = .init(gone: true)
        #expect(try written(gone) == json(sample("biliForwardGone")))
        // 一共 0 条、一样都没有的：和没有这几样的来源写出来一个样
        #expect(try written(NoteAPI.Reply(id: 21, text: "", images: [], total: 0)) == written(NoteAPI.Reply(id: 21, text: "", images: [])))
    }
}
