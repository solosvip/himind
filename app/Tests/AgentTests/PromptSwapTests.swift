import Foundation
import Shared
import Testing
@testable import Agent

/// 「更换图片」（提示词第 13 张）：列出一条能换成的几张、换上、撤回去；换过的重新整理、重新配图都不动。
/// 场景借 PromptPictureTests 的（红、绿、蓝三条，一张六格拼图、一张单图），看图模型是假的，内容全是编的。
@Suite struct PromptSwapTests {
    typealias G = PromptGatherTests
    typealias P = PromptPageTests
    typealias E = PromptEditTests
    typealias Pictures = PromptPictureTests
    typealias L = ListFixtures
    typealias Model = PromptModel

    /// 能换成的几张
    static func choices(_ agent: TestAgent, _ id: Int64) async throws -> PromptAPI.Pictures {
        let reply = try await agent.get("\(PromptAPI.pictures)?id=\(id)")
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(PromptAPI.Pictures.self, from: reply.data)
    }

    static func swap(_ agent: TestAgent, _ id: Int64, _ choice: PromptAPI.Choice) async throws -> TestAgent.Reply {
        let ask = PromptAPI.Swap(id: id, url: choice.url, tile: choice.tile)
        return try await agent.send("POST", PromptAPI.pictures, body: try JSONEncoder().encode(ask), origin: nil)
    }

    /// 三条都整理好、配好了图的场景
    static func scene(_ eyes: FakeEyes = FakeEyes()) async throws -> PromptPictureTests.Scene {
        let scene = try await Pictures.scene(eyes)
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        return scene
    }

    /// 文件夹里正好是它放着的几样，一个不多一个不少
    static func tidy(_ agent: TestAgent, _ one: PromptAPI.Prompt) -> Bool {
        let named = one.media.compactMap(\.file)
        return named.count == one.media.count && G.files(agent, one) == (named + ["提示词.md"]).sorted()
    }

    // MARK: - 能换成哪几张

    @Test("照原文的先后列；拼图先一格格、再是整张；墙上露着的标出来；地址窗口读得到；不在电脑上的不列，说另有几张") func lists() async throws {
        let scene = try await Self.scene()
        defer { scene.stop() }
        let made = try await scene.list(), listed = try await Self.choices(scene.agent, made[1].id)
        // 图压过一遍（WebP），四条边各差一两个点
        let tiles = listed.choices.prefix(6).compactMap(\.tile), drawn = [12, 184].flatMap { y in [12, 264, 516].map { x in [x, y, x + 240, y + 160] } }
        let edges = tiles.map { [$0.x, $0.y, $0.x + $0.width, $0.y + $0.height] }
        let near = zip(edges, drawn).allSatisfy { edge, wanted in zip(edge, wanted).allSatisfy { abs($0 - $1) <= 2 } }
        #expect(tiles.count == 6 && near && listed.choices.suffix(2).allSatisfy { $0.tile == nil } && listed.missing == nil, "\(tiles)")
        #expect(listed.choices.map(\.url) == Array(repeating: scene.sheet, count: 7) + [scene.single])
        #expect(listed.choices.map(\.current) == [nil, nil, true, nil, nil, nil, nil, nil], "绿的那条露着第三格")
        #expect(listed.choices.map { [$0.width, $0.height] } == Array(repeating: [768, 356], count: 7) + [[240, 160]], "一格也照整张多大写，窗口从整张上裁")
        #expect(listed.choices.allSatisfy { $0.film == nil })
        for choice in listed.choices.suffix(2) {
            let file = try await P.file(scene.agent, choice.src), size = try ImageCoder.uprightSize(of: file.data)
            #expect(file.http.statusCode == 200 && size == (choice.width, choice.height), "\(choice.src)")
        }
        let red = try await Self.choices(scene.agent, made[0].id)
        #expect(red.choices.map(\.current) == Array(repeating: nil, count: 7) + [true], "红的那条露着单独那张")

        // 拼图的文件换成了一张单图：格子跟着没了，不照记着的切
        let folder = try #require(try scene.agent.rows("SELECT folder FROM items").first?[0].text)
        let pictures = scene.agent.library.appending(path: folder).appending(path: "图片")
        let sheet = pictures.appending(path: "1.webp"), aside = pictures.appending(path: "先放着.webp")
        try FileManager.default.moveItem(at: sheet, to: aside)
        try FileManager.default.copyItem(at: pictures.appending(path: "2.webp"), to: sheet)
        #expect(try await Self.choices(scene.agent, made[1].id).choices.map(\.tile) == [nil, nil], "防：换了文件，还照原来那张切")
        _ = try FileManager.default.replaceItemAt(sheet, withItemAt: aside)
        #expect(try await Self.choices(scene.agent, made[1].id) == listed)

        _ = try await scene.agent.agent.library.removeMedia(.init(ids: [scene.item], file: "1.webp"))
        let left = try await Self.choices(scene.agent, made[1].id)
        #expect(left.choices.map(\.url) == [scene.single] && left.missing == 1, "防：删了下载的那张，点开是一格灰的，也不说为什么少了")
    }

