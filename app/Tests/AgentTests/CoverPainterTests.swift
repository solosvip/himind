import Foundation
import Shared
import Testing
@testable import Agent

/// 重做封面（GitHub这条线第 09 张）：画图接口是本机的假的（FakeDrawServer），画出来一张蓝的；项目原来的封面是红的。
/// 防：连点两下花两份钱；后台重开又下一单；没画成把原来的封面弄丢；画好的重新抓取就没了；提示词里带着没换掉的空。
@Suite struct CoverPainterTests {
    typealias G = FakeGitHub
    typealias API = ProjectCoverAPI

    struct Stage {
        var agent: TestAgent
        let images: FakeImageServer
        let draws: FakeDrawServer
        let secrets: MemorySecrets

        func stop() { (agent.stop(), images.stop(), draws.stop()) }

        func collect(_ action: String = "save", id: String = G.id, name: String = G.name) async throws {
            let readme = G.readme("<h1>小台灯</h1><p>一句命令开关桌上那盏台灯。</p><h2>怎么装</h2><p>装。</p>")
            let raw = G.project(name: name, id: id, readme: readme, extra: ["cover": .string(images.url(GitHubCoverTests.red))])
            _ = try await agent.post("/v1/collect", G.collect(action, id: id, raw: raw))
            await agent.downloaded()
        }

        func model(_ name: String = "画封面", price: Double? = 0.24, parallel: Int? = nil) async throws -> TestAgent.Reply {
            var image: [String: JSONValue] = [:]
            image["price"] = price.map(JSONValue.double)
            image["parallel"] = parallel.map { .int(Int64($0)) }
            return try await post(AIModelAPI.models, ["name": .string(name), "url": .string(draws.base), "model": .string("draw-1"),
                                                      "key": .string(FakeDrawServer.key), "image": .object(image)])
        }

        func post(_ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply { try await agent.post(path, .object(body), origin: nil) }
        func draw(_ item: Int64 = 1) async throws -> TestAgent.Reply { try await post(API.draw, ["id": .int(item)]) }
        func idle() async { await agent.agent.coverPainter.idle() }

        func project(_ item: Int64 = 1) async throws -> SavedArticle.Project {
            let saved = try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=\(item)").data)
            return try #require(saved.project)
        }

        func redraws() async throws -> API.Redraws { try WindowAPI.decoder.decode(API.Redraws.self, from: try await agent.get(API.redraws).data) }

        /// 墙上那一张是不是画出来的那张蓝的；没有图是 nil
        func wallIsBlue() async throws -> Bool? {
            let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=github").data)
            guard let thumb = page.items.first(where: { $0.id == 1 })?.media.first?.thumb, let url = URL(string: thumb),
                  let image = ListImage(url: url) else { return nil }
            let point = try ImageReaderTests.pixel(try await agent.get(image.requestPath).data, x: 20, y: 20)
            return point.blue > 150 && point.red < 100
        }
    }

    /// parallel：模型设成最多同时画几张；nil 是没设过
    static func stage(model: Bool = true, parallel: Int? = nil, clock: TestClock = TestClock(), patience: Duration = .seconds(60)) async throws -> Stage {
        let secrets = MemorySecrets()
        let pace = CoverPainter.Pace(pause: .milliseconds(5), patience: patience, again: patience, breather: .milliseconds(5))
        let stage = Stage(agent: try await TestAgent.start(clock: clock, secrets: secrets, downloadMedia: false, coverPace: pace),
                          images: try FakeImageServer.start(),
                          draws: try FakeDrawServer.start(), secrets: secrets)
        try await stage.collect()
        if model { _ = try await stage.model(parallel: parallel) }
        return stage
    }

