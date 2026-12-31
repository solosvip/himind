import Foundation
import Shared
import Testing
@testable import Agent

/// 从本地接口走一遍（提示词第 01 张）：像插件那样存、像窗口那样点「整理提示词」，看圈出来的几条、资料库里的「提示词」文件夹、排队和没成的时候。
/// 模型是假的（PromptModel），内容全是编的。
@Suite struct PromptGatherTests {
    typealias T = FakeTweets
    typealias L = ListFixtures
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    static func start(_ model: Model, choose: Bool = true, on library: URL? = nil, clock: TestClock? = nil,
                      pace: PromptGatherer.Pace = .init(), links: XLinkClient.Endpoints = .live) async throws -> TestAgent {
        let agent = try await TestAgent.start(library: library, clock: clock, linkEndpoints: links, downloadMedia: false,
                                              localAskers: { id, _ in id == "fake" ? model : nil }, promptPace: pace)
        if choose { try await use(agent, "fake") }
        return agent
    }

    static func use(_ agent: TestAgent, _ model: String?) async throws {
        let choice = JSONValue.object(["feature": .string("promptGather"), "model": model.map(JSONValue.string) ?? .null])
        let set = try await agent.post(AIModelAPI.use, choice, origin: nil)
        #expect(set.status == 200, "\(set.body)")
    }

    /// 存一条推文（串），回它的编号
    @discardableResult
    static func save(_ agent: TestAgent, _ tweets: [JSONValue], _ action: String = "save") async throws -> Int64 {
        let root = tweets[0]["rest_id"].string ?? ""
        let reply = try await agent.post("/v1/collect", T.collect(action, root: root, tweets))
        #expect(reply.status == 200, "\(reply.body)")
        return try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(root)'").first?[0].integer)
    }

    static func ask(_ agent: TestAgent, _ item: Int64) async throws -> TestAgent.Reply {
        try await agent.post(PromptAPI.gather, .object(["id": .int(item)]), origin: nil)
    }

    static func gathering(_ agent: TestAgent, _ item: Int64) async throws -> PromptAPI.Gathering {
        try WindowAPI.decoder.decode(PromptAPI.Gathering.self, from: try await agent.get("\(PromptAPI.gathering)?id=\(item)").data)
    }

    /// 等到做完、没成，或者停在那儿等着
    static func settled(_ agent: TestAgent, _ item: Int64) async throws -> PromptAPI.Gathering {
        for _ in Patience() {
            let one = try await gathering(agent, item)
            if one.phase == .done || one.problem != nil { return one }
            try await Task.sleep(for: .milliseconds(10))
        }
        return try await gathering(agent, item)
    }

    /// 点「整理提示词」，等它有个结果
    @discardableResult
    static func gather(_ agent: TestAgent, _ item: Int64) async throws -> PromptAPI.Gathering {
        let asked = try await ask(agent, item)
        #expect(asked.status == 200, "\(asked.body)")
        return try await settled(agent, item)
    }

    static func list(_ agent: TestAgent) async throws -> [PromptAPI.Prompt] {
        try WindowAPI.decoder.decode(PromptAPI.Reply.self, from: try await agent.get(PromptAPI.prompts).data).prompts
    }

    static func post(_ agent: TestAgent, _ path: String, _ body: String) async throws -> TestAgent.Reply {
        try await agent.send("POST", path, body: Data(body.utf8), origin: nil)
    }

    /// 放进废纸篓再彻底删掉
    static func purge(_ agent: TestAgent, _ item: Int64) async throws {
        #expect(try await post(agent, TrashAPI.trash, #"{"ids": [\#(item)], "trashed": true}"#).status == 200)
        #expect(try await post(agent, TrashAPI.purge, #"{"ids": [\#(item)]}"#).body["purged"].array?.count == 1)
    }