    // MARK: - 换上、撤回去

    @Test("换一格、换整张、换另一张：回来时墙上露的、文件夹里的、提示词.md 都已经是新的；一步步撤回去，撤光了不再算挑过") func swaps() async throws {
        let scene = try await Self.scene()
        defer { scene.stop() }
        let id = try await scene.list()[1].id, choices = try await Self.choices(scene.agent, id).choices
        func look(_ wanted: [String], _ why: Comment) async throws {
            let shown = try await scene.shown()[1], one = try await scene.list()[1], page = try G.page(scene.agent, one)
            #expect(shown == wanted, why)
            #expect(Self.tidy(scene.agent, one), "\(why)：文件夹里是 \(G.files(scene.agent, one))")
            #expect(page.hasSuffix("## 效果\n\n" + one.media.map { "![](<\($0.file ?? "")>)\n" }.joined()), "\(why)")
        }
        let whole = "拼图 \(Pictures.size)", purple = ["拼图 240x160 紫", whole]

        var first: TestAgent.Reply?
        let said = try await P.said(scene.agent) { first = try await Self.swap(scene.agent, id, choices[5]) }
        let tile = try #require(first)
        #expect(tile.status == 200 && P.changed(tile) == [id] && said.prompts == [id], "\(tile.body)")
        try await look(purple, "换成拼图上的另一格，整张跟在后面")
        #expect(try await Self.choices(scene.agent, id).choices.map(\.current) == [nil, nil, nil, nil, nil, true, nil, nil])
        let sheet = try await Self.swap(scene.agent, id, choices[6])
        try await look([whole], "换成整张：从它上面切的那格不留")
        let single = try await Self.swap(scene.agent, id, choices[7])
        try await look(["单张 240x160 红"], "换成另一张：原来的不留")
        let same = try await Self.swap(scene.agent, id, choices[7])
        #expect(P.changed(same) == [] && same.body["undo"].int == nil, "没变的不记一步撤销")

        for (step, wanted) in [(single, [whole]), (sheet, purple), (tile, Pictures.right[1])] {
            #expect(try await E.undo(scene.agent, step).status == 200)
            try await look(wanted, "撤一步")
        }
        #expect(try await E.undo(scene.agent, tile).status == 410)
        #expect(try await scene.shown() == Pictures.right, "别的两条一直没动")

        // 重新整理时没圈到它：挑过图的会留着，撤光了的照常拿掉
        scene.model.now { _, _ in .picks([Pictures.picks[0], Pictures.picks[2]]) }
        try await G.gather(scene.agent, scene.item)
        #expect(try await scene.list().map(\.id).contains(id) == false, "防：撤回去了还当成挑过，以后一直不更新")
    }