    @Test("点一次画一张，连点两下也只下一单；画好自己换上，换回原来的、再换过去都对；重新抓取以后还在") func drawsOnce() async throws {
        let stage = try await Self.stage()
        defer { stage.stop() }
        stage.draws.way = .task
        stage.draws.pending = .max / 2
        #expect(try await stage.project().redraw == .init(phase: .idle, price: 0.24))
        let first = try await stage.draw()
        #expect(first.status == 200)
        try await PhoneInboxTests.waitUntil { stage.draws.polls > 0 }
        let second = try await stage.draw()
        #expect(second.body["phase"].string == "drawing" && second.body["since"].string != nil, "\(second.body)")
        #expect(try await stage.redraws() == .init(drawing: [.init(id: 1, name: "\(G.owner)/\(G.name)")], failed: []))
        #expect(try await stage.wallIsBlue() == false, "没画好以前封面不动")
        stage.draws.pending = 0
        await stage.idle()
        #expect(stage.draws.orders.count == 1)
        let prompt = try #require(stage.draws.orders.first?.prompt)
        #expect(prompt.contains("项目名称：\(G.name)\n项目介绍：一句命令开关桌上那盏台灯。\n"), "\(prompt.prefix(120))")
        #expect(!prompt.contains("{"))

        let done = try await stage.project()
        #expect(done.redraw == .init(phase: .idle, price: 0.24))
        #expect(done.covers.map(\.kind) == [.original, .drawn] && done.covers.last?.current == true && done.covers.last?.at != nil)
        #expect(try await stage.wallIsBlue() == true)
        let drawn = try #require(done.covers.last?.name)
        _ = try await stage.post(API.use, ["id": .int(1), "name": .string("original")])
        #expect(try await stage.wallIsBlue() == false)
        _ = try await stage.post(API.use, ["id": .int(1), "name": .string(drawn)])
        #expect(try await stage.wallIsBlue() == true)
        try await stage.collect("refresh")
        #expect(try await stage.wallIsBlue() == true)
        #expect(try await stage.project().covers.last?.current == true)
        #expect(stage.draws.orders.count == 1)
    }

    @Test("画到一半后台关了：重开以后接着等同一个任务，不重新下单") func survivesRestart() async throws {
        var stage = try await Self.stage()
        defer { stage.stop() }
        stage.draws.way = .task
        stage.draws.pending = .max / 2
        _ = try await stage.draw()
        try await PhoneInboxTests.waitUntil { stage.draws.polls > 0 }
        stage.agent.stop(keepLibrary: true)
        stage.draws.pending = 0
        stage.agent = try await TestAgent.start(library: stage.agent.library, secrets: stage.secrets, downloadMedia: false)
        let agent = stage.agent
        try await PhoneInboxTests.waitUntil { try await agent.rows("SELECT item_id FROM github_covers").isEmpty }
        #expect(try await stage.wallIsBlue() == true)
        #expect(stage.draws.orders.count == 1)
    }

    @Test("发出去了、没拿到任务号后台就关了：照实说，不重新下单；用户点重试才再画") func lostOnTheWay() async throws {
        let stage = try await Self.stage()
        defer { stage.stop() }
        let when = "'2026-11-10T00:00:00.000Z'"
        try await stage.agent.sql("INSERT INTO github_covers (item_id, asked_at, sent_at, model) VALUES (1, \(when), \(when), 'm1')")
        await stage.agent.agent.coverPainter.wake()
        await stage.idle()
        let lost = "himind 在生成途中退出，未收到图片，接口可能已计费"
        #expect(try await stage.project().redraw == .init(phase: .failed, problem: lost, price: 0.24))
        #expect(stage.draws.orders.isEmpty)
        _ = try await stage.draw()
        await stage.idle()
        #expect(stage.draws.orders.count == 1)
        #expect(try await stage.wallIsBlue() == true)
    }