    /// 提示词文件夹里的几样
    static func files(_ agent: TestAgent, _ one: PromptAPI.Prompt) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: agent.library.appending(path: "提示词/\(one.folder)").path)) ?? []).sorted()
    }

    static func page(_ agent: TestAgent, _ one: PromptAPI.Prompt) throws -> String {
        try String(contentsOf: agent.library.appending(path: "提示词/\(one.folder)/提示词.md"), encoding: .utf8)
    }

    /// 不看窗口从哪个地址读它（那两样在 PromptPageTests 里看）
    static func plain(_ one: PromptAPI.Medium) -> PromptAPI.Medium {
        var one = one
        (one.src, one.small, one.frames) = (nil, nil, nil)
        return one
    }

    static let boat = "一只纸船漂在木桌上，水彩", window = "一只纸船停在窗台上，暖色"

    // MARK: -

    @Test("三条拆成三条，各配各的图、视频，下到电脑上另存一份；把收藏彻底删掉，提示词和图都在；同一条再收进来，又连回去") func keeps() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let model = Model(
            Pick(Self.boat, category: "插画", title: "漂在木桌上的纸船", more: ["images": Model.numbers(1)]),
            Pick(Self.window, category: "插画", title: "窗台上的纸船", more: ["images": Model.numbers(2), "references": Model.numbers(1)]),
            Pick(PromptAnswerTests.film, kind: "video", category: "剧情", title: "纸船遇见纸鲸", more: [
                "videos": Model.numbers(1), "model": .string("Seedance 2.5"), "said": .string("seedance2.5"),
            ])
        )
        let agent = try await Self.start(model)
        defer { agent.stop() }
        let root = L.tweet("100", name: "编的画师", media: [L.photo(images.url("/photo/600x400.jpg"), width: 600, height: 400),
                                                       L.photo(images.url("/photo/300x500.jpg"), width: 300, height: 500)])
            .setting(["legacy", "full_text"], .string("两条都在下面\n\(Self.boat)\n\(Self.window)"))
        let clip = L.video(poster: images.url("/photo/1280x720.jpg"), variants: [(images.url("/vid/1280x720/a.mp4"), 900_000)])
        let film = L.tweet("101", name: "编的画师", media: [clip])
            .setting(["legacy", "full_text"], .string("拿 seedance2.5 做的\n\(PromptAnswerTests.film)"))
            .setting(["legacy", "conversation_id_str"], .string("100")).setting(["legacy", "in_reply_to_status_id_str"], .string("100"))
        let item = try await Self.save(agent, [root, film])
        #expect(try await Self.gather(agent, item) == .init(phase: .done, made: 3, missed: 0))
        await agent.downloaded()
        await agent.agent.promptGatherer.wake()
        await agent.agent.promptGatherer.idle()

        let made = try await Self.list(agent)
        #expect(made.map(\.text) == [Self.boat, Self.window, PromptAnswerTests.film])
        #expect(made.map(\.title) == ["漂在木桌上的纸船", "窗台上的纸船", "纸船遇见纸鲸"])
        try #require(made.count == 3)
        #expect(made[0].media.map(Self.plain) == [.init(role: .image, file: "图 1.webp", url: images.url("/photo/600x400.jpg"), width: 600, height: 400)])
        #expect(made[1].media.map(\.file) == ["图 1.webp", "参考图 1.webp"] && made[1].references == 1)
        #expect(made[2].media.map(\.role) == [.video, .cover] && made[2].media.map(\.file) == ["视频 1.mp4", "封面 1.webp"] && made[2].model == "Seedance 2.5")
        #expect(made.allSatisfy { $0.item == item && $0.source == "x" && $0.author == "编的画师" && $0.handle == "tester" })
        #expect(made.allSatisfy { $0.url == "https://x.com/tester/status/100" })
        #expect(Self.files(agent, made[1]) == ["参考图 1.webp", "图 1.webp", "提示词.md"].sorted())
        #expect(try Self.page(agent, made[0]) == """
            ---
            题目: "漂在木桌上的纸船"
            分类: "图片 / 插画"
            作者: "编的画师（@tester）"
            链接: https://x.com/tester/status/100
            发布: 2026-10-22 16:00
            保存: 2026-11-10 09:00
            ---

            # 漂在木桌上的纸船

            ```
            一只纸船漂在木桌上，水彩
            ```

            ## 效果

            ![](<图 1.webp>)

            """)

        try await Self.purge(agent, item)
        let left = try await Self.list(agent)
        #expect(left.map(\.text) == made.map(\.text) && left.allSatisfy { $0.item == nil && $0.author == "编的画师" }, "防：收藏一删，提示词跟着没了")
        #expect(Self.files(agent, made[0]) == ["图 1.webp", "提示词.md"].sorted())
        let picture = try Data(contentsOf: agent.library.appending(path: "提示词/\(made[0].folder)/图 1.webp"))
        #expect(!picture.isEmpty)
        let back = try await Self.save(agent, [root, film])
        #expect(try await Self.list(agent).map(\.item) == [back, back, back])
    }

    @Test("圈在引用里的写被引用的那个人；图里认出来的字照样圈，写明可能有错字；一条都没有的照实说，什么都不加") func others() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let model = Model(Pick("A lamp on a snowy hill", title: "雪坡上的灯"), Pick("画一盏纸灯笼，暖光", title: "一盏纸灯笼", more: ["images": Model.numbers(1)]))
        let agent = try await Self.start(model)
        defer { agent.stop() }
        let quoted = T.tweet("90", handle: "maker", name: "编的原作者", text: "A lamp on a snowy hill")
        let quoting = try await Self.save(agent, [T.tweet("100", name: "编的画师", text: "这条太好用了", quote: quoted)])
        #expect(try await Self.gather(agent, quoting).made == 1)
        let one = try #require(try await Self.list(agent).first)
        #expect(one.author == "编的原作者" && one.handle == "maker" && one.url == "https://x.com/tester/status/100" && one.heard == nil)

        let photo = images.url("/photo/40x40.jpg")
        let drawn = L.tweet("200", media: [L.photo(photo, width: 40, height: 40)]).setting(["legacy", "full_text"], .string("字在图里"))
        let picture = try await Self.save(agent, [drawn])
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = \(picture)").first?[0].text)
        try await agent.agent.library.keepPictureText(photo, "画一盏纸灯笼，暖光", in: agent.library.appending(path: folder))
        #expect(try await Self.gather(agent, picture).made == 1)
        let seen = try #require(try await Self.list(agent).first)
        #expect(seen.text == "画一盏纸灯笼，暖光" && seen.heard == .picture && seen.media.map(\.role) == [.image])

        model.now { _, _ in .none("只讲了思路，没有给出全文") }
        let nothing = try await Self.save(agent, [T.tweet("300", text: "写提示词要先想清楚画面")])
        #expect(try await Self.gather(agent, nothing) == .init(phase: .done, made: 0, missed: 0, none: "只讲了思路，没有给出全文"))
        #expect(try await Self.list(agent).count == 2)
        let question = model.asked.last?.question ?? ""
        #expect(question.hasPrefix("来源：X\n作者：") && question.contains("image：产品（"), "\(question)")
    }

    @Test("拖进来的一张图：圈出来的带着它自己，另存一份；能换的也只列它") func ownPicture() async throws {
        let agent = try await Self.start(Model(Pick("画一盏纸灯笼，暖光", title: "一盏纸灯笼", more: ["images": Model.numbers(1)])))
        defer { agent.stop() }
        let item = try await LocalFilesTests.added(agent, "灯笼.png", DrawnPicture.png(DrawnPicture.photo("红"))).id
        let source = try await agent.agent.library.promptSource(item), own = try #require(source.text.media.first?.file?.url)
        try await agent.agent.library.keepPictureText(own, "画一盏纸灯笼，暖光", in: source.folder)
        #expect(try await Self.gather(agent, item).made == 1)
        let one = try #require(try await Self.list(agent).first)
        #expect(one.media.map(\.file) == ["图 1.png"] && one.media.map(\.url) == [own], "防：它没有下载记录，当成不在电脑上。\(one.media)")
        #expect(Self.files(agent, one) == ["图 1.png", "提示词.md"].sorted())
        let listed = try await PromptSwapTests.choices(agent, one.id)
        #expect(listed.choices.map(\.url) == [own] && listed.missing == nil, "\(listed)")
    }

    @Test("图先下到电脑上再问：在下的时候写着，下好了接着来；等满十分钟不等了，后来才下好的补进去") func waitsForPictures() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let clock = TestClock(), model = Model(Pick(Self.boat, more: ["images": Model.numbers(1)]))
        let agent = try await Self.start(model, clock: clock, pace: .init(look: 0.05))
        defer { agent.stop() }
        func tweet(_ id: String, _ path: String) -> JSONValue {
            L.tweet(id, media: [L.photo(images.url(path), width: 30, height: 20)]).setting(["legacy", "full_text"], .string(Self.boat))
        }
        images.hold("/photo/30x20.jpg")
        let slow = try await Self.save(agent, [tweet("100", "/photo/30x20.jpg")])
        #expect(try await Self.ask(agent, slow).status == 200)
        for _ in Patience() { guard try await Self.gathering(agent, slow).phase != .downloading else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(try await Self.gathering(agent, slow).phase == .downloading && model.asked.isEmpty)
        clock.advance(seconds: 601)
        #expect(try await Self.settled(agent, slow).made == 1, "防：一张图一直下不完，提示词也一直不出来")
        #expect(try await Self.list(agent).first?.media.map(\.file) == [nil])
        images.release("/photo/30x20.jpg")
        for _ in Patience() { guard try await Self.list(agent).first?.media.first?.file == nil else { break }; try await Task.sleep(for: .milliseconds(10)) }
        let filled = try #require(try await Self.list(agent).first)
        #expect(filled.media.map(Self.plain) == [.init(role: .image, file: "图 1.webp", url: images.url("/photo/30x20.jpg"), width: 30, height: 20)])
        #expect(try Self.page(agent, filled).contains("![](<图 1.webp>)"))

        // 下不来的（没有了）：不干等，照样圈
        let gone = try await Self.save(agent, [tweet("200", "/missing.jpg")])
        #expect(try await Self.gather(agent, gone).made == 1)
    }

    @Test("圈好了，图拷进它自己的文件夹以后才跟窗口说") func tellsWhenFilled() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await Self.start(Model(Pick(Self.boat, more: ["images": Model.numbers(1)])))
        defer { agent.stop() }
        let tweet = L.tweet("100", media: [L.photo(images.url("/photo/30x20.jpg"), width: 30, height: 20)]).setting(["legacy", "full_text"], .string(Self.boat))
        let item = try await Self.save(agent, [tweet]), feed = agent.agent.library.changes
        var heard = await feed.next(after: 0, instance: nil, hold: .zero)
        #expect(try await Self.ask(agent, item).status == 200)
        for _ in Patience() {  // 空等例外：每一圈最多等后台 5 秒
            heard = await feed.next(after: heard.seq, instance: heard.instance, hold: .seconds(5))
            guard heard.prompts?.isEmpty ?? true else { break }
        }
        #expect(heard.prompts?.count == 1)
        #expect(try await Self.list(agent).first?.media.map(\.file) == ["图 1.webp"], "防：窗口先去原网站取一遍图，多大也不知道，墙先排错一回")
    }

    @Test("后台半路重开：做完的不再问，问到一半的长文接着问，排着的照样做") func survivesRestart() async throws {
        let (_, prompts) = try PromptRunTests.long(40)
        let words = prompts.enumerated().map { "说明 \($0 + 1)：下面这条拿去用\n" + $1 }.joined(separator: "\n")
        let picks = prompts.map { Pick($0) } + [Pick(Self.boat), Pick(Self.window)]
        let first = Model { asked, _ in asked.text.contains(Self.boat) || asked.question.contains("先给前面一块") ? .picks(picks) : .hangs }
        let agent = try await Self.start(first)
        let small = try await Self.save(agent, [T.tweet("100", text: Self.boat)])
        try await Self.gather(agent, small)
        let long = try await Self.save(agent, [T.tweet("200", text: words)]), last = try await Self.save(agent, [T.tweet("300", text: Self.window)])
        #expect(try await Self.ask(agent, long).status == 200)
        #expect(try await Self.ask(agent, last).status == 200)
        for _ in Patience() { guard first.asked.count < 3 else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(try await Self.gathering(agent, long).phase == .finding)
        #expect(try await Self.gathering(agent, last).phase == .waiting)
        agent.stop(keepLibrary: true)

        let second = Model { _, _ in .picks(picks) }
        let again = try await Self.start(second, choose: false, on: agent.library)
        defer { again.stop() }
        #expect(try await Self.settled(again, long).made == 40)
        #expect(try await Self.settled(again, last).made == 1)
        let made = try await Self.list(again)
        #expect(Set(made.map(\.text)) == Set(prompts + [Self.boat, Self.window]) && made.count == 42)
        #expect(!second.asked.contains { $0.text.contains("说明 1：") || $0.text.contains(Self.boat) }, "防：做完的、问过的那一块又问一遍，白花钱")
    }

    @Test("圈得对不上：不存，过五分钟、一小时各再来，往后等用户点；改好了再点就成") func unfit() async throws {
        let clock = TestClock(), wrong = Pick(Self.boat, more: ["parts": .array([Model.mark(1, "一只木船", 1, "水彩")])])
        let model = Model(wrong)
        let agent = try await Self.start(model, clock: clock)
        defer { agent.stop() }
        let item = try await Self.save(agent, [T.tweet("100", text: Self.boat)])
        let why = "模型的回复不符合要求：找到 1 条，但没能和原文对上"
        // 拿出来再比：没过时才印得出实际是什么（待定第 304 张）
        let first = try await Self.gather(agent, item), asked = model.asked.map { $0.complaint ?? "" }
        #expect(first == .init(phase: .waiting, problem: why + "，稍后自动重试"), "防：不写还会不会再来，用户以为要自己再点")
        #expect(asked.count == 2 && asked[1].contains("第 1 行里找不到「一只木船」"), "\(asked)")
        for (hours, asked) in [(0.05, 2), (0.05, 4), (0.9, 4), (0.2, 6), (100, 6)] {
            clock.advance(hours: hours)
            await agent.agent.promptGatherer.wake()
            await agent.agent.promptGatherer.idle()
            #expect(model.asked.count == asked, "又过了 \(hours) 小时")
        }
        #expect(try await Self.gathering(agent, item) == .init(phase: .failed, problem: why))
        #expect(try await Self.list(agent).isEmpty)
        model.now(Pick(Self.boat))
        #expect(try await Self.gather(agent, item).made == 1)
    }

    @Test("没选模型的点了说清去哪选；密钥不对整队停住、后面的不问，收藏照样能看；再点就接上；忙的时候等着") func stops() async throws {
        let model = Model { _, _ in .fails(.init(message: "密钥不正确")) }
        let agent = try await Self.start(model, choose: false)
        defer { agent.stop() }
        let first = try await Self.save(agent, [T.tweet("100", text: Self.boat)]), second = try await Self.save(agent, [T.tweet("200", text: Self.window)])
        let unset = try await Self.ask(agent, first)
        #expect(unset.status == 428 && unset.body["error"].string == "未选择模型，请在设置的「AI 功能」中为「整理提示词」选择", "\(unset.body)")
        try await Self.use(agent, "fake")
        #expect(try await Self.gather(agent, first) == .init(phase: .failed, problem: "密钥不正确"))
        try await agent.agent.library.askPrompts(second)
        await agent.agent.promptGatherer.wake()
        await agent.agent.promptGatherer.idle()
        #expect(try await Self.gathering(agent, second) == .init(phase: .failed, problem: "密钥不正确") && model.asked.count == 1, "防：密钥不对还一条条去问")
        #expect(try await agent.get("\(ItemDetail.path)?id=\(first)").status == 200)

        model.now { _, _ in .fails(.init(message: "太频繁了", temporary: .busy, wait: 600)) }
        #expect(try await Self.gather(agent, first) == .init(phase: .waiting, problem: "模型繁忙，稍后自动继续"))
        model.now { asked, _ in .picks([Pick(Self.boat), Pick(Self.window)]) }
        #expect(try await Self.gather(agent, first).made == 1)
        #expect(try await Self.settled(agent, second).made == 1, "停住时排着的，接上以后跟着做")
    }

    @Test("连着三条都没成就停住，免得白花钱；不肯答的只算那一条；用户选了「不使用」，排着的不留") func gives() async throws {
        let model = Model { _, _ in .says("看不懂") }
        let agent = try await Self.start(model)
        defer { agent.stop() }
        var items: [Int64] = []
        for n in 1...4 { items.append(try await Self.save(agent, [T.tweet("\(n * 100)", text: "第 \(n) 条，\(Self.boat)")])) }
        for item in items.prefix(3) { try await Self.gather(agent, item) }
        let stopped = try await agent.agent.library.promptsStopped()
        #expect(stopped == nil, "一条条点的，每点一下就接上")
        for item in items { try await agent.agent.library.askPrompts(item) }
        await agent.agent.promptGatherer.wake()
        await agent.agent.promptGatherer.idle()
        #expect(try await agent.agent.library.promptsStopped() == "连续 3 条收藏未能整理：模型的回复不符合要求：返回的不是完整的 JSON 对象")
        #expect(try await Self.gathering(agent, items[3]).phase == .failed)

        try await Self.use(agent, nil)
        #expect(try await agent.get("\(PromptAPI.gathering)?id=\(items[3])").status == 404)
        model.now { _, _ in .fails(.init(message: "这一条不肯答", reach: .thisOne)) }
        try await Self.use(agent, "fake")
        #expect(try await Self.gather(agent, items[0]).problem == "这一条不肯答", "防：接口不让过的内容自己一遍遍再送")
        #expect(try await agent.agent.library.promptsStopped() == nil)
    }

    @Test("接口：带 Origin 的不收；没有这一条、只有链接的、GitHub 的项目、写错的都说清楚；一条都没整理过时文件夹不建") func routes() async throws {
        let model = Model(Pick(Self.boat)), agent = try await Self.start(model)
        defer { agent.stop() }
        let item = try await Self.save(agent, [T.tweet("100", text: Self.boat)])
        #expect(try await agent.get(PromptAPI.prompts, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.post(PromptAPI.gather, .object(["id": .int(item)])).status == 403)
        #expect(try await Self.ask(agent, 99).status == 404)
        #expect(try await Self.post(agent, PromptAPI.gather, "{}").status == 400)
        #expect(try await agent.get(PromptAPI.gathering).status == 400)
        #expect(try await agent.get("\(PromptAPI.gathering)?id=\(item)").status == 404, "没整理过")
        #expect(try await Self.post(agent, PromptAPI.prompts, "{}").status == 405)
        let project = FakeGitHub.project(name: "lamp", id: "5001", without: ["cover", "avatar"])
        #expect(try await agent.post("/v1/collect", FakeGitHub.collect(id: "5001", raw: project)).status == 200)
        let hub = try #require(try agent.rows("SELECT id FROM items WHERE source = 'github'").first?[0].integer)
        #expect(try await Self.ask(agent, hub).status == 404)
        let categories = try WindowAPI.decoder.decode(PromptAPI.Reply.self, from: try await agent.get(PromptAPI.prompts).data).categories
        #expect(PromptAPI.Kind.allCases.allSatisfy { kind in categories.last { $0.kind == kind }?.name == "其他" } && categories.count == 31)
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "提示词").path))
    }
}