    @Test("还空着的也能换上，撤了又空着；一条里放着几张的，挑里面的挪到最前、别的留着，不另拷一份") func fills() async throws {
        // 没看过图：照模型说的放着，红的两张都是，蓝的一张都没有
        let scene = try await Pictures.scene(FakeEyes(on: false))
        defer { scene.stop() }
        scene.model.now(.init(Pictures.red, title: "红纸船", more: ["images": Model.numbers(1, 2)]), .init(Pictures.blue, title: "蓝灯笼"))
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        let whole = "拼图 \(Pictures.size)", single = "单张 240x160 红"
        let made = try await scene.list(), before = made[0], bare = made[1]
        try #require(try await scene.shown() == [[whole, single], []])
        let choices = try await Self.choices(scene.agent, before.id).choices
        let moved = try await Self.swap(scene.agent, before.id, choices[7])
        #expect(try await scene.shown() == [[single, whole], []])
        let after = try await scene.list()[0]
        #expect(after.media.map(\.file) == before.media.reversed().map(\.file) && Self.tidy(scene.agent, after), "防：同一张又拷了一份")
        #expect(try await E.undo(scene.agent, moved).status == 200)
        #expect(try await scene.list() == made)
        #expect(P.changed(try await Self.swap(scene.agent, before.id, choices[2])) == [before.id])
        #expect(try await scene.shown() == [["拼图 240x160 绿", whole], []], "挑里面没有的：原来那几张不留")

        #expect(try await Self.choices(scene.agent, bare.id).choices.allSatisfy { $0.current == nil })
        let filled = try await Self.swap(scene.agent, bare.id, choices[7])
        #expect(try await scene.shown()[1] == [single])
        #expect(try await E.undo(scene.agent, filled).status == 200)
        let back = try await scene.list()[1]
        #expect(back == bare && Self.tidy(scene.agent, back), "防：撤回去了，换上的那张还留在文件夹里：\(G.files(scene.agent, back))")
    }

    @Test("换过的是用户自己挑的：重新整理、重新配图都不动，这回没圈到它也留着，关了再开还是它；别的几条照旧") func keeps() async throws {
        let eyes = FakeEyes(), scene = try await Self.scene(eyes)
        defer { scene.images.stop() }
        let id = try await scene.list()[1].id, purple = ["拼图 240x160 紫", "拼图 \(Pictures.size)"]
        let wanted = [Pictures.right[0], purple, Pictures.right[2]]
        _ = try await Self.swap(scene.agent, id, try await Self.choices(scene.agent, id).choices[5])

        var other = Pictures.picks
        other[1].more["images"] = Model.numbers(2)
        scene.model.now { [other] _, _ in .picks(other) }
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        #expect(try await scene.shown() == wanted, "防：重新整理一遍，用户挑的图没了")
        let looked = eyes.looks
        try scene.agent.sql("UPDATE prompt_jobs SET matched = NULL")
        scene.agent.agent.library.promptBell.ring()
        await scene.settled()
        #expect(eyes.looks == looked + 1)
        #expect(try await scene.shown() == wanted, "防：换了配法重配一遍，用户挑的图没了")
        scene.model.now { _, _ in .picks([Pictures.picks[0], Pictures.picks[2]]) }
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        #expect(try await scene.shown() == wanted)

        scene.agent.stop(keepLibrary: true)
        let agent = try await TestAgent.start(library: scene.agent.library, downloadMedia: false, promptEyes: PromptPictureTests.Shut())
        defer { agent.stop() }
        let back = PromptPictureTests.Scene(images: scene.images, agent: agent, model: scene.model, eyes: eyes, item: scene.item)
        #expect(try await back.shown() == wanted)
    }

    @Test("两回一起来：放着的是后定下的那一张，前一张拷到一半也不留在文件夹里") func twice() async throws {
        let scene = try await Self.scene()
        defer { scene.stop() }
        let id = try await scene.list()[1].id, choices = try await Self.choices(scene.agent, id).choices
        async let first = Self.swap(scene.agent, id, choices[5]), second = Self.swap(scene.agent, id, choices[7])
        #expect(try await [first.status, second.status] == [200, 200])
        let one = try await scene.list()[1], shown = try await scene.shown()[1]
        #expect([["拼图 240x160 紫", "拼图 \(Pictures.size)"], ["单张 240x160 红"]].contains(shown), "\(shown)")
        #expect(Self.tidy(scene.agent, one), "\(G.files(scene.agent, one))")
    }

    // MARK: - 换不了的