    @Test("没画成：原因写着、原来的封面不动，都只下一单；能收起来，能重试") func troubles() async throws {
        let stage = try await Self.stage()
        defer { stage.stop() }
        let review = "未通过图片生成服务的内容审核，可以重试，或更换图片生成模型"
        let cases: [(FakeDrawServer.Way, String)] = [
            // 内容审核没过：各家说法不一样，都换成一句说得清怎么办的（防：封面底下一段英文，看不懂也不知道怎么办，2026-12-25 真出过）
            (.refuses(400, "Your request was rejected as a result of our safety system."), review),
            (.taskFails("Your request did not pass content safety review. Please adjust your prompt."), review),
            (.refuses(402, "Insufficient credits"), "账户余额不足（402）。接口返回：Insufficient credits"),
            (.notPicture, "接口返回的内容不是可用的图片"),
            (.empty, "接口没有返回图片，请确认所选的是图片生成模型"),
            (.taskFails("内容不合规"), review),
            (.taskFails("Out of capacity"), "生成失败。接口返回：Out of capacity"),
        ]
        for (way, said) in cases {
            stage.draws.way = way
            _ = try await stage.draw()
            await stage.idle()
            let project = try await stage.project()
            #expect(project.redraw == .init(phase: .failed, problem: said, price: 0.24))
            #expect(project.covers.map(\.kind) == [.original])
            #expect(try await stage.wallIsBlue() == false)
        }
        // 没收下的两回（审核、欠费）没画，不算一单
        #expect(stage.draws.orders.count == cases.count - 2)
        #expect(try await stage.redraws().failed.map(\.problem) == [cases.last?.1])
        let quiet = try await stage.post(API.dismiss, ["id": .int(1)])
        #expect(quiet.body["phase"].string == "idle")
        #expect(try await stage.redraws() == .init(drawing: [], failed: []))
        stage.draws.way = .bytes
        _ = try await stage.draw()
        await stage.idle()
        #expect(try await stage.wallIsBlue() == true)
    }

    /// 防：等满 5 分钟就算没画成，用户点重试又花一份钱，其实那张早就画好了（2026-12-25 真出过）
    @Test("没等到的留着任务号：再点是接着取那一张，不重新下单；图取不到的一样") func keepsPaidPicture() async throws {
        let stage = try await Self.stage(patience: .milliseconds(40))
        defer { stage.stop() }
        stage.draws.way = .task
        stage.draws.pending = .max / 2
        _ = try await stage.draw()
        await stage.idle()
        #expect(try await stage.project().redraw == .init(phase: .failed, problem: "等待 1 分钟后仍未收到图片", price: 0.24, kept: true))
        stage.draws.pending = 0
        stage.draws.pictureGone = true
        #expect(try await stage.draw().body["phase"].string == "drawing")
        await stage.idle()
        let stuck = try #require(try await stage.project().redraw)
        #expect(stuck.kept == true && stuck.problem?.hasPrefix("图片已生成，但无法下载") == true, "\(stuck)")
        stage.draws.pictureGone = false
        _ = try await stage.draw()
        await stage.idle()
        #expect(try await stage.wallIsBlue() == true)
        #expect(stage.draws.orders.count == 1)
    }

