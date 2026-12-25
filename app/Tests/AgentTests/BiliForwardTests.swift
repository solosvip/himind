import Foundation
import Shared
import Testing
@testable import Agent

// 哔哩哔哩转发的动态（哔哩哔哩这条线第 11 张）：转发的话和原动态存成一条。原动态是图文、视频、专栏、番剧、已经删了的各怎么写、详情怎么给。
// 样例在 app/Tests/Samples/BiliCollect.json 的 forward（原动态是图文）、forwardVideo（原动态是视频），插件的检查照同一份。
// 防：只存下一句「转发动态」；原动态的字搜不到；再存一次变成两条；原动态删了就存不下。
@Suite struct BiliForwardTests {
    static let folder = "收藏/哔哩哔哩/@虚构的望远镜店/2026-11-09 @虚构的朋友 这张银河值得放大看"

    /// 样例里那一条，把原动态换一换
    private static func request(_ name: String, words: String? = nil, _ change: (inout [String: JSONValue]) -> Void) throws -> JSONValue {
        guard case .object(var raw) = BiliCollectTests.samples[name]["raw"], case .object(var orig) = raw["orig"] ?? .null else {
            throw Rejection.badRequest("样例里没有 \(name)")
        }
        change(&orig)
        raw["orig"] = .object(orig)
        if let words, case .object(var opus) = raw["opus"] ?? .null {
            let nodes: [JSONValue] = words.isEmpty ? [] : [.object(["word": .object(["words": .string(words)])])]
            opus["modules"] = .array((opus["modules"]?.array ?? []).map { module in
                guard module["module_type"].string == "MODULE_TYPE_CONTENT" else { return module }
                let paragraph: JSONValue = .object(["para_type": .int(1), "text": .object(["nodes": .array(nodes)])])
                return .object(["module_type": module["module_type"], "module_content": .object(["paragraphs": .array([paragraph])])])
            })
            raw["opus"] = .object(opus)
        }
        return BiliCollectTests.request(name, ["raw": .object(raw)])
    }

    private static func note(_ agent: TestAgent) async throws -> NoteAPI.Reply {
        let id = try #require(try agent.rows("SELECT id FROM items").first?[0].integer)
        return try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
    }

    @Test("转发图文：先是转发的话，再一节「原动态」写着谁在哪天发的、它的字和图；作者、编号、网址都是转发的那一条的")
    func pictures() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let reply = try await BiliCollectTests.collect(agent, "forward")
        #expect(reply.body["status"].string == "accepted", "\(reply.body)")
        let item = try #require(try agent.items().first)
        #expect(item["source_id"] == .text("900000000000000005") && item["author_handle"] == .text("虚构的望远镜店"))
        #expect(item["url"] == .text("https://t.bilibili.com/900000000000000005") && item["folder"] == .text(Self.folder), "\(item)")
        #expect(try agent.contents(Self.folder) == """
            ---
            来源: 哔哩哔哩
            作者: "虚构的望远镜店"
            发布: 2026-11-09 20:00
            保存: 2026-11-10 09:00
            链接: https://t.bilibili.com/900000000000000005
            数据: 点赞 86
            ---

            @虚构的朋友 这张银河值得放大看

            ## 原动态