    @Test("原收藏彻底删了：没有图可列、可换，说清楚；要再拷一份的撤不回，那一步留着；手上还有的照样撤得回") func gone() async throws {
        let scene = try await Pictures.scene(FakeEyes(on: false))
        defer { scene.stop() }
        scene.model.now(.init(Pictures.red, title: "红纸船", more: ["images": Model.numbers(1, 2)]),
                        .init(Pictures.green, title: "绿叶子", more: ["images": Model.numbers(1)]))
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        let made = try await scene.list(), was = try await scene.shown()
        try #require(made.count == 2 && was[0].count == 2)
        let choices = try await Self.choices(scene.agent, made[0].id).choices
        let moved = try await Self.swap(scene.agent, made[0].id, choices[7]), replaced = try await Self.swap(scene.agent, made[1].id, choices[7])
        try await G.purge(scene.agent, scene.item)

        for reply in [try await scene.agent.get("\(PromptAPI.pictures)?id=\(made[0].id)"), try await Self.swap(scene.agent, made[0].id, choices[0])] {
            #expect(reply.status == 409 && reply.body["error"].string == "原收藏已删除，没有可更换的图片", "\(reply.body)")
        }
        for _ in 0..<2 {
            let undone = try await E.undo(scene.agent, replaced)
            #expect(undone.status == 409 && undone.body["error"].string == "原收藏已删除，无法换回原来的图片", "\(undone.body)")
        }
        #expect(try await scene.shown()[1] == ["单张 240x160 红"], "防：没撤成，放着的那张也没了")
        #expect(try await E.undo(scene.agent, moved).status == 200)
        #expect(try await scene.shown()[0] == was[0])
    }