    /// 防：画好了、资料库存不进去（磁盘满了）时一声不吭，过十分钟又写成「himind 在生成途中退出」
    @Test("画好了存不进资料库：当场照实写，原来的封面不动；原因也写不进去的，能写了再写，不说成中途退出") func unsaved() async throws {
        let stage = try await Self.stage()
        defer { stage.stop() }
        let home = try #require(try stage.agent.items().first?["folder"]?.text)
        // 放封面的文件夹建不出来：名字叫一个文件占着
        let blocker = stage.agent.library.appending(path: "\(home)/.封面")
        try Data("占着".utf8).write(to: blocker)
        let said = "图片已生成，但无法存入资料库，请检查电脑的可用空间"
        stage.draws.way = .bytes
        _ = try await stage.draw()
        await stage.idle()
        #expect(try await stage.project().redraw == .init(phase: .failed, problem: said, price: 0.24), "没有任务号的取不回来，只能重画")
        stage.draws.way = .task
        _ = try await stage.draw()
        await stage.idle()
        #expect(try await stage.project().redraw == .init(phase: .failed, problem: said, price: 0.24, kept: true))
        #expect(try await stage.wallIsBlue() == false)
        #expect(stage.draws.orders.count == 2)
        // 磁盘满了，原因也写不进数据库：能写了再照实写，不说成中途退出
        stage.draws.way = .bytes
        _ = try await stage.post(API.dismiss, ["id": .int(1)])
        try await stage.agent.sql("CREATE TRIGGER full BEFORE UPDATE OF problem ON github_covers BEGIN SELECT RAISE(ABORT, '满了'); END")
        _ = try await stage.draw()
        await stage.idle()
        #expect(try await stage.project().redraw?.phase == .drawing)
        try await stage.agent.sql("DROP TRIGGER full")
        await stage.agent.agent.coverPainter.wake()
        await stage.idle()
        #expect(try await stage.project().redraw == .init(phase: .failed, problem: said, price: 0.24))
        #expect(stage.draws.orders.count == 3)
    }

    @Test("画好了存不进资料库、任务号留着的：能存了再点，接着取那一张，不重新下单") func savesLater() async throws {
        let stage = try await Self.stage()
        defer { stage.stop() }
        let home = try #require(try stage.agent.items().first?["folder"]?.text)
        let blocker = stage.agent.library.appending(path: "\(home)/.封面")
        try Data("占着".utf8).write(to: blocker)
        stage.draws.way = .task
        _ = try await stage.draw()
        await stage.idle()
        #expect(try await stage.project().redraw?.kept == true)
        try FileManager.default.removeItem(at: blocker)
        _ = try await stage.draw()
        await stage.idle()
        #expect(try await stage.wallIsBlue() == true)
        #expect(stage.draws.orders.count == 1)
    }

    @Test("接口说没有这个任务、下单过了一小时还没有：放掉它，重试才重新下单") func letsGo() async throws {
        let clock = TestClock()
        let stage = try await Self.stage(clock: clock, patience: .milliseconds(40))
        defer { stage.stop() }
        stage.draws.way = .task
        stage.draws.forgets = true
        _ = try await stage.draw()
        await stage.idle()
        let forgotten = try #require(try await stage.project().redraw)
        #expect(forgotten.phase == .failed && forgotten.kept == nil)
        stage.draws.forgets = false
        stage.draws.pending = .max / 2
        _ = try await stage.draw()
        await stage.idle()
        #expect(stage.draws.orders.count == 2)
        #expect(try await stage.project().redraw?.kept == true)
        clock.advance(seconds: 3601)
        _ = try await stage.draw()
        await stage.idle()
        #expect(stage.draws.orders.count == 2)
        #expect(try await stage.project().redraw?.kept == nil)
        stage.draws.pending = 0
        _ = try await stage.draw()
        await stage.idle()
        #expect(stage.draws.orders.count == 3)
        #expect(try await stage.wallIsBlue() == true)
    }

    @Test("没选模型不画；加的第一个图片生成模型直接给它用，第二个不换；别的模型给不了它；删掉就空出来") func needsModel() async throws {
        let stage = try await Self.stage(model: false)
        defer { stage.stop() }
        #expect(try await stage.project().redraw == .init(phase: .unset))
        #expect(try await stage.draw().status == 428)
        let text = try await stage.post(AIModelAPI.models, ["name": .string("写字的"), "url": .string("https://ai.example.com/v1"), "model": .string("words-1")])
        #expect(text.body["uses"]["projectCover"].string == nil)
        let words = try #require(text.body["models"].array?.last?["id"].string)
        let first = try await stage.model()
        let id = try #require(first.body["models"].array?.last?["id"].string)
        #expect(first.body["uses"]["projectCover"].string == id)
        #expect(try await stage.model("另一个", price: nil).body["uses"]["projectCover"].string == id)
        for model in [words, "claude"] {
            let refused = try await stage.post(AIModelAPI.use, ["feature": .string("projectCover"), "model": .string(model)])
            #expect(refused.status == 400 || refused.status == 404, "\(model)：\(refused.body)")
        }
        #expect(try await stage.post(AIModelAPI.remove, ["id": .string(id)]).body["uses"]["projectCover"].string == nil)
        #expect(try await stage.draw().status == 428)
        #expect(stage.draws.orders.isEmpty)
    }

