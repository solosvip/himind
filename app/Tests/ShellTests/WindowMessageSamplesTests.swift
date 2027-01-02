import Foundation
import Shared
import Testing
@testable import Shell

// 窗口那条线的消息样例（app/Tests/Samples/WindowMessages.json，第 1 段第 05 张工单）：后台写出来的列表、
// 外框收发的消息都和样例一样；网页那边（web/src/bridge 的小测试）照同一份核对。三边谁改了格式，这里或网页那边就变红。
@MainActor
@Suite struct WindowMessageSamplesTests {
    func sample(_ path: String...) throws -> Any {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Samples/WindowMessages.json")
        var value: Any = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
        for key in path { value = try #require((value as? [String: Any])?[key], "样例里没有 \(path.joined(separator: "."))") }
        return value
    }

    /// 字段顺序、数字和布尔的写法不算区别，比的是内容
    func json(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed]), as: UTF8.self)
    }

    let item = WindowAPI.Item(
        id: 7, source: "x", url: "https://x.com/amu_tools/status/1", authorHandle: "amu_tools", lead: "第一行\n第二行",
        savedAt: Date(timeIntervalSince1970: 1_794_272_400), publishedAt: Date(timeIntervalSince1970: 1_792_656_000),
        authorId: "123456", authorName: "工具箱阿木", avatar: "himind://files/avatar/x/123456?v=1731301234",
        media: [.init(kind: .image, width: 1200, height: 800, thumb: "himind://files/thumb/7/1.webp?v=1731301234"),
                .init(kind: .clip, width: 720, height: 720),
                // 媒体下载第 01 张：不下载的从原网站拿；原网站拿不到了的写 gone
                .init(kind: .image, width: 1600, height: 900, thumb: "https://pbs.twimg.com/media/fake-2.jpg?name=small"),
                .init(kind: .image, width: 640, height: 480, gone: true),
                // 媒体下载第 03 张：视频的封面
                .init(kind: .video, width: 1280, height: 720, thumb: "himind://files/thumb/7/5.webp?v=1731301234")],
        stats: .init(replies: 128, reposts: 860, likes: 5400, views: 410000), read: true, starred: true, categories: [2])
    let plain = WindowAPI.Item(id: 9, source: "x", url: "https://x.com/quiet/status/2", authorHandle: "quiet", lead: "没有配图的旧收藏",
                               savedAt: Date(timeIntervalSince1970: 1794186000), publishedAt: Date(timeIntervalSince1970: 1_792_656_000),
                               authorId: "u-quiet")
    /// 后台回的列表每一行都带平台编号
    var listed: [WindowAPI.Item] { [numbered(item, "1"), numbered(plain, "2")] }
    func numbered(_ one: WindowAPI.Item, _ id: String) -> WindowAPI.Item { var one = one; one.sourceId = id; return one }
    var page: WindowAPI.Page { WindowAPI.Page(items: listed, start: 3, total: 9) }
    /// 公众号这条线第 02 张：文章那一行多一个摘要，封面是配图的第一张（不下载的从原网站拿）
    let article = WindowAPI.Item(id: 12, source: "wechat", url: "https://mp.weixin.qq.com/s/FakeShortLink01", authorHandle: "虚构公众号",
                                 lead: "虚构的公众号文章", savedAt: Date(timeIntervalSince1970: 1_796_259_600),
                                 publishedAt: Date(timeIntervalSince1970: 1_796_176_800), authorId: "3912345678", authorName: "虚构公众号",
                                 avatar: "himind://files/avatar/wechat/3912345678?v=1731301234",
                                 media: [.init(kind: .image, width: 900, height: 383, thumb: "https://mmbiz.qpic.cn/fake/cover.jpg")], summary: "一句话摘要")

    func written(_ value: some Encodable) throws -> String {
        try json(try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(value)))
    }

    @Test("后台回的一段、按编号再要的几条、时间轴的条数，都和样例一样") func listReplies() throws {
        #expect(try written(page) == json(sample("page")))
        #expect(try written(WindowAPI.Items(items: listed)) == json(sample("lookup")))
        let counts = WindowAPI.Counts(total: 9, newest: Date(timeIntervalSince1970: 1_794_272_400),
                                      oldest: Date(timeIntervalSince1970: 1_792_656_000), counts: [0, 1])
        #expect(try written(counts) == json(sample("counts")))
        // 搜索的一段不写一共几条（第 18 张工单）：防写成 "total": null 或 0，网页当成「一条都没有」
        #expect(try written(WindowAPI.Page(items: [item], start: 0, total: nil)) == json(sample("searchPage")))
        #expect(try written(WindowAPI.Page(items: [article], start: 0, total: 1)) == json(sample("articlePage")))
    }

    @Test("网页发来的样例外框都读得懂") func fromWeb() throws {
        #expect(BridgeMessage.parse(try sample("webToShell", "ready")) == .ready)
        #expect(BridgeMessage.parse(try sample("webToShell", "request"))
                == .request(id: 1, method: "GET", path: "/v1/items?source=x&limit=3&before=7", body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestLookup")) == .request(id: 2, method: "GET", path: "/v1/items/lookup?ids=7,9", body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestCounts"))
                == .request(id: 3, method: "GET", path: "/v1/items/counts?source=x&edges=1794240000000,1794326400000", body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestSearch")) == .request(
            id: 34, method: "GET", path: "/v1/items?source=x&limit=50&q=%E6%8F%90%E7%A4%BA%E8%AF%8D%20Prompt&from=1794240000000&to=1794326400000", body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "controls")) == .controls([CGRect(x: 12, y: 8, width: 38, height: 38)]))
        #expect(BridgeMessage.parse(try sample("webToShell", "traffic")) == .traffic(CGPoint(x: 26, y: 27)))
        let menuKeys = Dictionary(uniqueKeysWithValues: WindowCommands.defaults.map { ($0.key.rawValue, $0.value) })
        #expect(BridgeMessage.parse(try sample("webToShell", "menu"))
                == .menu(BridgeMessage.MenuState(sidebar: true, full: false, canFull: true, back: true, forward: false, keys: menuKeys)))
        // 旧网页没写各是什么键：照默认的
        #expect(BridgeMessage.parse(["type": "menu", "sidebar": true, "full": false, "canFull": true, "back": true, "forward": false] as [String: Any])
                == .menu(BridgeMessage.MenuState(sidebar: true, full: false, canFull: true, back: true, forward: false)))
    }

    @Test("外框发给网页的和样例一样") func toWeb() async throws {
        let response = BridgeMessage.response(id: 1, status: 200, body: try WindowAPI.encoder.encode(page))
        #expect(try json(response) == json(sample("shellToWeb", "response")))
        #expect(try json(BridgeMessage.agent(online: false)) == json(sample("shellToWeb", "agentOffline")))
        #expect(try json(BridgeMessage.agent(online: false, approval: true)) == json(sample("shellToWeb", "agentApproval")))
        #expect(try json(BridgeMessage.changed([7, 9])) == json(sample("shellToWeb", "changed")))
        // 防：「全部重取」的 null 被写成 [] 或者省掉，网页当成「没变」
        #expect(try json(BridgeMessage.changed(nil)) == json(sample("shellToWeb", "changedAll")))
        #expect(try json(BridgeMessage.categories) == json(sample("shellToWeb", "categories")))
        #expect(try json(BridgeMessage.knowledge(["n0000000301", "e0000000002"])) == json(sample("shellToWeb", "kb")))
        #expect(try json(BridgeMessage.active(true)) == json(sample("shellToWeb", "active")))
        #expect(try json(BridgeMessage.command(.back)) == json(sample("shellToWeb", "command")))
        #expect(try json(BridgeMessage.command(.selectAll)) == json(sample("shellToWeb", "commandSelectAll")))
        #expect(try json(BridgeMessage.command(.find)) == json(sample("shellToWeb", "commandFind")))
        #expect(try json(BridgeMessage.command(.findAll)) == json(sample("shellToWeb", "commandFindAll")))
        #expect(try json(BridgeMessage.command(.commandPalette)) == json(sample("shellToWeb", "commandPalette")))

        let agent = FakeAgent()
        agent.setDown(true)
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration)) { _ in }
        let offline = await bridge.forward(id: 2, method: "GET", path: "/v1/items?limit=50", body: nil)
        #expect(try json(offline) == json(sample("shellToWeb", "offline")))
    }

    @Test("阅读状态和标星（第 12 张工单）：后台写出来的和样例一样；网页发的筛选、标记、数条数外框读得懂、转得过去") func marks() throws {
        #expect(try written(MarkAPI.Marked(changed: [7])) == json(sample("marked")))
        #expect(try written(MarkAPI.Tallies(sources: [MarkAPI.Tally(source: "x", total: 9, unread: 3, starred: 1, trashed: 2, unsorted: 5, archived: 3)],
                                            categories: [MarkAPI.CategoryTally(category: 2, source: "x", count: 4)])) == json(sample("tallies")))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestUnread"))
            == .request(id: 9, method: "GET", path: "/v1/items?source=x&limit=3000&filter=unread", body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestMark"))
            == .request(id: 10, method: "POST", path: "/v1/items/mark", body: #"{"ids":[7],"starred":true}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestTallies")) == .request(id: 11, method: "GET", path: "/v1/items/tallies", body: nil))
        // 外框只替网页转列出来的路：标记、数条数都在里面
        #expect(MarkAPI.paths.isSubset(of: WindowAPI.forwarded))
    }

    @Test("分类（第 13 张工单）：后台写出来的和样例一样；网页发的列出、新建、改名、放进、按分类看、排顺序、删掉外框读得懂、转得过去") func categories() throws {
        let both = [CategoryAPI.Category(id: 2, name: "生图提示词", initials: "sttsc"), CategoryAPI.Category(id: 1, name: "AI 工具", initials: "agj")]
        #expect(try written(CategoryAPI.Categories(categories: both)) == json(sample("categories")))
        #expect(try written(CategoryAPI.Category(id: 3, name: "写作方法", initials: "xzff")) == json(sample("category")))
        #expect(try written(CategoryAPI.Removed(items: [7, 5])) == json(sample("removed")))
        let requests: [(String, String, String, String?)] = [
            ("requestCategories", "GET", "/v1/categories", nil),
            ("createCategory", "POST", "/v1/categories", #"{"name":"写作方法"}"#),
            ("renameCategory", "POST", "/v1/categories/rename", #"{"id":3,"name":"写作"}"#),
            ("fileItems", "POST", "/v1/items/file", #"{"ids":[7],"category":2,"add":true}"#),
            ("requestCategory", "GET", "/v1/items?source=x&limit=3000&category=2", nil),
            ("orderCategories", "POST", "/v1/categories/order", #"{"ids":[2,1,3]}"#),
            ("removeCategory", "POST", "/v1/categories/delete", #"{"id":3}"#),
        ]
        for (id, (name, method, path, body)) in requests.enumerated() {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: 12 + id, method: method, path: path, body: body), "\(name)")
        }
        // 尚未归类（待定第 31 张）：category=none
        #expect(BridgeMessage.parse(try sample("webToShell", "requestUnsorted")) == .request(id: 16, method: "GET", path: "/v1/items?source=x&limit=3000&category=none", body: nil))
        #expect(CategoryAPI.paths.isSubset(of: WindowAPI.forwarded))
    }

    @Test("作者（第 14 张工单）：后台写出来的全部作者、资料卡、置顶回的那一个和样例一样；网页发的要作者、资料卡、置顶、作者页外框读得懂、转得过去") func authors() throws {
        let amu = AuthorAPI.Author(id: "123456", name: "工具箱阿木", handle: "amu_tools", avatar: "himind://files/avatar/x/123456?v=1731301234",
                                   initials: "gjxam", letter: "G", count: 2, lastSaved: Date(timeIntervalSince1970: 1_794_272_400), pinned: true)
        let quiet = AuthorAPI.Author(id: "u-quiet", name: "quiet", handle: "quiet", avatar: nil, initials: "quiet", letter: "Q", count: 1,
                                     lastSaved: Date(timeIntervalSince1970: 1_794_186_000), pinned: false)
        #expect(try written(AuthorAPI.Authors(authors: [amu, quiet])) == json(sample("authors")))
        #expect(try written(AuthorAPI.Profile(author: amu, bio: "每天分享一个能直接用的免费工具", url: "https://x.com/amu_tools")) == json(sample("profile")))
        #expect(try written(amu) == json(sample("author")))
        let requests: [(String, String, String, String?)] = [
            ("requestAuthors", "GET", "/v1/authors?source=x", nil),
            ("requestProfile", "GET", "/v1/authors/profile?source=x&id=123456", nil),
            ("pinAuthor", "POST", "/v1/authors/pin", #"{"source":"x","id":"123456","pinned":true}"#),
            ("requestAuthor", "GET", "/v1/items?source=x&limit=3000&author=123456", nil),
        ]
        for (id, (name, method, path, body)) in requests.enumerated() {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: 19 + id, method: method, path: path, body: body), "\(name)")
        }
        #expect(AuthorAPI.paths.isSubset(of: WindowAPI.forwarded))
    }

    @Test("删评论（第 11 张工单）：后台写出来的和样例一样；网页发的删几条、仅保留作者本人外框读得懂、转得过去") func comments() throws {
        #expect(try written(CommentAPI.Deleted(deleted: ["104", "105"])) == json(sample("deleted")))
        #expect(BridgeMessage.parse(try sample("webToShell", "deleteComments"))
                == .request(id: 23, method: "POST", path: CommentAPI.delete, body: #"{"id":7,"comments":["104","105"]}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "keepAuthor"))
                == .request(id: 24, method: "POST", path: CommentAPI.delete, body: #"{"id":7,"keep":"author"}"#))
        #expect(CommentAPI.paths.isSubset(of: WindowAPI.forwarded))
    }

    @Test("公众号详情问这一篇存下了什么（公众号这条线第 18 张；只在备份里的图，待定第 154 张；原版里的视频转到哪了，第 25 张）：后台写出来的和样例一样；网页问的外框转得过去") func savedArticle() throws {
        let reply = SavedArticle.Reply(original: false, trial: true, text: "# 一篇文章\n\n正文。\n\n![](himind://files/item/7/2.webp?v=9)\n", backup: .init(
            folder: "收藏/公众号/虚构公众号/2026-12-01 一篇文章", kinds: [.broken, .only], images: ["3.webp", "4.webp"], videos: [], places: ["t7"], restoring: false),
            links: ["4.webp": "https://mmbiz.qpic.cn/fake/body-4.jpg"],
            videos: [.init(video: "wxv_3000000000000000001", file: "5.mp4", number: 1,
                           transcript: .init(state: .done, progress: 1, segments: [.init(start: 0, end: 4, text: "这一期讲周末的早餐。")])),
                     .init(video: "wxv_3000000000000000002", file: "6.mp4", number: 2)])
        #expect(try written(reply) == json(sample("savedArticle")))
        // 普通网页带着自己写的作者、发布时间（网页这条线第 02 张），原版没存成是为什么（第 03 张），会动的从哪放（第 09 张）
        let page = SavedArticle.Page(byline: "张三", published: Date(timeIntervalSince1970: 1_797_336_000), recognized: true, problem: "too_big",
                                     live: "himind-live://a.com.i7/x")
        #expect(try written(SavedArticle.Reply(original: false, trial: false, text: "# 笔记写短一点\n\n正文。\n", page: page)) == json(sample("savedWebPage")))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestArticle")) == .request(id: 909, method: "GET", path: "/v1/items/article?id=7", body: nil))
        #expect(WindowAPI.forwarded.contains(SavedArticle.path))
    }

    @Test("复制路径给 AI（第 17 张工单）：后台写出来的路径和样例一样；网页要路径外框转得过去，叫外框放进剪贴板的读得懂") func paths() throws {
        let file = "/Users/me/himind资料库/收藏/X/@amu_tools/2026-10-22 一个好用的小工具/内容.md"
        #expect(try written(ContentPaths.Paths(paths: [.init(id: 7, path: file), .init(id: 9, path: "/Users/me/himind资料库/收藏/X/@quiet/2026-10-20 另一条/内容.md")]))
                == json(sample("paths")))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestPaths")) == .request(id: 31, method: "GET", path: "/v1/items/paths?ids=7,9", body: nil))
        #expect(WindowAPI.forwarded.contains(ContentPaths.path))
        #expect(BridgeMessage.parse(try sample("webToShell", "copy")) == .copy("- 工具箱阿木（@amu_tools）「一个好用的小工具」：" + file))
    }

    @Test("看大图里存原尺寸图片（第 20 张工单）：网页叫外框存图、在访达中显示的读得懂；外框回的存成的路径和样例一样") func saveImage() throws {
        let image = try #require(ListImage(url: URL(string: "himind://files/item/7/1.webp?v=2026-11-10T010000000Z")!))
        #expect(BridgeMessage.parse(try sample("webToShell", "save"))
                == .save(id: 32, image: image, format: .png, name: "@amu_tools 2026-10-22 1", folder: nil))
        let path = "/Users/me/Downloads/@amu_tools 2026-10-22 1.png"
        #expect(BridgeMessage.parse(try sample("webToShell", "revealSaved")) == .reveal(id: 33, what: .saved(path)))
        let reply = BridgeMessage.response(id: 32, status: 200, body: try JSONSerialization.data(withJSONObject: ["path": path]))
        #expect(NSDictionary(dictionary: reply["body"] as? [String: Any] ?? [:]) == NSDictionary(dictionary: try sample("saved") as? [String: Any] ?? [:]))
    }

    @Test("废纸篓和撤销（第 15 张工单）：后台写出来的能撤的回话、彻底删除、撤一步、废纸篓里的一条和样例一样；网页发的外框读得懂、转得过去") func trash() throws {
        #expect(try written(Undoable(MarkAPI.Marked(changed: [7]), undo: 3)) == json(sample("undoable")))
        // 防：什么都没变也写出 undo，网页记下一步撤了没反应的
        #expect(try written(Undoable(MarkAPI.Marked(changed: [7]), undo: nil)) == json(sample("marked")))
        #expect(try written(TrashAPI.Purged(purged: [7])) == json(sample("purged")))
        #expect(try written(TrashAPI.Undone(changed: [7, 5], categories: true)) == json(sample("undone")))
        var trashed = plain
        trashed.trashed = true
        #expect(try written(WindowAPI.Items(items: [trashed])) == json(sample("trashedLookup")))
        let requests: [(String, String, String, String?)] = [
            ("trashItems", "POST", "/v1/items/trash", #"{"ids":[7],"trashed":true}"#),
            ("purgeItems", "POST", "/v1/items/purge", #"{"ids":[7]}"#),
            ("emptyTrash", "POST", "/v1/items/purge", #"{"source":"x"}"#),
            ("undo", "POST", "/v1/undo", #"{"undo":3}"#),
            ("requestTrash", "GET", "/v1/items?source=x&limit=3000&trash=1", nil),
            ("markQuiet", "POST", "/v1/items/mark", #"{"ids":[7],"read":true,"quiet":true}"#),
        ]
        for (id, (name, method, path, body)) in requests.enumerated() {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: 25 + id, method: method, path: path, body: body), "\(name)")
        }
        #expect(TrashAPI.paths.isSubset(of: WindowAPI.forwarded))
    }

    @Test("设置页：后台写出来的设置、资料库、空间、下载情况、插件情况和样例一样；网页发的外框读得懂") func settings() throws {
        let ratios = [0.119, 0.121, 0.122, 0.124, 0.126, 0.128, 0.132, 0.137, 0.144, 0.148, 0.156, 0.162, 0.172, 0.182, 0.19, 0.201, 0.212,
                      0.232, 0.246, 0.278, 0.309, 0.323, 0.379, 0.422, 0.468, 0.528]
        // 外观（第 37 张）：选了米灰，调过米灰和白两种纸；下载媒体（媒体下载第 01 张）开着、只勾 X
        let settings = SettingsAPI.Settings(imageQuality: 90, imageRatios: ratios, paper: "mi", paperAlpha: ["mi": 40, "white": 80],
                                            mediaDownload: .init(enabled: true, images: ["x"], videos: []),
                                            mediaSources: [.init(id: "x", images: true, videos: false), .init(id: "xhs", images: false, videos: false),
                                                           .init(id: "douyin", images: false, videos: false),
                                                           .init(id: "youtube", images: false, videos: false, online: true),
                                                           .init(id: "ins", images: false, videos: false)],
                                            advanced: true, shortcuts: ["find": "", "star": "ctrl+alt+KeyG"],
                                            exportAsk: true, exportFolder: "/Users/me/图片导出", wechatLook: "cards", wechatAutoSave: true,
                                            inboxTweetAutoSave: true, xhsAutoSave: true, douyinAutoSave: true, redditAutoSave: true, youtubeAutoSave: true,
                                            biliAutoSave: true, insAutoSave: true, webDot: false, webDotHidden: ["juejin.cn", "sspai.com"], photoFiling: false,
                                            automatic: ["filing": false, "pictures": true, "intros": true, "prompts": true, "check": true,
                                                        "drill": true, "web": true])
        #expect(try written(settings) == json(sample("settings")))
        #expect(try written(SettingsAPI.Library(path: "/Users/me/himind资料库")) == json(sample("library")))
        let parts = [("items", 1_620_000_000), ("database", 86_000_000), ("cache", 214_000_000), ("models", 0), ("runtimes", 0), ("other", 2_000_000)]
        let counted = parts.map { SettingsAPI.Storage.Part(name: $0.0, bytes: Int64($0.1)) }
        // 收藏里的媒体各占多少（统计页第 02 张）
        let media = [("image", 620_000_000), ("clip", 40_000_000), ("video", 900_000_000), ("avatar", 3_000_000)]
            .map { SettingsAPI.Storage.Part(name: $0.0, bytes: Int64($0.1)) }
        // 语义搜索索引单独数（算在数据库里），盘还剩多少每回现读（统计页第 04 张）
        var storage = SettingsAPI.Storage(parts: counted, media: media, semanticIndex: 52_000_000, measuredAt: Date(timeIntervalSince1970: 1_794_272_400))
        storage.free = 412_000_000_000
        #expect(try written(storage) == json(sample("storage")))
        // 大的资料库在重数：先给上回数的（第 1 段第 46 张），这里是升级前记的、还没单独数语义索引；一回都没数过、还没数完：空的、不写什么时候数的
        var counting = SettingsAPI.Storage(parts: counted, media: media, measuredAt: Date(timeIntervalSince1970: 1_794_271_320), measuring: true)
        counting.free = 412_000_000_000
        #expect(try written(counting) == json(sample("storageCounting")))
        #expect(try written(SettingsAPI.Storage(parts: [], measuring: true)) == json(sample("storageFirst")))
        let downloads = SettingsAPI.Downloads(failed: 3, reasons: [.init(reason: "无法连接网络", count: 2), .init(reason: "下载时原网站出错（500）", count: 1)],
                                              waiting: 0, busy: false)
        #expect(try written(downloads) == json(sample("downloads")))
        let plugin = SettingsAPI.Plugin(seenAt: Date(timeIntervalSince1970: 1_794_272_400), savedAt: Date(timeIntervalSince1970: 1_794_271_320),
                                        version: "0.4.5", bundled: "0.4.6", stuck: true)
        #expect(try written(plugin) == json(sample("plugin")))

        #expect(BridgeMessage.parse(try sample("webToShell", "requestSettings")) == .request(id: 4, method: "GET", path: "/v1/settings", body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "saveSettings"))
                == .request(id: 5, method: "PUT", path: "/v1/settings", body: #"{"image_quality":90}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "savePaper"))
                == .request(id: 35, method: "PUT", path: "/v1/settings", body: #"{"paper":"mi","paper_alpha":{"mi":40}}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "saveMediaDownload"))
                == .request(id: 74, method: "PUT", path: "/v1/settings", body: #"{"media_download":{"enabled":false,"images":["x"],"videos":[]}}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "retryDownloads")) == .request(id: 6, method: "POST", path: "/v1/downloads/retry", body: "{}"))
        #expect(BridgeMessage.parse(try sample("webToShell", "reveal")) == .reveal(id: 7, what: .library))
        #expect(try json(BridgeMessage.command(.openSettings)) == json(sample("shellToWeb", "commandSettings")))
        // 按住 ⌥ 点「高级设置」、按 ⌥⌘,（待定第 37 张）
        #expect(try json(BridgeMessage.command(.openAdvanced)) == json(sample("shellToWeb", "commandAdvanced")))
    }

    @Test("手机收集（第 25 张工单）：后台写出来的收件箱和样例一样；网页发的几条外框读得懂、转得过去，系统设置只开提醒事项那一页") func phoneInbox() throws {
        let inbox = PhoneAPI.Inbox(on: true, state: .watching,
                                   collected: 2, collectedAt: Date(timeIntervalSince1970: 1_795_053_600),
                                   shortcut: "https://www.icloud.com/shortcuts/0123456789abcdef0123456789abcdef", qr: "data:image/png;base64,iVBORw0KGgo=")
        #expect(try written(inbox) == json(sample("phoneInbox")))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestPhoneInbox")) == .request(id: 44, method: "GET", path: PhoneAPI.inbox, body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "turnPhoneInbox")) == .request(id: 45, method: "PUT", path: PhoneAPI.inbox, body: #"{"on":true}"#))
        #expect(WindowAPI.forwarded.contains(PhoneAPI.inbox), "防：后台加了路，外框没放行")
        #expect(BridgeMessage.parse(try sample("webToShell", "openPrivacy")) == .open(URL(string: PhoneAPI.privacySettings)!))
        #expect(BridgeMessage.parse(try sample("webToShell", "openLoginItems")) == .open(URL(string: BackgroundService.loginItemsSettings)!))
        // 防：网页借这条路打开系统设置别的页、别的应用
        for other in ["x-apple.systempreferences:com.apple.preference.security?Privacy_Camera", "file:///etc/hosts", "shortcuts://run-shortcut?name=a"] {
            #expect(BridgeMessage.parse(["type": "open", "url": other]) == nil, "\(other)")
        }
    }

    @Test("Telegram 机器人（第 26 张工单）：后台写出来的机器人和样例一样；网页发的几条外框读得懂、转得过去") func telegramBot() throws {
        let bot = TelegramAPI.Bot(state: .bound, bot: "himind_me_bot", user: "@me", collected: 3, collectedAt: Date(timeIntervalSince1970: 1_795_053_600))
        #expect(try written(bot) == json(sample("telegramBot")))
        #expect(try written(TelegramAPI.Bot(state: .off)) == json(["state": "off", "collected": 0]), "没有的不写")
        #expect(BridgeMessage.parse(try sample("webToShell", "requestTelegram")) == .request(id: 47, method: "GET", path: TelegramAPI.bot, body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "connectTelegram"))
            == .request(id: 48, method: "POST", path: TelegramAPI.token, body: #"{"token":"123456789:AAEfakefakefakefakefakefakefakefake"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "rebindTelegram")) == .request(id: 49, method: "POST", path: TelegramAPI.rebind, body: "{}"))
        #expect(BridgeMessage.parse(try sample("webToShell", "removeTelegram")) == .request(id: 50, method: "POST", path: TelegramAPI.remove, body: "{}"))
        #expect(BridgeMessage.parse(try sample("webToShell", "openBotFather")) == .open(URL(string: TelegramAPI.botFather)!))
        #expect(TelegramAPI.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }

    @Test("备份（第 27、28、29、30 张工单）：后台写出来的备份、历史版本和样例一样；网页发的几条外框读得懂、转得过去；选文件夹外框读得懂") func backup() throws {
        let state = BackupAPI.Backup(password: true, destinations: [
            .init(id: "a1b2c3d4", kind: .folder, name: "T7", location: "/Volumes/T7/himind备份", reachable: true,
                  lastAt: Date(timeIntervalSince1970: 1_795_053_600), lastResult: .ok, lastAdded: 4_404_019, lastFiles: 23, lastOkAt: Date(timeIntervalSince1970: 1_795_053_600),
                  drill: .init(at: Date(timeIntervalSince1970: 1_795_053_600), ok: true, files: 20),
                  other: .init(name: "MacBook Pro", at: Date(timeIntervalSince1970: 1_795_050_000))),
            .init(id: "e5f6a7b8", kind: .folder, name: "旧硬盘", location: "/Volumes/旧硬盘/himind备份", reachable: false,
                  lastAt: Date(timeIntervalSince1970: 1_794_967_200), lastResult: .failed, lastMessage: "找不到 /Volumes/旧硬盘/himind备份：外接硬盘未连接，或文件夹已被移走",
                  stale: true, drill: .init(at: Date(timeIntervalSince1970: 1_794_967_200), ok: false, files: 20,
                                            message: "随机还原的 20 个文件中，有 1 个与本机不一致：收藏/X/@tester/2026-11-18 虚构推文/图片/1.webp"),
                  oldPassword: true),
            .init(id: "c9d0e1f2", kind: .s3, name: "阿里云 OSS", location: "阿里云 OSS · cn-hangzhou · my-bucket/himind", reachable: true),
        ], running: .init(phase: .upload, destination: "a1b2c3d4", fraction: 0.5, secondsLeft: 12), nextAt: Date(timeIntervalSince1970: 1_795_057_200))
        #expect(try written(state) == json(sample("backup")))
        #expect(try written(BackupAPI.Backup(password: false, destinations: []))
            == json(["password": false, "destinations": [Any](), "on_battery": false, "schedule": ["mode": "hours", "hours": 1, "hour": 12, "only_on_power": false]]), "没有的不写")
        #expect(try written(BackupAPI.History(versions: [
            .init(id: "4f9a2c1e", time: Date(timeIntervalSince1970: 1_795_053_600), files: 3456, bytes: 1_288_490_188),
            .init(id: "b7d3e8f0", time: Date(timeIntervalSince1970: 1_794_967_200)),
        ])) == json(sample("backupHistory")))
        #expect(BridgeMessage.parse(try sample("webToShell", "setBackupSchedule"))
            == .request(id: 59, method: "POST", path: BackupAPI.schedule, body: #"{"mode":"daily","hours":1,"hour":3,"only_on_power":true}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestBackupHistory")) == .request(id: 60, method: "POST", path: BackupAPI.history, body: #"{"id":"a1b2c3d4"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "drillBackup")) == .request(id: 65, method: "POST", path: BackupAPI.drill, body: #"{"id":"a1b2c3d4"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "changeBackupPassword"))
            == .request(id: 66, method: "POST", path: BackupAPI.changePassword, body: #"{"old":"correct horse battery","new":"brand new horse staple"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestBackup")) == .request(id: 51, method: "GET", path: BackupAPI.state, body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "setBackupPassword"))
            == .request(id: 52, method: "POST", path: BackupAPI.password, body: #"{"password":"correct horse battery"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "pickFolder")) == .pick(id: 53, what: .folder))
        #expect(BridgeMessage.parse(try sample("webToShell", "addBackupFolder"))
            == .request(id: 54, method: "POST", path: BackupAPI.add, body: #"{"kind":"folder","path":"/Volumes/T7","name":"T7"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "removeBackupFolder")) == .request(id: 55, method: "POST", path: BackupAPI.remove, body: #"{"id":"e5f6a7b8"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "runBackup")) == .request(id: 56, method: "POST", path: BackupAPI.run, body: "{}"))
        // 第 28 张：测试连接、添加服务器或对象存储
        #expect(BridgeMessage.parse(try sample("webToShell", "testBackupRemote")) == .request(id: 57, method: "POST", path: BackupAPI.test, body: #"{"kind":"sftp","host":"nas.local","port":"22","user":"alice","login":"key","folder":"himind"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "addBackupRemote")) == .request(id: 58, method: "POST", path: BackupAPI.add, body: #"{"kind":"s3","provider":"aliyun","region":"cn-hangzhou","bucket":"my-bucket","folder":"himind","key_id":"LTAI5tFakeKeyId","secret":"fake-secret","name":"阿里云 OSS"}"#))
        #expect(try written(BackupAPI.Tested(ok: false, message: "AccessKey Secret 无效：与 AccessKey ID 不匹配", field: "secret")) == json(sample("backupTested")))
        #expect(try written(BackupAPI.Tested(ok: true, message: "已连接")) == json(["ok": true, "message": "已连接"]), "说不准是哪一项不写 field")
        #expect(BackupAPI.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }

    @Test("导入旧推文（第 35 张工单）：后台写出来的导到哪了和样例一样；网页发的几条外框读得懂、转得过去") func importOldTweets() throws {
        let state = ImportAPI.State(phase: .running, path: "/Users/someone/旧服务/twitter.db", done: 1234, total: 19323, added: 1200, existing: 30, unreadable: 4)
        #expect(try written(state) == json(sample("oldTweetsImport")))
        #expect(try written(ImportAPI.State(phase: .idle)) == json(["phase": "idle", "done": 0, "total": 0, "added": 0, "existing": 0, "unreadable": 0, "paused": false]),
                "没有的不写")
        #expect(BridgeMessage.parse(try sample("webToShell", "pickTweetDatabase")) == .pick(id: 70, what: .tweetDatabase))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestImport")) == .request(id: 71, method: "GET", path: ImportAPI.state, body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "startImport"))
            == .request(id: 72, method: "POST", path: ImportAPI.start, body: #"{"path":"/Users/someone/旧服务/twitter.db"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "pauseImport")) == .request(id: 73, method: "POST", path: ImportAPI.pause, body: #"{"paused":true}"#))
        #expect(ImportAPI.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }

    @Test("导出整条收藏（媒体下载第 04 张）：后台写出来的导到哪了和样例一样；网页发的几条外框读得懂、转得过去") func export() throws {
        let folder = "/Users/someone/导出 收藏", item = "/Users/someone/导出 收藏/2026-11-20 小明 一条推文"
        let state = ExportAPI.State(phase: .running, format: .markdown, folder: folder, total: 3, done: 1, missing: 2, saved: [item])
        #expect(try written(state) == json(sample("export")))
        #expect(try written(ExportAPI.State(phase: .idle)) == json(["phase": "idle", "total": 0, "done": 0, "missing": 0, "saved": [String](), "failures": [String]()]),
                "没有的不写")
        #expect(BridgeMessage.parse(try sample("webToShell", "requestExport")) == .request(id: 91, method: "GET", path: ExportAPI.state, body: nil))
        let start = BridgeMessage.parse(try sample("webToShell", "startExport"))
        #expect(start == .request(id: 92, method: "POST", path: ExportAPI.start, body: #"{"ids":[7,9],"format":"markdown","folder":"/Users/someone/导出 收藏"}"#))
        if case .request(_, _, _, let body?) = start {
            #expect(try WindowAPI.decoder.decode(ExportAPI.Request.self, from: Data(body.utf8)) == ExportAPI.Request(ids: [7, 9], format: .markdown, folder: folder))
        }
        #expect(BridgeMessage.parse(try sample("webToShell", "cancelExport")) == .request(id: 93, method: "POST", path: ExportAPI.cancel, body: "{}"))
        #expect(BridgeMessage.parse(try sample("webToShell", "revealExported")) == .reveal(id: 94, what: .exported(item)))
        #expect(ExportAPI.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }

    @Test("补下载（媒体下载第 02 张）：后台写出来的补到哪了、要补多少、已经下好的占多少和样例一样；网页发的几条外框读得懂、转得过去") func backfill() throws {
        let none = BackfillAPI.Plan(images: 0, videos: 0, bytes: 0, seconds: 0)
        let state = BackfillAPI.State(phase: .resting, done: 1000, total: 4230, seconds: 9800, restUntil: Date(timeIntervalSince1970: 1_795_249_800), missing: none)
        #expect(try written(state) == json(sample("backfill")))
        #expect(try written(BackfillAPI.Plan(images: 3230, videos: 0, bytes: 969_000_000, seconds: 11690)) == json(sample("backfillPlan")))
        #expect(try written(BackfillAPI.Local(bytes: 1_739_000_000, files: 5120)) == json(sample("localMedia")))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestBackfill")) == .request(id: 75, method: "GET", path: BackfillAPI.state, body: nil))
        let x = #"{"images":["x"],"videos":["x"]}"#
        #expect(BridgeMessage.parse(try sample("webToShell", "planBackfill")) == .request(id: 76, method: "POST", path: BackfillAPI.plan, body: x))
        #expect(BridgeMessage.parse(try sample("webToShell", "startBackfill")) == .request(id: 77, method: "POST", path: BackfillAPI.start, body: x))
        #expect(BridgeMessage.parse(try sample("webToShell", "pauseBackfill")) == .request(id: 78, method: "POST", path: BackfillAPI.pause, body: #"{"paused":true}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "measureLocalMedia")) == .request(id: 79, method: "POST", path: BackfillAPI.local, body: x))
        #expect(BridgeMessage.parse(try sample("webToShell", "removeLocalMedia")) == .request(id: 80, method: "POST", path: BackfillAPI.remove, body: x))
        #expect(BackfillAPI.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }

    @Test("视频（媒体下载第 03 张）：后台写出来的详情里的视频、另下一档回的和样例一样；网页发的另下一档外框读得懂、转得过去") func video() throws {
        let base = "https://video.twimg.com/ext_tw_video/1/pu/vid/avc1/"
        let qualities: [ItemDetail.Medium.Quality] = [
            .init(lines: 360, width: 640, height: 360, bytes: 1_040_000, src: "https://video.twimg.com/ext_tw_video/1/pu/vid/avc1/640x360/a.mp4"),
            .init(lines: 720, width: 1280, height: 720, bytes: 2_720_000, src: "https://video.twimg.com/ext_tw_video/1/pu/vid/avc1/1280x720/a.mp4"),
            .init(lines: 1080, width: 1920, height: 1080, bytes: nil),
        ]
        let link = "https://x.com/amu_tools/status/1/video/1"
        let videos: [ItemDetail.Medium] = [
            .init(kind: .video, width: 1920, height: 1080, src: "himind://files/item/7/1.webp?v=2026-11-10T010000000Z", state: .done, link: link,
                  video: .init(file: "2.mp4", src: "himind://files/item/7/2.mp4?v=2026-11-10T010000000Z", state: .done, lines: 720, qualities: qualities)),
            .init(kind: .video, width: 1920, height: 1080, src: "https://pbs.twimg.com/ext_tw_video_thumb/1/pu/img/a.jpg", state: .remote, link: link,
                  video: .init(file: "2.mp4", src: base + "1280x720/a.mp4", state: .remote, lines: 720, qualities: qualities,
                               // 转好了的（视频转文字第 01 张）：带着转出的分段；这一条里是第 2 个视频
                               transcript: .init(state: .done, progress: 1, segments: [.init(start: 0, end: 4.5, text: "大家好，今天聊聊怎么做笔记。"),
                                                                                         .init(start: 4.5, end: 9.25, text: "先说为什么要记。")]),
                               number: 2)),
        ]
        #expect(try written(videos) == json(sample("videos")))
        #expect(try written(ItemDetail.Medium.Video(file: "2.mp4", src: base + "1920x1080/a.mp4", state: .pending, lines: 1080, qualities: qualities))
            == json(sample("videoDownload")))
        #expect(BridgeMessage.parse(try sample("webToShell", "downloadVideo"))
            == .request(id: 81, method: "POST", path: VideoAPI.download, body: #"{"id":7,"file":"2.mp4","lines":1080}"#))
        let asked = try #require(try sample("webToShell", "downloadVideo", "body") as? String)
        #expect(try JSONDecoder().decode(VideoAPI.Request.self, from: Data(asked.utf8)) == VideoAPI.Request(id: 7, file: "2.mp4", lines: 1080))
        #expect(VideoAPI.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }

    @Test("详情（第 10 张工单）：后台写出来的一条的详情和样例一样；网页发的要详情外框读得懂、转得过去") func detail() throws {
        let saved = Date(timeIntervalSince1970: 1_794_272_400)
        let published = Date(timeIntervalSince1970: 1_792_656_000)
        func post(_ id: String, _ handle: String, _ text: String, media: [ItemDetail.Medium] = [], quote: [ItemDetail.Post] = [],
                  article: ItemDetail.Article? = nil) -> ItemDetail.Post {
            ItemDetail.Post(id: id, url: "https://x.com/\(handle)/status/\(id)", authorHandle: handle, authorName: handle == "amu_tools" ? "工具箱阿木" : handle,
                            avatar: handle == "amu_tools" ? "himind://files/avatar/x/123456?v=1731301234" : nil, text: text,
                            publishedAt: handle == "quiet" ? nil : published, stats: id == "1" ? .init(replies: 128, reposts: 860, likes: 5400, views: 410000) : nil,
                            media: media, quote: quote, article: article)
        }
        let root = post("1", "amu_tools", "第一行\n第二行 https://example.com", media: [
            // 搜索第 07 张：file 是 图片/ 里的文件名（点开搜索结果时照它找到命中的那张）
            .init(kind: .image, width: 1200, height: 800, src: "himind://files/item/7/1.webp?v=2026-11-10T010000000Z", state: .done, file: "1.webp"),
            .init(kind: .clip, width: 720, height: 720, src: nil, state: .failed, error: "无法连接网络", file: "2.mp4"),
            .init(kind: .video, width: 0, height: 0, src: nil, state: .pending, link: "https://x.com/amu_tools/status/1/video/1"),
        ], quote: [post("5", "quiet", "被引用的那条", media: [
            // 媒体下载第 01 张：不下载的给原网站的地址；原网站拿不到了的不给地址
            .init(kind: .image, width: 1600, height: 900, src: "https://pbs.twimg.com/media/fake-5.jpg?name=orig", state: .remote),
            .init(kind: .clip, width: 480, height: 480, src: nil, state: .gone, error: "原网站上已没有此文件（404），原内容可能已被删除"),
        ])])
        let article = ItemDetail.Article(title: "长文标题", cover: nil, blocks: [
            .init(kind: .heading, text: "小标题", level: 1), .init(kind: .paragraph, text: "一段话"),
            .init(kind: .media, medium: .init(kind: .image, width: 800, height: 600, src: nil, state: .pending)),
            .init(kind: .tweet, url: "https://x.com/i/status/9"), .init(kind: .divider),
        ])
        let detail = ItemDetail.Detail(id: 7, source: "x", url: "https://x.com/amu_tools/status/1", savedAt: saved,
                                       file: "/Users/me/himind资料库/收藏/X/@amu_tools/2026-10-22 一个好用的小工具/内容.md", root: root,
                                       thread: [post("2", "amu_tools", "推文串第二条", article: article)],
                                       comments: [.init(post: post("3", "amu_tools", "作者补充"), byAuthor: true, replies: []),
                                                  .init(post: post("4", "bob", "别人的评论"), byAuthor: false,
                                                        replies: [.init(post: post("6", "amu_tools", "作者回他"), byAuthor: true, replies: [])])],
                                       // 备份整理第 10 张：只在备份里的图片、视频，定了恢复、没成的原因
                                       backup: .init(folder: "收藏/X/@amu_tools/2026-10-22 一个好用的小工具", kinds: [.only, .broken], images: ["3.webp"],
                                                     videos: ["5.mp4"], places: ["t7"], restoring: true, problem: "备份中没有此文件"))
        let wrote = try written(detail)
        #expect(wrote == (try? json(sample("detail"))), "后台写出来的：\(wrote)")
        #expect(BridgeMessage.parse(try sample("webToShell", "requestDetail")) == .request(id: 8, method: "GET", path: "/v1/items/detail?id=7", body: nil))
        #expect(WindowAPI.forwarded.contains(ItemDetail.path))
        #expect(BridgeMessage.parse(try sample("webToShell", "open")) == .open(URL(string: "https://x.com/amu_tools/status/1")!))
    }

    @Test("翻译（第 23 张工单）：后台写出来的翻过的详情和样例一样；网页发的翻译外框读得懂、转得过去") func translate() throws {
        let published = Date(timeIntervalSince1970: 1_792_656_000)
        func post(_ id: String, _ handle: String, _ text: String, article: ItemDetail.Article? = nil, translatable: Bool? = true,
                  translation: ItemDetail.Translation? = nil) -> ItemDetail.Post {
            ItemDetail.Post(id: id, url: "https://x.com/\(handle)/status/\(id)", authorHandle: handle, authorName: handle, avatar: nil, text: text,
                            publishedAt: published, stats: nil, media: [], quote: [], article: article, translatable: translatable, translation: translation)
        }
        let article = ItemDetail.Article(title: "Title", cover: nil, blocks: [.init(kind: .paragraph, text: "First"), .init(kind: .code, text: "npm test")])
        let detail = ItemDetail.Detail(
            id: 7, source: "x", url: "https://x.com/alice/status/1", savedAt: Date(timeIntervalSince1970: 1_794_272_400),
            file: "/Users/me/himind资料库/收藏/X/@alice/2026-10-22 Hello/内容.md",
            root: post("1", "alice", "Hello world", translation: .init(text: "你好，世界")),
            thread: [post("2", "alice", "https://x.com/i/article/1", article: article,
                          translation: .init(text: "https://x.com/i/article/1", article: .init(title: "标题", blocks: ["第一段", nil]), partial: true))],
            comments: [.init(post: post("4", "bob", "Nice idea"), byAuthor: false, replies: [])],
            progress: .init(done: 21, total: 60, pieces: 4, running: true), auto: .init(phase: .running), translating: ["4"])
        let wrote = try written(detail)
        #expect(wrote == (try? json(sample("translated"))), "后台写出来的：\(wrote)")
        #expect(BridgeMessage.parse(try sample("webToShell", "translate")) == .request(id: 43, method: "POST", path: TranslateAPI.path, body: #"{"id":7,"part":"main"}"#))
        #expect(WindowAPI.forwarded.contains(TranslateAPI.path), "防：后台加了路，外框没放行")
    }

    @Test("第一次打开问资料库放哪（第 1 段第 36 张）：外框叫网页出第一屏、换一个位置回的，网页发的换位置、就放这里，都和样例一样") func librarySetup() async throws {
        let home = URL(filePath: "/Users/someone", directoryHint: .isDirectory)
        let iCloud = URL(filePath: "/Users/someone/Library/Mobile Documents/com~apple~CloudDocs", directoryHint: .isDirectory)
        let setup = LibrarySetup(home: home, synced: { _ in false }, pick: { iCloud }, chosen: {})
        #expect(try json(BridgeMessage.setup(setup.current())) == json(sample("shellToWeb", "setup")))
        let picked = try #require(try await setup.choose())
        #expect(try json(picked.json) == json(sample("libraryOffer")))
        #expect(BridgeMessage.parse(try sample("webToShell", "pickLibrary")) == .library(id: 106, action: .pick))
        #expect(BridgeMessage.parse(try sample("webToShell", "useLibrary")) == .library(id: 107, action: .use("/Users/someone/Documents/himind资料库")))
    }
}