    @Test("写错的说清楚：没有这一条、不是这篇里的图、图上没有这一格、字段写错；带 Origin 的不收；一张图都没有的回空名单") func wrong() async throws {
        let scene = try await Self.scene()
        defer { scene.stop() }
        let one = try await scene.list()[1], url = scene.sheet, off = #"{"x": 13, "y": 12, "width": 240, "height": 160}"#
        for (body, status, why) in [
            (#"{"id": 99, "url": "\#(url)"}"#, 404, "找不到这条提示词，可能已被删除"),
            (#"{"id": \#(one.id), "url": "https://example.com/别的.jpg"}"#, 400, "原收藏中没有这张图，或者还没有下载"),
            (#"{"id": \#(one.id), "url": "\#(url)", "tile": \#(off)}"#, 400, "这张图上没有这一格"),
            (#"{"id": \#(one.id), "url": "\#(url)", "tile": 3}"#, 400, "id 要写提示词的编号，url、tile 照名单里的写"),
            (#"{"url": "\#(url)"}"#, 400, "id 要写提示词的编号，url、tile 照名单里的写"),
        ] {
            let reply = try await G.post(scene.agent, PromptAPI.pictures, body)
            #expect(reply.status == status && reply.body["error"].string == why, "\(body) \(reply.body)")
        }
        #expect(try await G.post(scene.agent, PromptAPI.pictures, #"{"id": \#(one.id), "url": "\#(url)", "role": "image"}"#).status == 400)
        #expect(try await scene.agent.post(PromptAPI.pictures, .object(["id": .int(one.id), "url": .string(url)])).status == 403, "带 Origin 的不收")
        #expect(try await scene.agent.get(PromptAPI.pictures).status == 400)
        #expect(try await scene.agent.get("\(PromptAPI.pictures)?id=99").status == 404)
        #expect(try await scene.list()[1] == one)

        let words = try await E.three()
        defer { words.agent.stop() }
        #expect(try await Self.choices(words.agent, words.made[0].id) == .init(choices: []))
    }

    // MARK: - 视频

    @Test("视频提示词：视频露封面，只有封面的也列；换成图，视频不留、撤回来又拷回来；图片提示词里不列视频") func films() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let words = "0-2s: 红的纸船\n2-4s: 绿的纸船\n4-6s: 蓝的纸船"
        let agent = try await G.start(Model(.init(words, kind: "video", category: "剧情", more: ["videos": Model.numbers(1)]),
                                            .init(G.boat, category: "插画", more: ["images": Model.numbers(1)])))
        defer { agent.stop() }
        let film = images.url("/scene/640x360/a.mp4"), poster = images.url("/photo/640x360.jpg"), lone = images.url("/photo/360x640.jpg")
        let photo = images.url("/photo/300x500.jpg")
        let tweet = L.tweet("100", media: [L.video(poster: poster, variants: [(film, 900_000)], milliseconds: 6000), L.video(poster: lone, variants: []),
                                           L.photo(photo, width: 300, height: 500)])
        let item = try await G.save(agent, [tweet.setting(["legacy", "full_text"], .string("\(words)\n\n\(G.boat)"))])
        #expect(try await G.gather(agent, item).made == 2)
        await agent.downloaded()
        await agent.agent.promptGatherer.wake()
        await agent.agent.promptGatherer.idle()
        await agent.agent.promptMatcher.wake()
        await agent.agent.promptMatcher.idle()
        let made = try await G.list(agent), was = made[0]
        try #require(was.kind == .video && was.media.map(\.role) == [.video, .cover] && Self.tidy(agent, was), "\(was)")

        let listed = try await Self.choices(agent, was.id)
        #expect(listed.choices.map(\.url) == [film, lone, photo] && listed.missing == nil)
        #expect(listed.choices.map(\.film) == [true, true, nil] && listed.choices.map(\.current) == [true, nil, nil])
        #expect(listed.choices.allSatisfy { $0.bare == nil })
        #expect(listed.choices.map { [$0.width, $0.height] } == [[640, 360], [360, 640], [300, 500]])
        let still = try await Self.choices(agent, made[1].id)
        #expect(still.choices.map(\.url) == [photo] && still.choices.map(\.current) == [true])
        #expect(try await Self.swap(agent, made[1].id, listed.choices[0]).status == 400, "图片提示词换不成视频")

        let swapped = try await Self.swap(agent, was.id, listed.choices[2])
        let now = try #require(try await E.one(agent, was.id))
        #expect(now.kind == .video && now.media.map(\.url) == [photo] && Self.tidy(agent, now), "防：视频还留着，墙上露的还是它")
        #expect(try await Self.choices(agent, was.id).choices.map(\.current) == [nil, nil, true])
        _ = try await Self.swap(agent, was.id, listed.choices[1])
        #expect(try await E.one(agent, was.id)?.media.map(\.role) == [.cover])
        #expect(try await E.undo(agent, swapped).status == 200, "撤的不一定是最近一步")
        let back = try #require(try await E.one(agent, was.id))
        #expect(back.media.map(\.url) == [film, poster] && back.media[0].seconds.map { abs($0 - 6) < 0.1 } == true && Self.tidy(agent, back))
    }

    @Test("视频没有封面的（公众号文章里的）：给用户看的是视频自己，宽高照视频的") func bare() async throws {
        typealias W = FakeWechat
        let words = "0-2s: 红的纸船。2-4s: 绿的纸船。4-6s: 蓝的纸船。"
        let fake = try FakeWechatVideoServer.start(), model = Model(.init(words, kind: "video", category: "剧情", more: ["videos": Model.numbers(1)]))
        defer { fake.stop() }
        fake.serve(video: try await FakeImageServer.scene.value)
        let agent = try await TestAgent.start(wechatEndpoints: fake.endpoints, downloadMedia: false, localAskers: { id, _ in id == "fake" ? model : nil })
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.wechat.id]))
        try await G.use(agent, "fake")
        let page = W.page(body: W.videoBody + "<p>\(words)</p>")
        #expect(try await agent.post("/v1/collect", W.collect(raw: W.article(page: page))).status == 200)
        await agent.downloaded()
        #expect(try await G.gather(agent, try #require(try agent.rows("SELECT id FROM items").first?[0].integer)).made == 1)
        let one = try #require(try await G.list(agent).first), listed = try await Self.choices(agent, one.id)
        // 正文里的那张图没勾下载，另一段视频发布者删了
        #expect(listed.missing == 2 && listed.choices.map(\.url) == [WechatVideoFile.address("wxv_1001")])
        let film = try #require(listed.choices.first), file = try await P.file(agent, film.src)
        #expect(film.film == true && film.bare == true && film.current == true && [film.width, film.height] == [64, 48])
        #expect(file.http.statusCode == 200 && file.http.mimeType == "video/mp4")
    }
}