    @Test("排在后面的项目先移到废纸篓：轮到它时不画，省下那张的钱；别的来源、没有的项目画不了；插件和网页碰不到") func skipsTrashed() async throws {
        let stage = try await Self.stage(parallel: 1)
        defer { stage.stop() }
        try await stage.collect(id: "9002", name: "second-lamp")
        stage.draws.way = .task
        stage.draws.pending = .max / 2
        _ = try await stage.draw()
        #expect(try await stage.draw(2).body["phase"].string == "waiting")
        try await PhoneInboxTests.waitUntil { stage.draws.polls > 0 }
        _ = try await stage.post(TrashAPI.trash, ["ids": .array([.int(2)]), "trashed": .bool(true)])
        #expect(try await stage.redraws().drawing.map(\.id) == [1])
        stage.draws.pending = 0
        await stage.idle()
        #expect(stage.draws.orders.count == 1)
        #expect(try await stage.agent.rows("SELECT item_id FROM github_covers").isEmpty)
        #expect(try await stage.draw(99).status == 404)
        #expect(try await stage.agent.post(API.draw, .object(["id": .int(1)])).status == 403)
    }

    @Test("提示词：能改、能恢复默认；少了要换掉的那两处不收；改过的真的用上") func prompt() async throws {
        let stage = try await Self.stage()
        defer { stage.stop() }
        let first = try await stage.agent.get(API.prompt)
        #expect(first.body["standard"] == .bool(true) && first.body["text"].string == CoverPrompt.standard)
        for (text, said) in [("画 {项目名}", "提示词中需要保留 {项目介绍}"), ("画", "提示词中需要保留 {项目名}"),
                             (String(repeating: "长", count: 4001), "提示词最多 4000 个字")] {
            let refused = try await stage.post(API.prompt, ["text": .string(text)])
            #expect(refused.status == 400 && refused.body["error"].string == said)
        }
        let own = try await stage.post(API.prompt, ["text": .string("  给 {项目名} 画一张：{项目介绍}\n")])
        #expect(own.body["standard"] == .bool(false) && own.body["text"].string == "给 {项目名} 画一张：{项目介绍}")
        _ = try await stage.draw()
        await stage.idle()
        #expect(stage.draws.orders.last?.prompt == "给 \(G.name) 画一张：一句命令开关桌上那盏台灯。")
        #expect(try await stage.post(API.prompt, [:]).body["standard"] == .bool(true))
        _ = try await stage.post(API.prompt, ["text": .string("给 {项目名} 画：{项目介绍}")])
        #expect(try await stage.post(API.prompt, ["text": .string(CoverPrompt.standard)]).body["standard"] == .bool(true), "改回一模一样的就是默认")
    }

    @Test("项目介绍取说明书开头那几句：图、代码、引用不要，链接只留字；太短的不算") func about() {
        let readme = ["# 小台灯", "", "![截图](a.png)", "", "> 换过名字", "", "一句命令，**开关**[桌上那盏台灯](https://x.example.com)。", "",
                      "```", "lamp on", "```", "", "## 怎么装", "", "装。"]
        #expect(CoverPrompt.about(readme) == "一句命令，开关桌上那盏台灯。")
        #expect(CoverPrompt.about(["# 灯", "一盏灯", "## 装"]) == "")
        #expect(CoverPrompt.about([]) == "")
    }
}