            [虚构的观星人](https://t.bilibili.com/900000000000000002) · 2026-11-08 20:00

            \\#周末去看星星#
            今晚的银河，完整的过程在[山顶看一夜星星（延时）](https://www.bilibili.com/video/BV1Fake00001)里 \\[星星眼\\]

            ![图片 1](https://i0.hdslb.com/bfs/article/fake-pic-11.jpg)

            ![图片 2](https://i0.hdslb.com/bfs/article/fake-pic-12.jpg)

            """)
        // 列表卡片用原动态的第一张图：不管设置都下
        let files = Dictionary(uniqueKeysWithValues: try agent.rows("SELECT name, state FROM files").map { ($0[0].text ?? "", $0[1]) })
        #expect(files.count == 2 && files["1.webp"] != .text("remote") && files["2.webp"] == .text("remote"), "\(files)")
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=bili&limit=10").data)
        #expect(page.items.map(\.noteCount) == [2] && page.items.first?.media.map { "\($0.width)x\($0.height)" } == ["1440x1080"])
    }

    @Test("转发图文的详情：转发的话单独一份，原动态的作者、日期、字、图在框里那一份；两边的字都搜得到，再存一次还是一条")
    func detail() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await BiliCollectTests.collect(agent, "forward")
        #expect(try await BiliCollectTests.collect(agent, "forward").body["status"].string == "already_collected")
        #expect(try agent.items().count == 1)
        let note = try await Self.note(agent), original = try #require(note.original)
        #expect(note.text == "@虚构的朋友 这张银河值得放大看" && note.images.isEmpty && note.body == nil)
        #expect(original.name == "虚构的观星人" && original.url == "https://t.bilibili.com/900000000000000002" && original.gone == nil && original.card == nil)
        #expect(original.published == "2026-11-08T12:00:00.000Z" && original.avatar == "https://i0.hdslb.com/bfs/face/fake-face-1.jpg", "\(original)")
        #expect(original.text.hasSuffix("里 [星星眼]") && original.images.map(\.file) == ["1.webp", "2.webp"] && original.body == nil)
        for words in ["值得放大看", "今晚的银河", "虚构的观星人"] {
            let asked = words.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            let found = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?q=\(asked)&limit=10").data)
            #expect(found.items.count == 1, "搜「\(words)」")
        }
    }

    @Test("转发视频：封面和标题在，不另存成一条、不登记要下的视频；点开的是那条视频")
    func video() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await BiliCollectTests.collect(agent, "forwardVideo")
        let item = try #require(try agent.items().first), folder = try #require(item["folder"]?.text)
        #expect(try agent.items().count == 1 && item["source_id"] == .text("900000000000000007"))
        let contents = try agent.contents(folder)
        #expect(contents.hasSuffix("""
            三分四十九秒那里有流星

            ## 原动态

            [虚构的观星人](https://www.bilibili.com/video/BV1Fake00001) · 2026-11-08 20:00

            剪了三天，终于能看了

            ![视频封面](https://i1.hdslb.com/bfs/archive/fake-cover-9.jpg)

            [山顶看一夜星星（延时）](https://www.bilibili.com/video/BV1Fake00001) · 03:49

            """), "\(contents)")
        #expect(try agent.rows("SELECT name, kind FROM files") == [[.text("1.webp"), .text("image")]])
        let card = try #require(try await Self.note(agent).original?.card)
        #expect(card.title == "山顶看一夜星星（延时）" && card.url == "https://www.bilibili.com/video/BV1Fake00001" && card.duration == "03:49")
        #expect(card.cover?.file == "1.webp" && card.cover?.width == 1280 && card.cover?.height == 720)
    }

    @Test("原动态已经删了：转发的话照样存下，写明原动态已不可访问")
    func gone() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let request = try Self.request("forward") { $0 = ["type": .string("DYNAMIC_TYPE_NONE")] }
        #expect(try await agent.post("/v1/collect", request).body["status"].string == "accepted")
        #expect(try agent.contents(Self.folder).hasSuffix("""
            @虚构的朋友 这张银河值得放大看

            ## 原动态

            原动态已不可访问

            """))
        #expect(try await Self.note(agent).original == NoteAPI.Original(gone: true))
    }

    @Test("转发时一个字没写、只有哔哩哔哩自己填的「转发动态」：也收得下，标题用原动态的", arguments: ["", "转发动态"])
    func wordless(words: String) async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.post("/v1/collect", try Self.request("forwardVideo", words: words) { _ in }).body["status"].string == "accepted")
        #expect(try agent.rows("SELECT lead FROM items") == [[.text("剪了三天，终于能看了")]])
        #expect(try await Self.note(agent).text == words)
    }

    @Test("原动态是专栏：正文照原来的先后给窗口；内容.md 里它的小标题比「原动态」低一级")
    func column() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let opus = BiliCollectTests.samples["column"]["raw"]["opus"]
        let request = try Self.request("forward") {
            $0 = ["type": .string("DYNAMIC_TYPE_ARTICLE"), "id_str": opus["id_str"], "opus": opus]
        }
        _ = try await agent.post("/v1/collect", request)
        let original = try #require(try await Self.note(agent).original), body = try #require(original.body)
        #expect(original.title == BiliOpus.modules(opus)["MODULE_TYPE_TITLE"]?["text"].string && original.images.count == 2)
        #expect(body.contains("![图片](\(original.images[1].src))"), "\(body)")
        let own = try BiliOpus(BiliCollectTests.samples["column"]["raw"])
        #expect(body == BiliParagraphs.markdown(own.pieces) { image in "![图片](\(original.images.first { $0.width == image.width }?.src ?? ""))" }
            .dropFirst().joined(separator: "\n"))
        let contents = try agent.contents(Self.folder), headings = contents.components(separatedBy: "\n").filter { $0.hasPrefix("#") }
        #expect(headings.first == "## 原动态" && headings.dropFirst().allSatisfy { $0.hasPrefix("###") }, "\(headings)")
    }

    @Test("原动态是番剧、直播：放封面和标题，点了去它自己那一页；认不出是什么的只写是谁的")
    func others() throws {
        func original(_ card: JSONValue?) throws -> BiliOriginal.Post? {
            let orig = BiliCollectTests.samples["forwardVideo"]["raw"]["orig"]
            var fields: [String: JSONValue] = ["type": .string("DYNAMIC_TYPE_PGC_UNION"), "id_str": orig["id_str"], "opus": orig["opus"]]
            fields["card"] = card
            return try BiliOriginal(.object(fields))?.post
        }
        let series = try #require(try original(.object(["title": .string("虚构的纪录片：第 3 集"), "cover": .string("http://i0.hdslb.com/bfs/archive/x.jpg"),
                                                        "jump_url": .string("https://www.bilibili.com/bangumi/play/ep1")])))
        #expect(series.card?.url == "https://www.bilibili.com/bangumi/play/ep1" && series.card?.isVideo == false && series.card?.duration == nil)
        #expect(series.url == "https://t.bilibili.com/900000000000000008" && series.card?.cover == "https://i0.hdslb.com/bfs/archive/x.jpg")
        let unknown = try #require(try original(nil))
        #expect(unknown.card == nil && unknown.authorName == "虚构的观星人" && unknown.text == "剪了三天，终于能看了")
        #expect(throws: Rejection.self) { try BiliOriginal(.object(["type": .string("DYNAMIC_TYPE_DRAW")])) }
    }
}
